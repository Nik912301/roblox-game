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
    let text=readFileSync(existsSync(join(root,file))?join(root,file):join(base,file),'utf8').replace(/\r\n/g,'\n')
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
mods+="modules.ActivityCatalog=(function()\n"+readFileSync(process.env.ACTIVITY_CATALOG||join(base,"src/Client/ActivityCatalog.lua"),"utf8")+"\nend)()\n";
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
local function manifest() return p.tycoon and p.tycoon.carriers[1].manifest end
local Catalog=modules.ActivityCatalog
local function row(id,state,action)
    local r=assert(Catalog.next(h.lastSnap[player],id),id)
    assert(r.state==state,id..": expected "..state.." got "..tostring(r.state))
    if action then assert(r.action==action,id..": expected "..action.." got "..tostring(r.action)) end
    return r
end
tick(3)
assert(p.credits==23200 and s.mode=="dock" and p.settlementDistrict=="logistics" and not p.tycoon)
assert(h.lastSnap[player].station.walk.canEnter,"cannot enter directly from main dock")
row("settlement:level:1","done");row("station:manual","available","stationEnter");assert(not p.tycoon and p.credits==23200)
-- Authority negatives: a fake [dock] position, missing paid receipt, low health,
-- PvP opt-in, or an unfinished operation must never spawn a room.
local originalPos,originalHP=s.pos,s.hp
local function denied()
    act("stationWalkEnter");assert(not player.Character and s.mode=="dock" and h.walkRooms==0)
end
s.pos=V(8000,0,0);denied();s.pos=originalPos
p.completed["settlement:level:1"]=nil;denied();p.completed["settlement:level:1"]=true
s.hp=0;denied();s.hp=originalHP
s.stationArenaOptIn=true;denied();s.stationArenaOptIn=nil
s.saving=true;denied();s.saving=nil
h.refill()
act("tycoonFactory");act("tycoonLoad");act("tycoonSell");assert(not p.tycoon)
act("stationWalkEnter")
tick(3)
assert(player.Character and s.mode=="walk" and h.lastSnap[player].station.walk.active,"no walk")
assert(s.stationWalkTicket.parkedMode=="dock" and s.stationWalkTicket.parkedPos==originalPos)
local center=s.stationWalkTicket.center
assert(R.roomHalf.X==210 and R.roomHalf.Z==125 and R.roomHalf.Y==24)
assert(R.slotSpacing==768 and R.slotSpacing-2*math.max(R.roomHalf.X,R.roomHalf.Z)>=348)
-- All 64 bounded slots are pairwise disjoint, including their wall margins.
assert(not R.center(0) and not R.center(65) and not R.center(1.5))
for i=1,R.maxSlots do for j=i+1,R.maxSlots do
    local d=R.center(i)-R.center(j)
    assert(math.abs(d.X)>2*R.roomHalf.X+2 or math.abs(d.Z)>2*R.roomHalf.Z+2,"overlapping slots")
end end
assert((h.lastSnap[player].station.walk.entryLook-center-R.spawnFacing).Magnitude<.001)
assert((R.spawn-V(187,3,104)).Magnitude<.001 and (R.door-V(187,3,112)).Magnitude<.001 and (R.loadingConsole-V(172,3,-27)).Magnitude<.001 and (R.factoryConsole-V(101,3,-27)).Magnitude<.001)
local views=h.lastSnap[player].station.walk.views
local wanted={"hangar","factory","loading","warehouse","command","captain","crew"}
assert(#views==#wanted and not p.tycoon,"prebuilt shell views must exist without invented production")
for i,view in ipairs(views) do
    assert(view.id==wanted[i] and #view.title>0 and R.inside(center,view.eye) and R.inside(center,view.target),"unsafe camera "..tostring(view.id))
end
assert(p.credits==23200 and s.p==p)

assert(R.inside(center,center+R.spawn) and R.inside(center,center+R.loadingConsole) and R.inside(center,center+R.factoryConsole))
-- A second active owner receives a distinct ticket/room, not the first owner's slot.
local other,otherS=h.join(202);h.command(other,"stationWalkEnter",1);tick(3)
assert(otherS.mode=="walk" and other.Character and h.walkRooms==2
    and (otherS.stationWalkTicket.center-center).Magnitude>=R.slotSpacing)
h.command(other,"stationWalkEnter",1);assert(h.walkRooms==2)
-- A client cannot reach or use another owner's console even through a forged
-- avatar displacement. Before and after the authoritative containment reset.
local otherCenter=otherS.stationWalkTicket.center
player.Character.pos=otherCenter+R.factoryConsole
assert(not R.canBuild(s.stationWalkTicket,s.world,s,player.Character.pos))
act("stationWalkOrder",p.rev);tick(3)
assert((player.Character.pos-center-R.spawn).Magnitude<.001 and not h.lastSnap[player].station.walk.remaining and not p.tycoon)
assert((other.Character.pos-otherCenter-R.spawn).Magnitude<.001 and otherS.mode=="walk")
h.leave(other);assert(h.walkRooms==1 and h.walkAvatars==1)
local function walk(point)
    local avatar=player.Character
    local goal=center+point
    for _=1,1000 do
        local d=goal-avatar.pos
        if d.Magnitude<.45 then act("stationWalkInput",{0,0});tick(4);return end
        local u=d.Unit
        if _%3==1 then act("stationWalkInput",{u.X,u.Z}) end
        tick(1)
        avatar.pos+=avatar.direction*(12/30)
    end
    error("avatar stopped before console")
end
act("stationWalkOrder",p.rev);tick(3);assert(not h.lastSnap[player].station.walk.remaining)
-- Follow the physical eastern hangar aisle and central corridor through the
-- room doors. Never take a shortcut diagonally through industrial partitions.

act("stationWalkInput",{1,1,true});tick(1);assert(player.Character.authorizedSpeed==22 and player.Character.direction.Magnitude<=1.0001)
act("stationWalkInput",{1,0,false});tick(1);assert(player.Character.authorizedSpeed==12)
act("stationWalkInput",{1,0,999});tick(1);assert(player.Character.authorizedSpeed==12)
act("stationWalkInput",{1,0,true});tick(1);assert(player.Character.authorizedSpeed==22)
act("stationWalkInput",{0,0,true});tick(1);assert(player.Character.authorizedSpeed==12 and player.Character.direction.Magnitude==0)
act("stationWalkInput",{1,0,true});tick(1);assert(player.Character.authorizedSpeed==22)
tick(20);assert(player.Character.authorizedSpeed==12 and player.Character.direction.Magnitude==0)
act("stationWalkInput",{1,0,true});tick(1);act("stationWalkReview",1);tick(1);assert(player.Character.authorizedSpeed==12 and player.Character.direction.Magnitude==0)
act("stationWalkReview",2)
print("PASS sprint speed, normalized diagonal, key release, malformed flag, zero input, lease expiry, management review")
walk(V(187,3,0));walk(V(101,3,0));walk(R.factoryConsole)
assert(h.lastSnap[player].station.walk.nearFactory);row("station:manual","available","stationOrder")
act("stationWalkReview",1);act("stationWalkOrder",p.rev);tick(4);assert(not h.lastSnap[player].station.walk.remaining)
act("stationWalkReview",2)
local originalRev=p.rev
local originalWallet=p.credits
act("stationWalkOrder",originalRev);tick(10);assert(h.lastSnap[player].station.walk.remaining)
act("stationWalkReview",1);tick(190)
assert(not p.tycoon and p.rev==originalRev and p.credits==originalWallet and not h.lastSnap[player].station.walk.remaining,"review cancellation sold or installed phantom factory")
act("stationWalkReview",2)
act("stationWalkOrder",originalRev);tick(10);assert(h.lastSnap[player].station.walk.remaining)
walk(V(101,3,0));tick(190)
assert(not p.tycoon and p.rev==originalRev and p.credits==originalWallet and not h.lastSnap[player].station.walk.remaining,"leaving terminal sold or installed phantom factory")
walk(R.factoryConsole)
act("stationWalkOrder",originalRev+1);tick(190)
assert(not p.tycoon and p.rev==originalRev and p.credits==originalWallet,"future revision purchased")
print("PASS review and physical departure cancel unpaid order; stale revision cannot install")
for i=1,2 do
    local rev=p.rev
    act("stationWalkOrder",rev);act("stationWalkOrder",rev)
    tick(10);assert(p.credits==23200-25*(i-1) and h.lastSnap[player].station.walk.remaining,"must wait for build");assert(row("station:manual","active").action~="stationOrder","duplicate order action")
    tick(177)
    assert(p.version==7 and p.tycoon and #p.tycoon.stock==i and p.credits==23200-25*i,"order "..i.." "..tostring(s.message))
    act("stationWalkOrder",rev);tick(3);assert(not h.lastSnap[player].station.walk.remaining)
end
assert(p.tycoon.schema==2 and p.tycoon.stock[1]==1 and p.tycoon.stock[2]==2)
local actualLedger=p.tycoon
local foreign=table.clone(actualLedger);foreign.owner="999"
p.tycoon=foreign;tick(3)
assert(h.lastSnap[player].station.walk.amount==0,"foreign ledger displayed as stock")
local fake=table.clone(actualLedger);fake.factory=2
p.tycoon=fake;tick(3)
assert(h.lastSnap[player].station.walk.amount==0,"uninstalled factory tier displayed as stock")
p.tycoon=actualLedger;tick(3)
assert(h.lastSnap[player].station.walk.amount==2,"valid ledger lost after rejected presentation")
print("PASS validated owner/tier presentation with stock recovery")
act("stationWalkLoad",p.rev);assert(not manifest(),"remote loading")
walk(V(101,3,0));walk(V(172,3,0));walk(R.loadingConsole)
local rev=p.rev
assert(h.lastSnap[player].station.walk.nearConsole);row("station:manual","active","stationLoad")
for free=3,8 do
    p.ore=12-free
    tick(3)
    assert(h.lastSnap[player].station.walk.amount==math.min(2,math.floor(free/4)),"tonnes "..free)
    if free==3 then assert(row("station:manual","active").action~="stationLoad","overfull action");act("stationWalkLoad",rev);assert(not manifest()) end
end
local freeTonnes=${freeTonnes}
p.ore=12-freeTonnes
local amount=math.min(2,math.floor(freeTonnes/4))
local finalCash=23150+amount*150
act("stationWalkLoad",rev);tick(4)
assert(manifest() and manifest().phase=="reserved" and #manifest().batches==amount,"no load "..tostring(s.message))
assert(#p.tycoon.stock==2-amount and A.stationCargo(p)==4*amount and A.cargo(p)==12-freeTonnes+4*amount and A.cargo(p)<=12 and p.credits==23150)
act("stationWalkLoad",rev);act("stationWalkExit");assert(s.mode=="walk")
walk(V(172,3,0));walk(V(187,3,0));walk(R.door);act("stationWalkExit");tick(6)
assert(s.mode=="dock" and s.pos==originalPos and not player.Character and h.walkRooms==0)
assert(s.hp==originalHP and manifest().phase=="reserved" and p.credits==23150,"reboard changed wear, money or departure")
act("tycoonSell");assert(p.credits==23150 and manifest().phase=="reserved")
act("launch");tick(6)
assert(s.mode=="space" and manifest().phase=="outbound","real dock launch has no departure "..tostring(s.message))
print("PASS Main: purchased base, walked to two terminals, review read-only, two paid orders, full hold rejection, V7 "..(4*amount).." t, reboard")
local function route(site)
    act("nav",site.index);assert(s.nav==site.id,"route refused "..tostring(s.message))
    for _=1,1600 do
        tick(1)
        assert(not s.impactAt and s.mode~="down","impact")
        if not s.nav then assert(A.near(s.pos,s.world.system)==site,"wrong site");return end
    end
    error("flight timeout "..site.id)
end
act("tycoonSell");assert(p.credits==23150)
route(s.world.system.byId.gate)
act("use");tick(4);assert(p.system=="nacre" and manifest().phase=="outbound","gate failed")
act("tycoonSell");assert(p.credits==23150)
route(s.world.system.byId.port)
tick(7)
assert(s.mode=="dock" and manifest().phase=="arrived","arrival proof "..tostring(s.message))
assert(p.credits==23150,"premature credit")
act("tycoonSell");tick(4)
assert(p.credits==finalCash and not manifest() and A.cargo(p)==12-freeTonnes and #p.tycoon.stock==2-amount,"sale failed "..tostring(s.message))
act("tycoonSell");tick(4);assert(p.credits==finalCash)
assert(next(h.records)==nil and not player.kicked)
print("PASS actual gate, dock at Nacre, no arrival credit, sale +"..(amount*150).." once, replay rejected, no saves")
h.leave(player)
`
const source=shim.replace('--MODULES--',()=>mods+body);const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(source,'WorkshopMain',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}catch(e){const line=Number(String(e).match(/\]:(\d+):/)?.[1]);if(line)console.error(source.split("\n").slice(line-2,line+1).join("\n"));throw e}finally{vm.destroy()}

