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
        text=text.replace('tycoon=false','tycoon='+(!disabled&&!raidOff?'true':'false')).replace('tycoonRental=false','tycoonRental='+(!disabled&&!raidOff?'true':'false')).replace('rentalEscortsReady=false','rentalEscortsReady='+(!disabled&&!raidOff?'true':'false'))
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
for(const n of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','StationProduction','FreightRoute','FreightEscort','TycoonManual','Raid','Combat','World']){
    const d=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField'].includes(n)?'Shared':'Server'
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
            local bc,ac=beforeT.carriers[2],afterT.carriers[2]
            local bm2,am2=bc.manifest,ac.manifest
            if not bm2 and am2 then return "rental-reserve" end
            if bm2 and not am2 then return bm2.phase=="arrived" and "rental-sale" or "rental-cancel" end
            if bm2 and am2 and bm2.phase~=am2.phase then return am2.phase=="outbound" and "rental-depart" or "rental-arrival" end
            if bm2 and am2 and bm2.checkpoint~=am2.checkpoint then return "rental-gate" end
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
local function seedL1(p)p.completed["settlement:level:1"]=true;p.settlementDistrict="logistics" end
local function cargo(s)local c=s.p.tycoon and s.p.tycoon.carriers[2];return c and c.manifest,c end
local h=boot();local a,s=h.join(201,cfg.system,true,5000,seedL1);local b,peer=h.join(202,cfg.system,true,5000,seedL1)
if not cfg.tycoonRental then h.command(a,"tycoonRent",1);assert(not s.p.tycoon and s.p.credits==5000);return "PASS rental-off no fee or stock" end
-- Synthetic flag flip only: escort formation is separately tested, not a live claim.
h.command(a,"tycoonFactory",1);s.tycoonWork=Manual.workNeeded()-.3;for i=1,20 do h.heartbeat() end
assert(#s.p.tycoon.stock==1 and s.p.credits==4975);h.command(a,"tycoonFactory",2);assert(not s.p.tycoonFactoryEnabled)
local world=s.world;local mgr=assert(world.freightManager);assert(world.escortManager)
local seen={}
local function inspect(moving)
    for _,system in ipairs({cfg.system,"nacre"}) do
        local contacts=world.network[system]:contacts();local parents={};local escorts={}
        for _,c in ipairs(contacts) do
            if c.freight and not c.escort then parents[c.id]=c end
            if c.escort then table.insert(escorts,c) end
        end
        for _,c in ipairs(escorts) do
            assert(moving and parents[c.parentId] and c.ship==2 and c.hull==2 and c.visualOnly and c.rental and not c.hp and not c.owner)
            assert(c.id==c.parentId..":escort:1" or c.id==c.parentId..":escort:2")
        end
        if not moving then assert(#escorts==0 and next(parents)==nil) end
        if #escorts>0 then assert(#escorts==2 and escorts[1].id~=escorts[2].id);seen[system]=true end
    end
end
-- Explicit rental cancellation before actual launch refunds once, same stock.
h.command(a,"tycoonRent",1);local first,c=cargo(s);assert(first and first.phase=="reserved" and c.kind=="rental" and s.p.credits==4915 and #s.p.tycoon.stock==0)
h.command(a,"tycoonRentalCancel",1);assert(not cargo(s) and #s.p.tycoon.stock==1 and s.p.credits==4975)
h.command(a,"tycoonRentalCancel",1);assert(s.p.credits==4975)
-- Atomic rental fee+reserve lost ACK; no runner before durable profile proof.
h.refill();h.blocked=true;h.holdOp="rental-reserve";h.holdKey="u201";local old=copy(h.records.u201)
local rent,held=h.begin(a,"tycoonRent",1);assert(held=="held rental-reserve" and not cargo(s) and s.p.credits==4975)
local frame=h.frames[b] or 0;for i=1,3 do h.heartbeat() end;assert((h.frames[b] or 0)>frame and not cargo(s))
h.blocked=false;h.failKey="u201";h.throwReply=true;h.staleRead=true;h.oldRead=old;while coroutine.status(rent)~="dead" do go(rent) end
assert(h.storage.claimPending(a) and not cargo(s) and h.records.u201.data.tycoon.carriers[2].manifest and h.records.u201.data.credits==4915)
h.throwReply,h.staleRead=false,false;assert(h.storage.resolveClaim(a,s.p,true));local m,slot=cargo(s);assert(m.id~=first.id and m.batch==first.batch and s.p.credits==4915)
-- Durable departure ACK frozen at origin; no travel movement before it.
h.blocked=true;h.holdOp="rental-depart";h.holdKey="u201";h.heldJobs={};h.heartbeat();assert(#h.heldJobs==1 and h.heldJobs[1].yielded=="held rental-depart")
local depart=h.heldJobs[1].thread;local v=assert(mgr.snapshot(s.id,m.id));assert(v.status=="await_depart" and v.travelled==0 and cargo(s).phase=="reserved")
for i=1,8 do h.heartbeat() end;assert(mgr.snapshot(s.id,m.id).travelled==0 and #mgr.contacts(cfg.system)==0);inspect(false)
h.command(a,"tycoonLoad",1);h.command(a,"tycoonRentalCancel",1);assert(not s.p.tycoon.carriers[1].manifest and s.p.credits==4915)
h.blocked=false;while coroutine.status(depart)~="dead" do go(depart) end;assert(cargo(s).phase=="outbound");h.heartbeat();assert(mgr.snapshot(s.id,m.id).status=="flying")
-- Actual protected route reaches gate and freezes again until durable checkpoint1.
h.blocked=true;h.holdOp="rental-gate";h.holdKey="u201";h.heldJobs={}
for i=1,2400 do h.heartbeat();if #h.heldJobs>0 then break end;inspect(true) end
assert(seen[cfg.system]);inspect(false)
assert(#h.heldJobs==1 and h.heldJobs[1].yielded=="held rental-gate");local gt=h.heldJobs[1].thread;v=assert(mgr.snapshot(s.id,m.id));assert(v.status=="await_gate" and v.system=="nacre" and cargo(s).checkpoint==0 and v.travelled>100)
local at=v.travelled;for i=1,5 do h.heartbeat() end;assert(mgr.snapshot(s.id,m.id).travelled==at and s.p.credits==4915)
h.blocked=false;while coroutine.status(gt)~="dead" do go(gt) end;assert(cargo(s).checkpoint==1)
-- Disconnect/rejoin resumes from durable reciprocal Nacre gate, no second fee.
local leave=h.leave(a);while coroutine.status(leave)~="dead" do go(leave) end;h.heartbeat();assert(not mgr.snapshot(201,m.id));inspect(false)
local aa,ss=h.join(201,cfg.system,true);a,s=aa,ss;assert(cargo(s).id==m.id and cargo(s).checkpoint==1 and s.p.credits==4915)
h.heartbeat();v=assert(mgr.snapshot(s.id,m.id));assert(v.system=="nacre" and v.leg==2 and v.travelled<100)
-- Actual Nacre dock proof still earns nothing until paid sale transaction.
h.blocked=true;h.holdOp="rental-arrival";h.holdKey="u201";h.heldJobs={}
for i=1,2400 do h.heartbeat();if #h.heldJobs>0 then break end;inspect(true) end
assert(seen.nacre);inspect(false)
assert(#h.heldJobs==1 and h.heldJobs[1].yielded=="held rental-arrival" and mgr.snapshot(s.id,m.id).status=="await_arrival" and s.p.credits==4915)
local arr=h.heldJobs[1].thread;h.blocked=false;while coroutine.status(arr)~="dead" do go(arr) end;assert(cargo(s).phase=="arrived" and s.p.credits==4915)
-- Exact automatic sale once, lost ACK and rejoin. No auto-rent or extra stock.
h.blocked=true;h.holdOp="rental-sale";h.holdKey="u201";h.heldJobs={};old=copy(h.records.u201);h.heartbeat();assert(#h.heldJobs==1 and h.heldJobs[1].yielded=="held rental-sale")
local sale=h.heldJobs[1].thread;h.blocked=false;h.throwReply=true;h.staleRead=true;h.oldRead=old;while coroutine.status(sale)~="dead" do go(sale) end
assert(h.storage.claimPending(a) and s.p.credits==4915 and h.records.u201.data.credits==5065 and h.records.u201.data.tycoon.carriers[2].kind=="empty")
h.throwReply,h.staleRead=false,false;assert(h.storage.resolveClaim(a,s.p,true));for i=1,5 do h.heartbeat() end
assert(s.p.credits==5065 and not cargo(s) and #s.p.tycoon.stock==0 and (h.opWrites["rental-sale"] or 0)==1 and not mgr.snapshot(s.id,m.id));inspect(false)
for i=1,30 do h.heartbeat() end;assert(s.p.credits==5065 and not cargo(s))
A.settlement.tycoonRental=false;assert(h.storage.save(a,s.p,false) and h.records.u201.data.tycoon.rentalSeq==2)
print("PASS real Main rental bridge + two actual escorts: atomic rent/refund, lost fee ACK, no launch until depart ACK, actual gate and durable checkpoint, reconnect rebind, real dock arrival no credit, one sale lost ACK, no auto-rent, off persistence")
`
const source=shim.replace('--MODULES--',()=>mods+body);const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(source,'TycoonManualMain',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}catch(e){const line=Number(String(e).match(/\]:(\d+):/)?.[1]);if(line)console.error(source.split("\n").slice(line-2,line+1).join("\n"));throw e}finally{vm.destroy()}
