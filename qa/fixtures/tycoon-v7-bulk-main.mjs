// Real Main, World and Storage with deterministic coroutine/DataStore mocks; never an online store.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync,readdirSync} from 'node:fs'
import {join,dirname,resolve,isAbsolute} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=resolve(here,'../..')
const args=process.argv.slice(2)
if(args.includes('--help')||args.includes('-h')){
    console.log('Usage: node qa/fixtures/raid-repeat-main.mjs [candidate-root] [place.rbxlx] [--disabled]\nDefault: enable repeatable raid and arena flags in memory, test transactions including stale-read/lost ACK. --disabled: test feature-off compatibility. All writes are in-memory mock only.\nRequires Node, luau-web, Python (PYTHON override). If place is omitted, candidate root must contain exactly one .rbxlx.')
    process.exit(0)
}
const flags=args.filter(a=>a.startsWith('--'))
assert(flags.every(a=>a==='--disabled'||a==='--raid-off'),'Unknown flag; use --help')
const positional=args.filter(a=>!a.startsWith('--'))
assert(positional.length<=2,'Expected candidate-root and optional place.rbxlx; use --help')
const base=resolve(positional[0]||root)
const disabled=flags.includes('--disabled')
const raidOff=flags.includes('--raid-off')

const require=createRequire(import.meta.url)
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[here,base,join(base,'qa'),join(base,'.local/qa')]})))
const read=file=>{
    let text=readFileSync(join(base,file),'utf8').replace(/\r\n/g,'\n')
    if(file==='src/Shared/Atlas.lua'){
        // Exercise both feature states regardless of the candidate's default.
        // Never modify the source on disk.
        const enabled=raidOff?'false':'true'
        const repeat=!disabled&&!raidOff?'true':'false'
        const region=/enabled=(?:true|false),id="cinderReach",repeatable=(?:true|false)/g
        const arena=/arena=\{enabled=(?:true|false),id="cinderContest"/g
        assert.equal([...text.matchAll(region)].length,1,'Missing or ambiguous raid feature flag')
        assert.equal([...text.matchAll(arena)].length,1,'Missing or ambiguous arena feature flag')
        text=text.replace(region,'enabled='+enabled+',id="cinderReach",repeatable='+repeat).replace(arena,'arena={enabled='+enabled+',id="cinderContest"')
        text=text.replace(/tycoon=(?:true|false)/,'tycoon='+(!disabled&&!raidOff?'true':'false'))
    }
    return text
}
let place
if(positional[1]){
    place=isAbsolute(positional[1])?positional[1]:resolve(base,positional[1])
}else{
    const places=readdirSync(base,{withFileTypes:true}).filter(x=>x.isFile()&&x.name.toLowerCase().endsWith('.rbxlx'))
    assert.equal(places.length,1,'Provide a place.rbxlx path explicitly (candidate root must otherwise have exactly one)')
    place=join(base,places[0].name)
}
const station=execFileSync(process.env.PYTHON||'python',['-B',join(base,'qa/fixtures/station.py'),place],{encoding:'utf8',windowsHide:true})
const shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station)
let mods=String.raw`
local os=table.clone(os)
local clock=3600
os.time=function() return clock end
local schedule,deferred
local function go(thread,...)
    local ok,value=coroutine.resume(thread,...)
    assert(ok,tostring(value))
    return value
end
local task={}
function task.spawn(fn,...)
    local args=table.pack(...)
    local thread=coroutine.create(function() fn(table.unpack(args,1,args.n)) end)
    table.insert(schedule,thread)
    if not schedule.defer then go(thread) end
    return thread
end
function task.wait() return coroutine.yield("wait") end
function task.defer(fn,...)
    local args=table.pack(...)
    local thread=coroutine.create(function() fn(table.unpack(args,1,args.n)) end)
    table.insert(deferred,thread)
    return thread
end
`
for(const n of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry','Profile','Obstacles','Collisions','Flight','StationProduction','TycoonManual','Raid','Combat','World']){
    const d=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry'].includes(n)?'Shared':'Server'
    mods+='modules.'+n+'=(function()\n'+read('src/'+d+'/'+n+'.lua')+'\nend)()\n'
}
const body=String.raw`
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local V=Vector3.new
local originalNetwork=World.network
local S=modules.PilotRaidRules
local P=modules.RaidRepeatPolicy
local Raid,Combat,Collision=modules.Raid,modules.Combat,modules.Collisions
local bootSerial=0
local function boot()
    clock=3600
    schedule={} deferred={}
    local h={records={},blocked=false,reject=false,claimAttempts=0,claimWrites=0,frames={},lastSnap={},warnings={},opAttempts={},opWrites={},heldJobs={},casRetries=0}
    bootSerial+=1
    local Http={n=0}
    function Http:GenerateGUID() self.n+=1 return "raidfixture-"..bootSerial.."-"..self.n end
    local function signal()
        local event={}
        function event:Connect(fn) self.fn=fn end
        return event
    end
    local Players={PlayerAdded=signal(),PlayerRemoving=signal()}
    function Players:GetPlayers() return {} end
    local Run={Heartbeat=signal()}
    function Run:IsStudio() return false end
    local Link={OnServerEvent=signal()}
    function Link:FireClient(player,snap)
        assert(player.Parent==Players,"detached player received a frame")
        h.frames[player]=(h.frames[player] or 0)+1
        h.lastSnap[player]=snap
    end
    modules.Link=Link
    local db={}
    function db:GetAsync(k)
        if h.readBlocked and (not h.failKey or h.failKey==k) then return nil end
        if h.staleRead and h.oldRead and (not h.failKey or h.failKey==k) then return copy(h.oldRead) end
        return copy(h.records[k])
    end
    local function operation(prior,value)
        if not prior or not value.receipt or prior.owner~=value.owner then return nil end
        local beforeT,afterT=prior.data.tycoon,value.data.tycoon
        if afterT then
            if not beforeT then return "tycoon-enable" end
            if afterT.cycle~=beforeT.cycle then return "tycoon-produce" end
            local bm,am=beforeT.carriers[1].manifest,afterT.carriers[1].manifest
            if not bm and am then return "tycoon-load" end
            if bm and not am then return bm.phase=="arrived" and "tycoon-sell" or "tycoon-unload" end
            if bm and am and bm.phase~=am.phase then return "tycoon-"..am.phase end
            if prior.data.tycoonFactoryEnabled~=value.data.tycoonFactoryEnabled then return "tycoon-toggle" end
        end
        for _,row in ipairs(value.data.raidLedger and value.data.raidLedger.rows or {}) do
            local before=prior.data.raidLedger and P.status(prior.data.raidLedger,row.receipt)
            local after=P.status(value.data.raidLedger,row.receipt)
            if before~=after then return after=="reserved" and "reserve" or after=="paid" and "sell" or after=="released" and "release" end
        end
    end
    function db:UpdateAsync(k,transform)
        local prior=h.records[k]
        local value=transform(copy(prior))
        if not value then return nil end
        local op=operation(prior,value)
        if prior and prior.receipt and value.receipt==prior.receipt then
            if h.throwReply and h.failKey==k then h.transportFailed=true;return nil end
            return copy(value)
        end
        if op then
            h.oldRead=copy(prior)
            h.opAttempts[op]=(h.opAttempts[op] or 0)+1
            if h.blocked and (not h.holdOp or h.holdOp==op) and (not h.holdKey or h.holdKey==k) then
                coroutine.yield("held "..op)
                -- UpdateAsync retries transform against current record after a
                -- concurrent revision/lease change, not stale proposal.
                if h.records[k]~=prior then
                    h.casRetries+=1
                    prior=h.records[k]
                    value=transform(copy(prior))
                    if not value then return nil end
                    op=operation(prior,value)
                end
            end
            if h.reject then return nil end
            if op then h.opWrites[op]=(h.opWrites[op] or 0)+1 end
        end
        h.records[k]=copy(value)
        if op and h.throwReply and h.failKey==k then h.transportFailed=true;return nil end
        return copy(value)
    end
    local services={Players=Players,RunService=Run,HttpService=Http,DataStoreService={GetDataStore=function() return db end}}
    game.GetService=function(_,k) return services[k] end
    game.GameId=1
    function game:BindToClose(fn) h.close=fn end
    local function warn(message) table.insert(h.warnings,tostring(message)) end
    -- WASM test shim for an engine pcall reporting a transport failure:
    -- the mock sets a marker after its durable side effect; the immediate
    -- wrapped Storage pcall observes false, exactly like a thrown service call.
    local builtinPcall=pcall
    local function pcall(fn,...)
        local result=table.pack(builtinPcall(fn,...))
        if h.transportFailed then h.transportFailed=false;return false,"mock lost ACK transport exception" end
        return table.unpack(result,1,result.n)
    end
    local Storage=(function()
`+read('src/Server/Storage.lua')+String.raw`
    end)()
    modules.Storage=Storage
    local network=originalNetwork()
    World.network=function() return network end
    do
`+read('src/Server/Main.server.lua')+String.raw`
    end
    h.network,h.storage,h.schedule=network,Storage,schedule
    function h.join(id,system,eligible,credits,seed,allowDenied)
        if system and not h.records["u"..id] then
            local p=Profile.new() p.system=system
            p.credits=credits or 30000
            if eligible then
                p.sail=true p.seen.lab=true p.seen.jade=true
                p.chapter2.choice="artel"
                for i=1,10 do p.chapter2.done[string.format("C%02d",i)]=true end
                p.chapter2.rev=10
                p.owned["2"],p.owned["5"],p.ship=true,true,2
                p.level.speed=3
            end
            if seed then seed(p) end
            h.records["u"..id]={owner="",expires=0,data=p}
        end
        local p={UserId=id,DisplayName="QA"..id,Parent=Players}
        function p:Kick() self.kicked=true end
        Players.PlayerAdded.fn(p)
        if p.kicked and allowDenied then return p,nil end
        assert(not p.kicked,"mock join failed")
        for _,w in pairs(network) do if w.players[id] then return p,w.players[id] end end
        error("joined pilot missing")
    end
    function h.command(player,cmd,arg) Link.OnServerEvent.fn(player,cmd,arg) end
    function h.begin(player,cmd,arg)
        local thread=coroutine.create(function() Link.OnServerEvent.fn(player,cmd,arg) end)
        return thread,go(thread)
    end
    function h.refill()
        for i=1,30 do h.heartbeat() end
    end
    function h.flushDeferred()
        local jobs=deferred;deferred={}
        for _,thread in ipairs(jobs) do
            local yielded=go(thread)
            if coroutine.status(thread)~="dead" then table.insert(h.heldJobs,{thread=thread,yielded=yielded}) end
        end
    end
    function h.setClock(t) clock=t end
    function h.getClock() return clock end
    function h.heartbeat()
        local frame=coroutine.create(function() Run.Heartbeat.fn(1/30) end)
        local yielded=go(frame)
        assert(coroutine.status(frame)=="dead","Heartbeat suspended: "..tostring(yielded))
        h.flushDeferred()
    end
    function h.leave(player)
        player.Parent=nil
        local thread=coroutine.create(function() Players.PlayerRemoving.fn(player) end)
        local yielded=go(thread)
        return thread,yielded
    end
    return h
end



local cfg=A.settlement;local Manual=modules.TycoonManual
local function there(s,pos)s.pos,s.vel,s.mode,s.nav,s.input,s.grace=pos,Vector3.zero,"space",nil,{},0 end
local function seedL1(p)
    p.completed["settlement:level:1"]=true;p.settlementDistrict="logistics";p.ore=1;p.cells=1
end
local function seedCommission(p)
    seedL1(p);p.completed["settlement:project:survey"]=true;p.completed["settlement:level:2"]=true;p.completed["settlement:project:terminal"]=true;p.completed["settlement:level:3"]=true
    p.stationPilot={schema=1,owner="201",district=p.settlementDistrict,receipts={"station:pilot:v1:isolite","station:pilot:v1:kit","station:pilot:v1:installed"}};p.version=4
    local l=assert(P.migrate({},1000));local r=P.receipt(1000,"prior-raid",1);l=assert(P.reserve(l,r,1000));l=assert(P.sell(l,r,1000));p.raidLedger=l
end
local function phase(s)local m=s.p.tycoon and s.p.tycoon.carriers[1].manifest;return m and m.phase or "empty",m end
local function manifest(s)return assert(s.p.tycoon.carriers[1].manifest)end
if not cfg.tycoon then
 local h=boot();local a,s=h.join(201,cfg.system,true,5000,seedCommission);h.command(a,"tycoonFactory",1);assert(s.p.version==4 and not s.p.tycoon and s.p.stationPilot and s.p.raidLedger and s.p.credits==5000)
 return "PASS tycoon-off existing v4 preserved; no activation"
end
local h=boot();local a,s=h.join(201,cfg.system,true,5000,seedCommission);local b,peer=h.join(202,cfg.system,true,5000,seedL1)
local locked,ls=h.join(203,cfg.system,true,5000);h.command(locked,"tycoonFactory",1);assert(not ls.p.tycoon)
local raid=s.p.raidLedger.firstReceipt;local commission=s.p.stationPilot.receipts[3];local hull=s.p.ship;local ore,cells=s.p.ore,s.p.cells
h.command(a,"tycoonFactory",1);assert(s.p.version==6 and s.p.tycoon and s.p.tycoonFactoryEnabled and #s.p.tycoon.stock==0 and s.p.credits==5000)
h.command(b,"tycoonFactory",1);assert(peer.p.version==6 and not peer.p.stationPilot and not peer.p.raidLedger)
h.command(b,"tycoonFactory",2);assert(not peer.p.tycoonFactoryEnabled)
assert(Profile.read(s.p).raidLedger.firstReceipt==raid and Profile.read(s.p).stationPilot.receipts[3]==commission)
-- Wall clock jumps/offline time cannot produce; actual Heartbeat work only.
h.setClock(h.getClock()+7200);assert((s.tycoonWork or 0)==0 and #s.p.tycoon.stock==0)
for i=1,30 do h.heartbeat() end;assert(#s.p.tycoon.stock==0 and s.p.credits==5000 and (s.tycoonWork or 0)>.9 and s.tycoonWork<1.1)
-- Synthetic near-threshold precondition avoids 3600 expensive shared-world frames.
s.tycoonWork=Manual.workNeeded()-.3
h.blocked=true;h.holdOp="tycoon-produce";h.holdKey="u201";local old=copy(h.records.u201);local frames=h.frames[b] or 0
for i=1,30 do h.heartbeat() end;assert(#h.heldJobs==1 and h.heldJobs[1].yielded=="held tycoon-produce" and (h.frames[b] or 0)>frames and #s.p.tycoon.stock==0 and s.p.credits==5000)
h.blocked=false;h.failKey="u201";h.throwReply=true;h.staleRead=true;h.oldRead=old
local work=h.heldJobs[1].thread;while coroutine.status(work)~="dead" do go(work) end
assert(h.storage.claimPending(a) and h.records.u201.data.tycoon.cycle==1 and h.records.u201.data.credits==4975 and s.p.credits==5000)
h.throwReply,h.staleRead=false,false;assert(h.storage.resolveClaim(a,s.p,true));h.heartbeat();assert(#s.p.tycoon.stock==1 and s.p.credits==4975 and (s.tycoonWork or 0)<1)
-- Manual load is bound to the exact owned active hull; unload before departure is safe.
h.refill();h.command(a,"tycoonLoad",1);local first=manifest(s);assert(first.phase=="reserved" and s.p.tycoonManualHull==hull and #s.p.tycoon.stock==0)
h.command(a,"tycoonLoad",1);assert(manifest(s).id==first.id);h.command(a,"ship",2);assert(s.p.ship==hull)
h.command(a,"tycoonUnload",1);assert(phase(s)=="empty" and #s.p.tycoon.stock==1 and s.p.tycoonManualHull==nil and s.p.credits==4975)
h.command(a,"tycoonLoad",1);local m=manifest(s);assert(m.batch==first.batch and m.id~=first.id)
-- Simulated schema migration fixture (NO runtime migration command yet).
local Rules=modules.TycoonDeliveryRules
local policy={id="tycoon-manual-preview-1",manufactureCost=25,autoFee=25,salePrice=150,escortCount=2,maxEscorts=2,escortHirePrice=200,defensePrices={100,200},escortPrices={80,160},routeId="outlands-nacre-port",outbound=2,returning=2,
factory={{stationLevel=1,commissioned=false,cap=2,batch=1,cycleSeconds=120,price=0}},slots={{rentLevel=1,pilotLevel=2,commissioned=false,rentPrice=60,pilotPrice=600}}}
local legacy=Profile.read(s.p)
assert(legacy.version==6 and legacy.tycoon.schema==1 and A.stationCargo(legacy)==0)
local migrated=copy(legacy);migrated.version=7;migrated.tycoon=assert(Rules.migrateBulk(legacy.tycoon,policy))
local read=Profile.read(migrated);assert(read.version==7 and read.tycoon.carriers[1].manifest.id==m.id and A.stationCargo(read)==4 and read.ore==ore and read.cells==cells and read.stationPilot.receipts[3]==commission and read.raidLedger.firstReceipt==raid)
assert(not Manual.permits(legacy,read,s.id,nil,nil,nil),"unauthorized schema migration")
local malformed=copy(read);malformed.tycoon.carriers[1].manifest.batches={m.batch,m.batch};assert(not pcall(Profile.read,malformed))
malformed=copy(read);malformed.version=6;assert(not pcall(Profile.read,malformed))
-- Seed a valid two-batch shipment in mock persistent storage; real route and sale follows.
local g={owner=tostring(s.id),online=true,stationLevel=3,commissioned=true,selfShip=hull,owned=s.p.owned,freighters={},escorts={}}
local state=assert(Rules.cancel(read.tycoon,policy,g,0,"manual",m.id))
read.ship=1;read.owned["1"]=true;read.tycoonManualHull=1;hull=1;g.selfShip=1
state=assert(Rules.produce(state,policy,g,4975,state.cycle+1,{owner=g.owner,cycle=state.cycle+1,observed=true,online=true}))
state=assert(Rules.reserve(state,policy,g,4950,0,"manual",A.capacity(read,hull)-A.ordinaryCargo(read)))
assert(#state.carriers[1].manifest.batches==2)
read.tycoon=state;read.credits=4950
local leaving=h.leave(a);while coroutine.status(leaving)~="dead" do go(leaving) end
h.records.u201.data=Profile.read(read)
local newer,loaded=h.join(201,cfg.system,true);a,s=newer,loaded;m=manifest(s)
assert(s.p.version==7 and m.id==state.carriers[1].manifest.id and #m.batches==2 and A.cargo(s.p)==10 and A.hold(s.p,hull)==12)
-- Existing overfull cargo displayed and preserved; new ordinary orders denied.
-- Test via port quote function using read-only clone; no live trade.
local q=Profile.read(s.p);q.system="nacre";q.ore=3;local money=q.credits
Profile.port(q,"fill",A.marketToken and A.marketToken(q,1,os.time()) or 1,os.time())
assert(q.credits==money and A.cargo(q)==12)
h.command(a,"tycoonLoad",1);assert(manifest(s).id==m.id)
-- Actual launch/departure and gate; direct remote sell or dock at wrong station fails.
h.refill();h.command(a,"launch");h.heartbeat();assert(phase(s)=="outbound" and s.tycoonFlight and s.tycoonFlight.origin)
h.command(a,"tycoonSell",1);assert(s.p.credits==4950)
local originWorld=s.world;there(s,originWorld.system.byId[cfg.returnGate].pos);originWorld.time+=10;h.command(a,"use",0);assert(s.world.system.id=="nacre" and s.tycoonFlight.gate and phase(s)=="outbound")
-- Rejoin spawned at destination port is NOT arrival proof; exact batch survives, redo route.
local leave=h.leave(a);while coroutine.status(leave)~="dead" do go(leave) end
local aa,sr=h.join(201,"nacre",true);a,s=aa,sr;assert(s.p.version==7 and phase(s)=="outbound" and manifest(s).id==m.id and s.tycoonFlight==nil)
h.command(a,"tycoonSell",1);assert(s.p.credits==4950 and phase(s)=="outbound")
-- Return to Outlands base then fly the same manifest; no second fabrication/fee.
h.refill();h.command(a,"launch");there(s,cfg.entry.pos);s.world.time+=10;h.command(a,"settlementEnter",1);assert(s.world.system.id==cfg.system)
there(s,s.world.system.byId.port.pos);h.command(a,"use",0);assert(s.mode=="dock")
h.refill();h.command(a,"launch");assert(s.tycoonFlight and s.tycoonFlight.origin and phase(s)=="outbound")
there(s,s.world.system.byId[cfg.returnGate].pos);s.world.time+=10;h.command(a,"use",0);assert(s.world.system.id=="nacre" and s.tycoonFlight.gate)
-- Down/recovery without real destination proof cannot complete the job.
s.mode="down";s.world:dock(s);assert(phase(s)=="outbound" and not s.tycoonFlight);h.command(a,"tycoonSell",1);assert(s.p.credits==4950)
-- Actual redo route then destination dock commits arrival separately, NO sale yet.
h.refill();h.command(a,"launch");there(s,cfg.entry.pos);s.world.time+=10;h.command(a,"settlementEnter",1);there(s,s.world.system.byId.port.pos);h.command(a,"use",0);h.refill();h.command(a,"launch");there(s,s.world.system.byId[cfg.returnGate].pos);s.world.time+=10;h.command(a,"use",0)
there(s,s.world.system.byId.port.pos);h.command(a,"use",0);h.heartbeat();assert(phase(s)=="arrived" and s.p.credits==4950 and manifest(s).id==m.id)
-- Sale exact credit after durable accepted destination; lost ACK no optimistic payout.
h.refill();h.blocked=true;h.holdOp="tycoon-sell";h.holdKey="u201";old=copy(h.records.u201);local sale,held=h.begin(a,"tycoonSell",1);assert(held=="held tycoon-sell")
h.blocked=false;h.failKey="u201";h.throwReply=true;h.staleRead=true;h.oldRead=old;while coroutine.status(sale)~="dead" do go(sale) end
assert(h.storage.claimPending(a) and s.p.credits==4950 and h.records.u201.data.credits==5250 and not h.records.u201.data.tycoon.carriers[1].manifest)
h.throwReply,h.staleRead=false,false;assert(h.storage.resolveClaim(a,s.p,true));h.heartbeat();assert(s.p.credits==5250 and phase(s)=="empty" and s.p.tycoonManualHull==nil)
h.command(a,"tycoonSell",1);assert(s.p.credits==5250 and (h.opWrites["tycoon-sell"] or 0)==1)
assert(s.p.raidLedger.firstReceipt==raid and s.p.stationPilot.receipts[3]==commission and s.p.ore==ore and s.p.cells==cells and s.p.ship==hull)
-- Disable flag preserves migrated v6 state and wallet; no activity or new credit.
A.settlement.tycoon=false;assert(h.storage.save(a,s.p,false));assert(h.records.u201.data.version==7 and h.records.u201.data.credits==5250)
print("PASS real Main V7 seeded bulk: v6 preserve raid/commission, L1 owner, online clock/peer frames/lost produce ACK, load/unload, bound hull, actual launch/gate/dock, rejoin/down no arrival, redo same batch, arrival zero, sale lost ACK exactly once, off persistence")
`
const source=shim.replace('--MODULES--',()=>mods+body);const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(source,'TycoonManualMain',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}catch(e){const line=Number(String(e).match(/\]:(\d+):/)?.[1]);if(line)console.error(source.split("\n").slice(line-2,line+1).join("\n"));throw e}finally{vm.destroy()}
