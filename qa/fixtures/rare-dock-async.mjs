// Real Main, World and Storage with deterministic coroutine/DataStore mocks; never an online store.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync} from 'node:fs'
import {join,dirname,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=join(here,'../..')
const base=resolve(process.argv[2]||root)
const baseline=process.argv.includes('--baseline')
const require=createRequire(import.meta.url)
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[here,join(base,'.local/qa')]})))
const read=(file,where=base)=>readFileSync(join(where,file),'utf8').replace(/\r\n/g,'\n')
const place=process.argv.find(a=>a.endsWith('.rbxlx'))||join(base,'Perigee-Frontier-Horizons.rbxlx')
const station=execFileSync('python',['-B',join(base,'qa/fixtures/station.py'),place],{encoding:'utf8',windowsHide:true})
const shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station)
let mods=String.raw`
local os=table.clone(os)
local clock=3600
os.time=function() return clock end
local schedule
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
`
for(const n of ['Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','Combat','World']){
    const d=['Atlas','Chapter','DebrisField'].includes(n)?'Shared':'Server'
    mods+='modules.'+n+'=(function()\n'+read('src/'+d+'/'+n+'.lua',n==='World'&&!baseline?root:base)+'\nend)()\n'
}
const body=String.raw`
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local V=Vector3.new
local originalNetwork=World.network
local key="rare:rareRescue"
local reward=A.rareEvents[1].reward
local function boot()
    clock=3600
    schedule={}
    local h={records={},blocked=true,reject=false,claimAttempts=0,claimWrites=0,frames={},warnings={}}
    local Http={n=0}
    function Http:GenerateGUID() self.n+=1 return tostring(self.n) end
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
    end
    modules.Link=Link
    local db={}
    function db:GetAsync(k) if h.readBlocked then return nil end return copy(h.records[k]) end
    function db:UpdateAsync(k,transform)
        local prior=h.records[k]
        local value=transform(copy(prior))
        if not value then return nil end
        local firstClaim=prior and not prior.data.completed[key] and value.data.completed[key]
        if firstClaim then
            h.claimAttempts+=1
            if h.blocked then coroutine.yield("held claim") end
            if h.reject then return nil end
            h.claimWrites+=1
        end
        h.records[k]=copy(value)
        if firstClaim and h.loseReply then return nil end
        return copy(value)
    end
    local services={Players=Players,RunService=Run,HttpService=Http,DataStoreService={GetDataStore=function() return db end}}
    game.GetService=function(_,k) return services[k] end
    game.GameId=1
    function game:BindToClose(fn) h.close=fn end
    local function warn(message) table.insert(h.warnings,tostring(message)) end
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
    function h.join(id,system)
        if system and not h.records["u"..id] then
            local p=Profile.new() p.system=system p.seen.lab=true
            h.records["u"..id]={owner="",expires=0,data=p}
        end
        local p={UserId=id,DisplayName="QA"..id,Parent=Players}
        function p:Kick() self.kicked=true end
        Players.PlayerAdded.fn(p)
        assert(not p.kicked,"mock join failed")
        local w=network[system or "nacre"]
        return p,w.players[id]
    end
    function h.command(player,cmd,arg) Link.OnServerEvent.fn(player,cmd,arg) end
    function h.heartbeat()
        local frame=coroutine.create(function() Run.Heartbeat.fn(1/30) end)
        local yielded=go(frame)
        assert(coroutine.status(frame)=="dead","Heartbeat suspended: "..tostring(yielded))
    end
    function h.leave(player)
        player.Parent=nil
        local thread=coroutine.create(function() Players.PlayerRemoving.fn(player) end)
        local yielded=go(thread)
        return thread,yielded
    end
    function h.prepare(player,s)
        local w=s.world
        local row=A.rareEvents[1]
        h.command(player,"launch")
        s.pos,s.vel=row.pos,Vector3.zero
        h.command(player,"use")
        assert(s.rare and s.rare.stage=="scan","real scan did not start")
        w.time+=row.seconds+.01
        h.command(player,"use")
        assert(s.rare and s.rare.stage=="return" and s.nav=="port","real retreat did not start")
        s.pos,s.vel=V(0,0,-160),Vector3.zero
    end
    return h
end
local function normal(reject)
    local h=boot()
    local player,s=h.join(201,"nacre")
    local other,b=h.join(202,"thalas")
    local same,c=h.join(203,"nacre")
    h.command(other,"launch")
    h.command(same,"launch")
    h.prepare(player,s)
    local time=b.world.time
    local localTime=c.world.time
    h.reject=reject
    h.heartbeat()
    assert(s.mode=="dock" and s.saving and #h.schedule==1 and h.claimAttempts==1)
    assert(coroutine.status(h.schedule[1])=="suspended")
    assert(not s.p.completed[key] and s.p.credits==100 and h.claimWrites==0)
    -- Repeat the dock while write is pending, then send another command; one
    -- task and one transaction only, while a different system keeps moving.
    s.world:dock(s)
    h.command(player,"use")
    h.command(player,"launch")
    assert(s.mode=="dock" and #h.schedule==1 and h.claimAttempts==1)
    for i=1,3 do h.heartbeat() end
    assert(math.abs(b.world.time-time-4/30)<1e-8 and (h.frames[other] or 0)>=1,
        "other system did not progress and receive frames during held write")
    assert(math.abs(c.world.time-localTime-4/30)<1e-8 and (h.frames[same] or 0)>=1,
        "other player in same system did not progress during held write")
    h.blocked=false
    go(h.schedule[1])
    assert(coroutine.status(h.schedule[1])=="dead" and not s.saving)
    if reject then
        assert(s.rare and not s.p.completed[key] and s.p.credits==100 and h.claimWrites==0,"failure mutated profile")
        h.reject=false
        -- Rejection retains the normal manual use retry, without an auto retry loop.
        h.command(player,"use")
        assert(h.claimAttempts==2)
    end
    assert(s.p.completed[key] and s.p.credits==100+reward and not s.rare and h.claimWrites==1)
    h.command(player,"use")
    assert(s.p.credits==100+reward and h.claimWrites==1)
end
normal(false)
normal(true)
-- Departure while the write is held: the final save waits for the same lease,
-- persists exactly one payment and releases it; a rejoin cannot earn it again.
-- Include an acknowledged write and an identical durable claim with lost response.
for _,loseReply in ipairs({false,true}) do
    local h=boot()
    local player,s=h.join(301,"nacre")
    local other,b=h.join(302,"thalas")
    h.command(other,"launch")
    h.prepare(player,s)
    h.heartbeat()
    local leave,value=h.leave(player)
    assert(value=="wait" and coroutine.status(leave)=="suspended")
    assert(not s.world.players[301])
    local frames=h.frames[other] or 0
    for i=1,3 do h.heartbeat() end
    assert((h.frames[other] or 0)>frames,"departure blocked the other player")
    h.blocked=false
    h.loseReply,h.readBlocked=loseReply,loseReply
    go(h.schedule[1])
    assert(h.storage.claimPending(player)==loseReply,"lost reply must retain exact claim")
    go(leave)
    assert(coroutine.status(leave)=="dead" and #h.warnings==0)
    local record=h.records.u301
    assert(record.owner=="" and record.data.completed[key] and record.data.credits==100+reward and h.claimWrites==1)
    local fresh,new=h.join(301,"nacre")
    h.command(fresh,"use")
    assert(new.p.completed[key] and new.p.credits==100+reward and h.claimWrites==1)
end
-- Artificial deferred scheduling stress: duplicate arrival schedules one job,
-- and a stale job cannot mutate a replacement pilot's released/reacquired lease.
do
    local h=boot()
    local player,s=h.join(401,"nacre")
    h.prepare(player,s)
    h.schedule.defer=true
    h.heartbeat()
    assert(#h.schedule==1 and h.claimAttempts==0 and s.rareDockPending==s.rare)
    s.world:dock(s)
    assert(#h.schedule==1,"duplicate queued docking job")
    local leave=h.leave(player)
    assert(coroutine.status(leave)=="dead")
    local fresh,new=h.join(401,"nacre")
    go(h.schedule[1])
    assert(h.claimAttempts==0 and new.p.credits==100 and not new.p.completed[key] and not s.p.completed[key])
end
-- A departure (launch) before an artificially deferred callback cannot deliver
-- a dock-only claim, but a later valid docking can complete the original event.
do
    local h=boot()
    local player,s=h.join(402,"nacre")
    h.prepare(player,s)
    h.schedule.defer=true
    h.heartbeat()
    assert(#h.schedule==1 and h.claimAttempts==0)
    h.command(player,"launch")
    assert(s.mode=="space" and s.rare and s.rare.stage=="return")
    go(h.schedule[1])
    assert(h.claimAttempts==0 and s.p.credits==100 and not s.rareDockPending)
    h.schedule.defer=false h.blocked=false
    h.command(player,"home")
    s.pos,s.vel=V(0,0,-160),Vector3.zero
    h.heartbeat()
    assert(s.mode=="dock" and s.p.completed[key] and s.p.credits==100+reward and h.claimWrites==1)
end
-- Unpublished Studio / offline World mocks without main's port callback retain
-- immediate ordinary receipt delivery, without creating any coroutine.
do
    local h=boot()
    local w=h.network.nacre
    local p=Profile.new()
    local s=w:add(501,"offline",p,"session")
    w:command(s,"launch")
    local row=A.rareEvents[1]
    s.pos,s.vel=row.pos,Vector3.zero
    w:command(s,"use")
    w.time+=row.seconds+.01
    w:command(s,"use")
    assert(s.rare.stage=="return")
    w:dock(s)
    assert(p.completed[key] and p.credits==100+reward and #h.schedule==0)
end
print("PASS real Main Heartbeat + World docking: same/other system advances during held write, duplicate/failed retry, acknowledged/lost departure saves once, stale delayed job and early launch rejected, synchronous offline path")
`
const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(shim.replace('--MODULES--',()=>mods+body),'RareDockAsync',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}finally{vm.destroy()}
