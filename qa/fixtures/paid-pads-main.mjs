// Real Main, World and Storage with deterministic coroutine/DataStore mocks; never an online store.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync,readdirSync,existsSync} from 'node:fs'
import {join,dirname,resolve,isAbsolute} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=here
const args=process.argv.slice(2)
const positional=args.slice(0,2)
const freeTonnes=Number(args[2]||12)
assert([4,7,8,12].includes(freeTonnes))
const base=resolve(positional[0]||root)
const require=createRequire(import.meta.url)
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[here,base,join(base,'qa'),join(base,'../../.local/qa')]})))
const read=file=>{
    let text=readFileSync(join(base,file),'utf8').replace(/\r\n/g,'\n')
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
local Color3={fromRGB=function(r,g,b) return {r,g,b} end}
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
for(const n of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry','Profile','Obstacles','Collisions','Flight','StationProduction',...(existsSync(join(base,'src/Server/FreightRoute.lua'))?['FreightRoute']:[]),...(existsSync(join(base,'src/Server/FreightEscort.lua'))?['FreightEscort']:[]),'TycoonManual','Raid','Combat','World','StationWalkRules','StationBulkConsole','FactoryRoomDetail','StationWalkController']){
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
    function Run:IsStudio() return true end
    local Link={OnServerEvent=signal()}
    function Link:FireClient(player,snap)
        assert(player.Parent==Players,"detached player received a frame")
        h.frames[player]=(h.frames[player] or 0)+1
        h.lastSnap[player]=snap
    end
    modules.Link=Link
    local services={Players=Players,RunService=Run,HttpService=Http}
    game.GetService=function(_,k) assert(k~="DataStoreService","real store forbidden");return services[k] end
    game.GameId=1
    function game:BindToClose(fn) h.close=fn end
    local function warn(message) error(message) end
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
        function adapter.move(p,a,dir,speed)if not adapter.position(p,a) then return false end;a.direction=dir;a.authorizedSpeed=speed;return true end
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
        function p:Kick(msg) self.kicked=true;error(msg) end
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



local h=boot()
local player,s=h.join(201)
local p=s.p
local R=modules.StationWalkRules
local function tick(n) for _=1,n do h.heartbeat() end end
local function act(cmd,arg) h.command(player,cmd,arg or 1) end
act("stationWalkEnter");tick(3)
assert(player.Character and s.mode=="walk")
local center=s.stationWalkTicket.center
local function walk(point)
    local avatar=player.Character
    local goal=center+point
    for _=1,1600 do
        local d=goal-avatar.pos
        if d.Magnitude<.45 then act("stationWalkInput",{0,0});tick(1);return end
        local u=d.Unit
        if _%3==1 then act("stationWalkInput",{u.X,u.Z}) end
        tick(1);avatar.pos+=avatar.direction*(12/30)
    end
    error("avatar stopped before pad")
end
local function state() return h.lastSnap[player].station.walk end
local function view(id) for _,v in ipairs(state().views) do if v.id==id then return v end end end
local originalWallet,originalRev=p.credits,p.rev
assert(originalWallet==23200 and not p.stationCrew and not state().entitlements.crew1 and not state().entitlements.factory)
assert(state().prices.crew1==600 and state().prices.factory==25 and not state().prices.crew2 and not view("crew") and not view("factory"))
local other,otherS=h.join(202);h.command(other,"stationWalkEnter",1);tick(3)
local otherCenter=otherS.stationWalkTicket.center
player.Character.pos=otherCenter+R.purchasePads.crew1;tick(25)
assert(p.credits==originalWallet and otherS.p.credits==originalWallet and not p.stationCrew and not otherS.p.stationCrew)
h.leave(other)
-- Old interior F cannot fabricate the locked factory; position also must be
-- reached by valid movement, not a forged teleport or foreign room.
player.Character.pos=center+R.purchasePads.crew1;tick(25)
assert(not p.stationCrew and p.credits==originalWallet)
walk(V(187,3,0));walk(V(-145,3,0))
-- A pass through the narrow pad at 12 m/s takes < dwell threshold.
walk(V(-145,3,10));assert(not p.stationCrew and p.credits==originalWallet)
walk(V(-145,3,0))
p.credits=599
walk(R.purchasePads.crew1);tick(30)
assert(not p.stationCrew and p.credits==599 and not state().entitlements.crew1)
p.credits=originalWallet;tick(30);assert(not p.stationCrew,"standing still retried failed purchase")
walk(V(-145,3,0));walk(R.purchasePads.crew1);p.rev+=1;tick(30)
assert(not p.stationCrew and p.credits==originalWallet,"stale revision bought cabin")
walk(V(-145,3,0));walk(R.purchasePads.crew1);s.saving=true;tick(30);s.saving=false;tick(30)
assert(not p.stationCrew and p.credits==originalWallet,"pending save bought cabin")
walk(V(-145,3,0));walk(R.purchasePads.crew1);tick(30)
assert(p.credits==originalWallet-600 and Profile.cabin(p,s.id) and state().entitlements.crew1 and not state().entitlements.crew2 and not state().prices.crew1)
assert(state().crew.id=="pilot1" and state().crew.name=="Пилот 01" and state().crew.assigned==nil and view("crew") and not view("factory"))
local hiredRev=p.rev
assert(not Profile.cabin(p,202) and not Profile.hireCabin(p,s.id))
assert(h.storage.cabin(player,p,{profile=p})=="rejected")
tick(90);walk(V(-145,3,0));walk(R.purchasePads.crew1);tick(30)
assert(p.credits==originalWallet-600 and p.rev==hiredRev)
local restored=Profile.read(p);assert(Profile.cabin(restored,s.id) and restored.credits==p.credits and restored.rev==p.rev)
local broken=table.clone(p);broken.completed=table.clone(p.completed);broken.completed[Profile.cabinReceipt]=nil
assert(not Profile.cabin(broken,s.id),"receiptless crew exposed")
local legacy=Profile.new();assert(not Profile.read(legacy).stationCrew)
-- Enter factory pad, cancel by stepping off; preserve the same validated
-- six-second manufacturing transaction, price and stock, no install on F.
walk(V(-145,3,0));walk(V(101,3,0));walk(R.purchasePads.factory);tick(30)
assert(state().remaining and not p.tycoon and p.credits==originalWallet-600)
walk(V(101,3,0));tick(190)
assert(not p.tycoon and p.credits==originalWallet-600 and not state().entitlements.factory)
walk(R.purchasePads.factory);tick(210)
assert(p.tycoon and p.tycoon.factory==1 and #p.tycoon.stock==1 and p.credits==originalWallet-625 and state().entitlements.factory and not state().prices.factory)
assert(Profile.cabin(p,s.id) and Profile.cabin(Profile.read(p),s.id) and view("crew") and view("factory"))
tick(220);assert(#p.tycoon.stock==1 and p.credits==originalWallet-625,"factory plate repeated")
walk(R.factoryConsole);assert(state().nearFactory)
act("stationWalkOrder",p.rev);tick(185)
assert(#p.tycoon.stock==2 and p.credits==originalWallet-650 and Profile.cabin(p,s.id))
assert(next(h.records)==nil,"Studio test touched store")
print("PASS real Main/Storage physical pads: foreign/teleport/pass through/low funds/stale revision/pending, paid unassigned crew once, factory pad cancellation/commit, stock preserved, legacy and roundtrip, no store")

`
const source=shim.replace('--MODULES--',()=>mods+body);const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(source,'WorkshopMain',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}catch(e){const line=Number(String(e).match(/\]:(\d+):/)?.[1]);if(line)console.error(source.split("\n").slice(line-2,line+1).join("\n"));throw e}finally{vm.destroy()}

