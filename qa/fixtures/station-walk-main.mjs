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
    let text=readFileSync(existsSync(join(root,file))?join(root,file):join(base,file),'utf8').replace(/\r\n/g,'\n')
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
        text=text.replace(/tycoon=(?:true|false)/,'tycoon=true')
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
local oldTypeof=typeof;local function typeof(x) if getmetatable(x)==mt then return "Vector3" end return oldTypeof(x) end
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
for(const n of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry','Profile','Obstacles','Collisions','Flight','StationProduction',...(existsSync(join(base,'src/Server/FreightRoute.lua'))?['FreightRoute']:[]),...(existsSync(join(base,'src/Server/FreightEscort.lua'))?['FreightEscort']:[]),'TycoonManual','Raid','Combat','World','StationWalkRules','StationWalkController']){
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
    h.walkClock,h.walkRooms,h.walkAvatars=0,0,0
    local Walk=modules.StationWalkController
    local Rules=modules.StationWalkRules
    Walk.roblox=function()
        local adapter={now=function()return h.walkClock end,run=task.spawn}
        function adapter.connected(p)return p.Parent==Players end
        function adapter.createRoom(t)h.walkRooms+=1;return {ticket=t}end
        function adapter.destroyRoom(room)assert(not room.destroyed);room.destroyed=true;h.walkRooms-=1 end
        function adapter.spawnAvatar(p,room,t)local a={pos=t.center+Rules.spawn,alive=true};p.Character=a;h.walkAvatars+=1;return a end
        function adapter.destroyAvatar(p,a)if a then assert(not a.destroyed);a.destroyed=true;h.walkAvatars-=1;if p.Character==a then p.Character=nil end end end
        function adapter.position(p,a)if a and a.alive and p.Character==a and not a.destroyed then return a.pos end end
        function adapter.teleport(p,a,pos)if not adapter.position(p,a) then return false end;a.pos=pos;return true end
        function adapter.move(p,a,dir)if not adapter.position(p,a) then return false end;a.direction=dir;return true end
        return Walk.new(adapter)
    end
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
        h.walkClock+=1/30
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
assert(cfg.walk==false,"experimental flag must remain off")
-- Only this deterministic Main fixture enables walking in memory.
cfg.walk=not ${disabled ? "true" : "false"}
local Rules=modules.StationWalkRules
local h=boot()
local a,s=h.join(201,cfg.system,true,5000,seedCommission)
local b,peer=h.join(202,cfg.system,true,5000,seedL1)
h.command(a,"tycoonFactory",1);assert(s.p.version==6 and s.p.tycoonFactoryEnabled)
s.tycoonWork=Manual.workNeeded();h.refill();assert(#s.p.tycoon.stock==1 and s.p.tycoon.cycle==1)
local cash=s.p.credits;local batch=s.p.tycoon.stock[1];local raid=s.p.raidLedger.firstReceipt;local commission=s.p.stationPilot.receipts[3]
h.command(a,"stationWalkEnter",1);assert(s.mode=="dock" and h.walkRooms==0)
h.command(a,"launch");local plot=cfg.districtById[s.p.settlementDistrict]
h.refill();h.command(a,"nav",plot.index)
for _=1,2400 do h.heartbeat();if not s.nav then break end end
assert(s.mode=="space" and not s.nav and (s.pos-plot.pos).Magnitude<=plot.radius and s.vel.Magnitude<=A.surveySpeed)
h.refill()
local parked,hp,armor,shield,energy=s.pos,s.hp,s.armor,s.shield,s.energy
if ${disabled ? "true" : "false"} then h.command(a,"stationWalkEnter",1);assert(s.mode=="space" and h.walkRooms==0 and not h.lastSnap[a].station.walk);return "PASS actual Main walk OFF, V6 stock unchanged" end
assert(h.lastSnap[a].station.walk.canEnter)
h.command(a,"stationWalkEnter",1);h.refill()
local q=h.lastSnap[a].station.walk;assert(s.mode=="walk" and q.active and q.phase=="active" and #q.views==1 and h.walkRooms==1 and h.walkAvatars==1 and a.Character)
assert(not h.lastSnap[b].station.walk.active and #h.lastSnap[b].station.walk.views==0)
assert(not h.lastSnap[a].station.walk.nearFactory and not h.lastSnap[a].station.walk.nearConsole)
h.command(a,"stationWalkInput",{1,1});h.heartbeat();assert(a.Character.direction.Magnitude>.99 and a.Character.direction.Magnitude<=1.0001)
h.refill();assert(a.Character.direction.Magnitude==0)
-- Server-observed mock avatar walks in short bounded segments to the physical terminal.
local center=q.center
local function walkTo(point)
    local target=center+point
    while (target-a.Character.pos).Magnitude>.01 do
        local diff=target-a.Character.pos;a.Character.pos=a.Character.pos+diff.Unit*math.min(.3,diff.Magnitude);h.heartbeat()
    end
    for _=1,3 do h.heartbeat() end
end
walkTo(Rules.factoryConsole);assert(h.lastSnap[a].station.walk.nearFactory and not h.lastSnap[a].station.walk.nearConsole and not h.lastSnap[a].station.walk.canExit)
-- Geometry access does not yet authorize economic actions.
h.command(a,"tycoonFactory",2);h.command(a,"tycoonLoad",1);h.command(a,"repair",1);h.command(a,"home",0)
assert(s.mode=="walk" and s.p.tycoonFactoryEnabled and #s.p.tycoon.stock==1 and s.p.credits==cash)
h.command(a,"stationWalkExit",1);assert(s.mode=="walk","wrong terminal may not exit")
walkTo(Rules.loadingConsole);assert(h.lastSnap[a].station.walk.nearConsole and not h.lastSnap[a].station.walk.nearFactory)
walkTo(Rules.door);assert(h.lastSnap[a].station.walk.canExit)
h.refill();h.command(a,"stationWalkExit",1)
assert(s.mode=="space" and s.pos==parked and s.hp==hp and s.armor==armor and s.shield==shield and s.energy==energy and h.walkRooms==0 and h.walkAvatars==0)
assert(s.p.version==6 and s.p.tycoon.stock[1]==batch and s.p.credits==cash and s.p.raidLedger.firstReceipt==raid and s.p.stationPilot.receipts[3]==commission)
h.refill();h.command(a,"stationWalkEnter",1);h.refill();assert(h.walkRooms==1 and h.walkAvatars==1)
local leave=h.leave(a);while coroutine.status(leave)~="dead" do go(leave) end
assert(h.walkRooms==0 and h.walkAvatars==0)
local aa,r=h.join(201,cfg.system,true);assert(r.mode=="dock" and r.p.version==6 and r.p.tycoon.stock[1]==batch and r.p.credits==cash and not aa.Character)
print("PASS actual Main network walk: genuine course to own district, physical mock owner/camera/console, no factory/cargo/repair or ship change, return, disconnect/rejoin, V6 raid/commission/stock preserved")
`
const source=shim.replace('--MODULES--',()=>mods+body);const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(source,'TycoonManualMain',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}catch(e){const line=Number(String(e).match(/\]:(\d+):/)?.[1]);if(line)console.error(source.split("\n").slice(line-2,line+1).join("\n"));throw e}finally{vm.destroy()}
