// Real Main, World and Storage with deterministic coroutine/DataStore mocks; never an online store.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync,readdirSync,existsSync} from 'node:fs'
import {join,dirname,resolve,isAbsolute} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=resolve(here,'../..')
const args=process.argv.slice(2)
if(args.includes('--help')||args.includes('-h')){
    console.log('Usage: node qa/fixtures/station-commission-main.mjs [candidate-root] [place.rbxlx] [--disabled] [--raid-off]\nDefault: commissioning and repeat raid enabled in memory. --disabled: commissioning off, repeat raid remains enabled. --raid-off: commissioning on, raid off (both flags can be combined). All writes are in-memory mock only.\nRequires Node, luau-web, Python (PYTHON override). If place is omitted, candidate root must contain exactly one .rbxlx.')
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
    let text=readFileSync(process.env.PATCH_ROOT&&existsSync(join(process.env.PATCH_ROOT,file))?join(process.env.PATCH_ROOT,file):join(base,file),'utf8').replace(/\r\n/g,'\n')
    if(file==='src/Shared/Atlas.lua'){
        // Exercise both feature states regardless of the candidate's default.
        // Never modify the source on disk.
        const enabled=raidOff?'false':'true'
        const repeat=raidOff?'false':'true'
        const region=/enabled=(?:true|false),id="cinderReach",repeatable=(?:true|false)/g
        const arena=/arena=\{enabled=(?:true|false),id="cinderContest"/g
        assert.equal([...text.matchAll(region)].length,1,'Missing or ambiguous raid feature flag')
        assert.equal([...text.matchAll(arena)].length,1,'Missing or ambiguous arena feature flag')
        const prod=/production=(?:true|false),system="outlands"/g
        assert.equal([...text.matchAll(prod)].length,1,'Missing or ambiguous commissioning flag')
        text=text.replace(region,'enabled='+enabled+',id="cinderReach",repeatable='+repeat).replace(arena,'arena={enabled='+enabled+',id="cinderContest"').replace(prod,'production='+(!disabled?'true':'false')+',system="outlands"')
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
local builtinTypeof=typeof
local function typeof(x) if getmetatable(x)==mt then return "Vector3" end return builtinTypeof(x) end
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
const shared=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','Atlas','Chapter','DebrisField']
if(existsSync(join(base,'src/Shared/PortHubGeometry.lua'))) shared.push('PortHubGeometry')
if(existsSync(join(base,'src/Shared/TycoonDeliveryRules.lua'))) shared.push('TycoonDeliveryRules')
for(const n of [...shared,'Profile','Obstacles','Collisions','Flight','StationProduction',...(existsSync(join(base,'src/Server/TycoonManual.lua'))?['TycoonManual']:[]),'Raid','Combat','World']){
    const d=shared.includes(n)?'Shared':'Server'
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
local function boot(studio)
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
    function Run:IsStudio() return studio==true end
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
        local beforeStation=prior.data.stationPilot and #prior.data.stationPilot.receipts or 0
        local afterStation=value.data.stationPilot and #value.data.stationPilot.receipts or 0
        if afterStation~=beforeStation then return "commission"..afterStation end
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



local cfg=A.settlement;local Pilot=modules.StationPilotRules
local function there(s,pos)s.pos,s.vel,s.mode,s.nav,s.input,s.grace=pos,Vector3.zero,"space",nil,{},0 end
local function seedL3(p)
    p.sail=true;p.seen.lab=true;p.seen.jade=true;p.chapter2.done.C03=true
    p.completed["settlement:level:1"]=true;p.completed["settlement:project:survey"]=true;p.completed["settlement:level:2"]=true;p.completed["settlement:project:terminal"]=true;p.completed["settlement:level:3"]=true;p.settlementDistrict="logistics"
    p.ore=1;p.cells=1
end
local function seedRaidAndL3(p)
    seedL3(p);local ledger=assert(P.migrate({},3000));local r=P.receipt(3000,"commission-raid",1)
    ledger=assert(P.reserve(ledger,r,3000));ledger=assert(P.sell(ledger,r,3000));p.raidLedger=ledger;p.version=3
end
local function snapshot(s)return assert(Pilot.snapshot(s.p,tostring(s.id))) end
local function assertStage(s,rev) local state=snapshot(s);assert(state.revision==rev and state.isolite==(rev==1 and 1 or 0) and state.kit==(rev==2 and 1 or 0) and state.installed==(rev==3)) end
if not cfg.production then
    local h=boot();local a,sa=h.join(90,cfg.system,true,5000,function(p)
        seedRaidAndL3(p);p.stationPilot={schema=1,owner="90",district=p.settlementDistrict,receipts={Pilot.steps[1].receipt}};p.version=4
    end)
    assert(sa.p.version==4 and sa.p.raidLedger.firstReceipt and snapshot(sa).revision==1)
    there(sa,cfg.projects.survey.pos);h.command(a,"stationCommission",1);assert(snapshot(sa).revision==1 and sa.p.credits==5000 and not sa.world:snapshot(sa).station.production)
    assert(h.storage.save(a,sa.p,false));assert(h.records.u90.data.version==4 and h.records.u90.data.stationPilot.receipts[1]==Pilot.steps[1].receipt)
    return "PASS production-off preserves v4 receipt and raid ledger; no commissioning actions"
end
-- All stages, exact acknowledgement and a second independent pilot.
do
 local h=boot();local a,sa=h.join(101,cfg.system,true,5000,seedRaidAndL3);local b,sb=h.join(102,cfg.system,true,5000,seedL3)
 local w=sa.world;assert(w.system.id==cfg.system and sa.p.version==3);local oldRaid=sa.p.raidLedger.firstReceipt;local ore,cells=sa.p.ore,sa.p.cells
 assertStage(sa,0);assert(w:snapshot(sa).station.production.revision==0)
 -- Invalid remote action, wrong location/mode/speed/order never create proof.
 h.command(a,"stationCommission",2);there(sa,cfg.projects.terminal.pos);h.command(a,"stationCommission",1)
 there(sa,cfg.projects.survey.pos);sa.vel=V(0,0,A.surveySpeed+1);h.command(a,"stationCommission",1);assertStage(sa,0)
 h.refill();there(sa,cfg.projects.survey.pos);h.blocked=true;h.holdOp="commission1";h.holdKey="u101";local oldA=copy(h.records.u101)
 local checkTicket,why=modules.StationProduction.prepare(w,sa,sa.id,"collect",sa.p.rev,0);assert(checkTicket,"prepare "..tostring(why));local tmp=Profile.read(sa.p);local key,stageWhy=modules.StationProduction.stage(checkTicket,tmp);assert(key,"stage "..tostring(stageWhy));tmp.version=4;assert(modules.StationProduction.permits(sa.p,tmp,sa.id,key),"permit false");local collect,held=h.begin(a,"stationCommission",1);assert(held=="held commission1" and sa.saving and w:snapshot(sa).station.production.pending and w:snapshot(sa).station.production.revision==0,"held="..tostring(held).." message="..tostring(sa.message).." attempts="..tostring(h.opAttempts.commission1))
 h.command(a,"stationCommission",1);assert((h.opAttempts.commission1 or 0)==1)
 there(sb,cfg.projects.survey.pos);h.command(b,"stationCommission",1);assertStage(sb,1)
 local frames=h.frames[b] or 0;for _=1,3 do h.heartbeat() end;assert((h.frames[b] or 0)>frames)
 h.blocked=false;h.failKey="u101";h.throwReply=true;h.staleRead=true;h.oldRead=oldA
 while coroutine.status(collect)~="dead" do go(collect) end
 assert(h.storage.claimPending(a) and h.records.u101.data.stationPilot and h.records.u101.data.stationPilot.receipts[1]==Pilot.steps[1].receipt and snapshot(sa).revision==0 and sa.p.credits==5000,"pending="..tostring(h.storage.claimPending(a)).." localRev="..snapshot(sa).revision.." durable="..tostring(h.records.u101.data.stationPilot~=nil).." note="..tostring(sa.message))
 h.throwReply,h.staleRead=false,false
 h.command(a,"stationCommission",1);h.heartbeat();assertStage(sa,1);assert(sa.p.version==4 and sa.p.raidLedger.firstReceipt==oldRaid and sa.p.ore==ore and sa.p.cells==cells and sa.p.credits==5000)
 assert((h.opWrites.commission1 or 0)==2) -- once per distinct account
 -- Independently migrated version4 pilot without a raid ledger later reserves and banks
 -- through the existing trusted raid storage callback; commissioning prefix is invariant.
 assert(sb.p.version==4 and not sb.p.raidLedger and snapshot(sb).revision==1)
 local oldStation=sb.p.stationPilot.receipts[1];local raidReceipt=P.receipt(h.getClock(),"after-commissioning",1)
 sb.p.system=A.raid.system
 if A.raid.repeatable then
   assert(h.storage.raidTransition(b,sb.p,"reserve",raidReceipt,"space")=="committed")
   assert(h.storage.raidTransition(b,sb.p,"sell",raidReceipt,"dock")=="committed" and sb.p.version==4 and sb.p.stationPilot.receipts[1]==oldStation and sb.p.credits==5150)
   assert(Profile.read(sb.p).raidLedger.firstReceipt==raidReceipt and Profile.read(sb.p).stationPilot.receipts[1]==oldStation)
 else
   assert(h.storage.raidTransition(b,sb.p,"reserve",raidReceipt,"space")=="rejected")
   assert(h.storage.raidTransition(b,sb.p,"sell",raidReceipt,"dock")=="rejected")
   assert(sb.p.version==4 and not sb.p.raidLedger and sb.p.stationPilot.receipts[1]==oldStation and sb.p.credits==5000)
   sb.p.system=cfg.system
 end
 w:dock(sa);h.refill();h.command(a,"stationCommission",2);assertStage(sa,2)
 there(sa,cfg.projects.terminal.pos);h.command(a,"use",0);assertStage(sa,3)
 local q=w:snapshot(sa).station.production;assert(q.installed and q.revision==3 and not q.nextStep and not q.activeTask and not q.canAct)
 h.command(a,"stationCommission",3);assert((h.opWrites.commission3 or 0)==1 and sa.p.credits==5000 and sa.p.ore==ore and sa.p.cells==cells)
 local leave=h.leave(a);while coroutine.status(leave)~="dead" do go(leave) end
 local aa,sr=h.join(101,cfg.system,true);assertStage(sr,3);assert(sr.p.version==4 and sr.p.raidLedger.firstReceipt==oldRaid and sr.p.stationPilot.owner=="101" and sr.p.credits==5000)
end
-- Conditional retry of old ticket after context epoch invalidation: never writes new receipt.
do
 local h=boot();local a,s=h.join(201,cfg.system,true,5000,seedL3);local w=s.world;there(s,cfg.projects.survey.pos)
 h.blocked=true;h.holdOp="commission1";h.holdKey="u201";local co,held=h.begin(a,"stationCommission",1);assert(held=="held commission1")
 s.productionEpoch+=1;s.pos=cfg.projects.survey.pos;h.records.u201=copy(h.records.u201) -- force CAS transform retry
 h.blocked=false;while coroutine.status(co)~="dead" do go(co) end
 assert(h.casRetries>=1 and not h.records.u201.data.stationPilot and snapshot(s).revision==0 and not h.storage.claimPending(a))
 h.refill();h.command(a,"stationCommission",1);assertStage(s,1)
end
-- Malformed owner cannot be loaded as another account; exact v4 prefix required.
do
 local h=boot();local a,s=h.join(301,cfg.system,true,5000,function(p)seedL3(p);p.version=4;p.stationPilot={schema=1,owner="999",district=p.settlementDistrict,receipts={Pilot.steps[1].receipt}} end,true)
 assert(not s,"foreign owner profile loaded")
end
-- Regression: the released factory upgrades Profile to v6 BEFORE
-- commissioning. A later zero-credit stage must not downgrade its schema.
do
 local h=boot();local a,s=h.join(401,cfg.system,true,5000,seedRaidAndL3)
 assert(s.mode=="dock" and cfg.tycoon)
 h.command(a,"tycoonFactory",1);assert(s.p.version==6 and s.p.tycoon and h.records.u401.data.version==6)
 local ledger=copy(s.p.tycoon);local oldRaid=s.p.raidLedger.firstReceipt
 local w=s.world;there(s,cfg.projects.survey.pos);h.refill();h.command(a,"stationCommission",1)
 assert(snapshot(s).revision==1 and s.p.version==6 and s.p.tycoon and h.records.u401.data.version==6,
    "REGRESSION: commissioning rejects or downgrades a valid V6 factory profile")
 w:dock(s);h.refill();h.command(a,"stationCommission",2);assertStage(s,2)
 there(s,cfg.projects.terminal.pos);h.refill();h.command(a,"stationCommission",3);assertStage(s,3)
 assert(s.p.version==6 and s.p.tycoon.owner==ledger.owner and s.p.tycoon.batchSeq==ledger.batchSeq and s.p.raidLedger.firstReceipt==oldRaid and s.p.credits==5000)
 local leave=h.leave(a);while coroutine.status(leave)~="dead" do go(leave) end
 local aa,rejoined=h.join(401,cfg.system,true);assertStage(rejoined,3)
 assert(rejoined.p.version==6 and rejoined.p.tycoon.owner=="401" and rejoined.p.raidLedger.firstReceipt==oldRaid)
 -- Same World session fallback, no Main storage callback. Use canonical V6
 -- state owned by this exact live actor, not a copied foreign profile.
 local profile=Profile.read(rejoined.p);profile.stationPilot=nil
 local localWorld=World.new(cfg.system);local session=localWorld:add(401,"QA",profile,"session")
 there(session,cfg.projects.survey.pos);localWorld:command(session,"stationCommission",1)
 assertStage(session,1);assert(session.p.version==6 and Profile.read(session.p).tycoon.owner=="401")
 -- Roblox Studio's actual Storage no-store path (Main normally provides it).
 local hStudio=boot(true);local localWorld2=World.new(cfg.system);local profile2=Profile.read(rejoined.p);profile2.stationPilot=nil
 local localPilot=localWorld2:add(401,"QA",profile2,"session")
 localPilot.stationCommission=function(ticket)return hStudio.storage.stationCommission({UserId=401},localPilot.p,ticket) end
 there(localPilot,cfg.projects.survey.pos);localWorld2:command(localPilot,"stationCommission",1)
 assertStage(localPilot,1);assert(localPilot.p.version==6 and Profile.read(localPilot.p).tycoon.owner=="401")

end
print("PASS real Main commissioning: L3 and exact sites/order, held/lost ACK, other pilot frames, zero wallet/cargo, v3 raid preservation, v4 reload, stale epoch CAS rejection, foreign owner denied")
`
const source=shim.replace('--MODULES--',()=>mods+body);const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(source,'CommissionMain',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}catch(e){const line=Number(String(e).match(/\]:(\d+):/)?.[1]);if(line)console.error(source.split("\n").slice(line-2,line+1).join("\n"));throw e}finally{vm.destroy()}
