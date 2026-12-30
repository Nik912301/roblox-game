// Targeted real World/Flight/Storage test with simulated clock and datastore.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync} from 'node:fs'
import {join,dirname} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=join(here,'../..')
const require=createRequire(import.meta.url)
const luau=require.resolve('luau-web',{paths:[here,join(root,'.local/qa')]})
const {LuauState}=await import(pathToFileURL(luau))
const vm=await LuauState.createAsync()
const read=f=>readFileSync(join(root,f),'utf8').replace(/\r\n/g,'\n')
const place=process.argv[2]||join(root,'Perigee-Frontier-Relay.rbxlx')
const station=execFileSync('python',['-B',join(here,'station.py'),place],{encoding:'utf8',windowsHide:true})
const shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station)
let mods='local os=table.clone(os)\nlocal clock=3600\nos.time=function() return clock end\n'
for(const n of ['Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','Combat','World']){
    const d=['Atlas','Chapter','DebrisField'].includes(n)?'Shared':'Server'
    mods+='modules.'+n+'=(function()\n'+read('src/'+d+'/'+n+'.lua')+'\nend)()\n'
}
const body=String.raw`
local Http={n=0}
function Http:GenerateGUID() self.n+=1 return tostring(self.n) end
local record,lost,blocked=nil,false,false
local db={}
function db:GetAsync() if blocked then return nil end return copy(record) end
function db:UpdateAsync(_,fn)
    local value=fn(copy(record))
    if not value then return nil end
    record=copy(value)
    if lost then return nil end
    return copy(record)
end
local services={HttpService=Http,RunService={IsStudio=function() return false end},
    DataStoreService={GetDataStore=function() return db end}}
game.GetService=function(_,k) return services[k] end
game.GameId=1
local task={wait=function() end}
local function warn() end
local Storage=(function()
`+read('src/Server/Storage.lua')+String.raw`
end)()
local A,Profile,World,Flight=modules.Atlas,modules.Profile,modules.World,modules.Flight
local V=Vector3.new
local id=200
local function newPilot(armored)
    id+=1
    clock=3600
    record,lost,blocked=nil,false,false
    local player={UserId=id}
    local p=Storage.load(player)
    if armored then p.level.hp=1 end
    local w=World.new(p.system)
    local s=w:add(id,"salvage-qa",p,"mock")
    s.port=function(cmd,arg) return Storage.port(player,p,cmd,arg,s.mode,s.pos) end
    w:command(s,"launch")
    s.pos,s.vel=A.byId.beltOuter.pos+V(0,0,126),Vector3.zero
    s.armor=armored and 2 or 0
    return w,s,p,player
end
local function completeScan(w,s,p,ambiguous)
    w:command(s,"use")
    assert(s.research==A.signals[2],"valid scan did not start")
    w.time+=A.duration(p,A.signals[2])+.01
    lost,blocked=ambiguous,ambiguous
    w:command(s,"use")
    lost,blocked=false,false
end
local function frame(w) w:step(1/30) end
do
    local w,s,p,player=newPilot(true)
    completeScan(w,s,p,false)
    assert(p.survey.found.beltOuter and p.credits==120 and s.armor==14,"ordinary salvage reward")
    s.armor=3
    frame(w) w:command(s,"use") frame(w)
    assert(s.armor==3 and p.credits==120,"ordinary repeated request recreated bonus")
end
do
    local w,s,p,player=newPilot(true)
    completeScan(w,s,p,true)
    assert(Storage.claimPending(player) and record.data.survey.found.beltOuter)
    assert(not p.survey.found.beltOuter and p.credits==100 and s.armor==2)
    frame(w)
    assert(s.armor==2,"unconfirmed frame granted armor")
    assert(Storage.resolveClaim(player,p),"exact receipt recovery")
    frame(w)
    assert(p.survey.found.beltOuter and p.credits==120 and s.armor==14,"deferred confirmed salvage reward missing")
    assert(p.wear["1"].armor==2)
    s.armor=1
    frame(w) w:command(s,"use") frame(w)
    assert(s.armor==1 and p.credits==120,"confirmed receipt repeated bonus")
end
do
    local w,s,p,player=newPilot(false)
    completeScan(w,s,p,true)
    assert(Storage.resolveClaim(player,p))
    frame(w)
    assert(p.survey.found.beltOuter and s.armor==0,"bare hull acquired armor")
end
for _,event in ipairs({"dock","ship","down","land","window","newPilot"}) do
    local w,s,p,player=newPilot(true)
    completeScan(w,s,p,true)
    assert(Storage.claimPending(player) and s.armor==2)
    if event=="dock" then
        w:dock(s) w:command(s,"launch")
    elseif event=="ship" then
        w:dock(s)
        assert(Storage.resolveClaim(player,p))
        p.owned["2"]=true
        w:command(s,"ship",2)
        assert(p.ship==2 and s.hull==2)
        w:command(s,"launch")
        s.armor=2
    elseif event=="down" then
        s.mode="down" s.hp=0 s.armor=0 s.recover=w.time+4
        frame(w)
        w:dock(s) w:command(s,"launch")
        s.armor=2
    elseif event=="land" then
        Flight.land(s) Flight.leave(s)
    elseif event=="window" then
        clock+=900
    elseif event=="newPilot" then
        -- Leave and load: persisted profile may contain completed receipt,
        -- but a new in-memory pilot cannot inherit the physical event.
        Profile.remember(s)
        assert(Storage.save(player,p,true))
        local newPlayer={UserId=player.UserId}
        local fresh=Storage.load(newPlayer)
        w=World.new(fresh.system)
        s=w:add(id,"rejoin",fresh,"mock")
        p=fresh
        w:command(s,"launch")
        assert(s.armor==2,"rejoin did not preserve original armor wear")
    end
    local armor=s.armor
    if event~="newPilot" and event~="ship" then assert(Storage.resolveClaim(player,p)) end
    frame(w)
    assert(p.survey.found.beltOuter and s.armor==armor,"expired physical salvage event granted after "..event)
end
do
    local w,s,p,player=newPilot(true)
    -- Forged internal remote or unfinished scan cannot establish a claim.
    w:command(s,"find",2) w:command(s,"use") frame(w)
    assert(not p.survey.found.beltOuter and s.armor==2 and not Storage.claimPending(player))
    s.pos+=V(0,0,400)
    frame(w)
    w:command(s,"use") frame(w)
    assert(not p.survey.found.beltOuter and s.armor==2)
end
print("PASS immediate/deferred exact salvage receipt, one-time capped armor, fresh hull, dock/ship/death/surface/window/rejoin invalidation and forged/unfinished scan rejection")
`
const source=shim.replace('--MODULES--',()=>mods+'do\n'+body+'\nend')
try {
    const result=await vm.loadstring(source,'SalvageConfirmation',true)()
    const out=result.join(' ')
    console.log(out)
    assert(out.includes('PASS')&&!out.includes('FAIL'))
} finally { vm.destroy() }
