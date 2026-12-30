import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const require=createRequire(import.meta.url)
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')))
const read=p=>readFileSync(new URL('../../'+p,import.meta.url),'utf8').replaceAll('\r','')
const raid='src/', base='src/'
const ids=JSON.parse(read('assets/audio/ids.json'))
const config='local ids={'+Object.entries(ids).map(([k,v])=>k+'="'+v+'"').join(',')+'} -- CONFIG_IDS'
const scenario=String.raw`
local t,log,q=0,{},{}
local os={clock=function()return t end}
local game={GetService=function()return {} end}
local task={delay=function(d,fn)table.insert(q,{t+d,fn})end}
local Instance={new=function()
    local o={IsLoaded=true}
    function o:Stop() end
    function o:Destroy() end
    function o:Play()
        if self.Name=="Perigee_AshCue" then
            assert(self.Volume<=.135 and self.SoundId=="rbxasset://sounds/volume_slider.ogg")
            table.insert(log,self.PlaybackSpeed)
        end
    end
    return o
end}
local function vec(x) return setmetatable({x=x},{__sub=function(a,b)return {Magnitude=math.abs(a.x-b.x)}end})end
local cfg={arena={enabled=true},loot={markerNear=200}}
local spec={hp=240}
local Profile={raidCount=function(p)return p.completed["raid:evt:1"] and 1 or 0 end}
local Raid={isWorld=function(w)return w.active end,canJoin=function()return false end,canLeave=function()return false end}
-- RULES
-- CLIENT
local fx=client()
local r={id="evt",markers={},pending={},spawned=true,npc={id=8,pos=vec(1600),hp=240}}
local w={active=false,raid=r}
local done={}
local s={p={completed=done,system="town",ship=1,credits=9000},pos=vec(0),mode="dock",storage="cloud",id=2,raidHolder="2:1",raidOptIn=true,safe=false,seq=7,stationPending=false}
local function check(label,expected)
    s.raid=Raid.snapshot(w,s)
    s.station=Settlement.snapshot(s.p)
    local n=#log
    fx.state(s,{}, {})
    t+=5
    for _,v in ipairs(q)do if v[1]<=t then v[2]() end end
    q={}
    local got=table.concat(log,",",n+1)
    assert(got==(expected or ""),label.." got "..got)
end
check("baseline")
s.stationPending=true
check("pending only")
done["settlement:level:1"]=true
check("receipt still pending")
s.stationPending=false
check("L1","0.67,1")
check("repeat")
for i,project in ipairs({"survey","terminal"}) do
    done["settlement:project:"..project]=true
    check("project")
    done["settlement:level:"..(i+1)]=true
    check("level",i==1 and "0.67,0.84,1" or "0.67,1,1.34")
end
fx=client()
check("reconnect L3")
w.active=true s.p.system="ash" s.mode="space"
check("enter","0.65,0.97")
check("static")
r.npc.pos=vec(1270)
check("moving","0.81")
check("repeat contact")
r.npc.pos=vec(1500)
check("depart")
s.pos=vec(200)
check("player moved, npc stationary")
s.pos=vec(0)
check("same seq and same position")
r.npc.hp=0 r.state=Rules.spawn(r.id)
for i=1,4 do r.markers[i]=vec(10*i) end
check("spawn revision zero","0.72,0.57")
check("repeat drop")
r.state=Rules.claim(r.state,"evt:1","2:1")
check("pickup","0.91,1.21")
check("repeat pickup")
s.mode="dock"
r.pending[1]={account=2}
check("pending sale")
done["raid:evt:1"]=true
check("pending despite receipt")
r.pending[1]=nil r.state=Rules.sell(r.state,"evt:1","2:1")
check("confirmed sale","0.76,0.96,1.14")
check("repeat sale")
fx=client()
check("reconnect sale")
s.mode="space"
check("space")
r.state=Rules.claim(r.state,"evt:2","other")
r.state=Rules.claim(r.state,"evt:3","2:1")
check("missed revision")
w.active=false s.p.system="town"
check("exit","0.97,0.65")
s.storage="session" s.mode="dock" s.p.completed={} done=s.p.completed
fx=client()
check("new session")
done["settlement:level:1"]=true
check("volatile receipt")
return "PASS actual Raid.snapshot + Rules.spawn/claim/sell + Settlement.snapshot + patched Fx.state; constant message seq, pending/committed, L1-L3, reconnect, contact, drop, pickup, missed revision, session suppression"
`
const wrap=p=>'(function()\n'+read(p)+'\nend)()'
const server=read(raid+'Server/Raid.lua')
const world=read(raid+'Server/World.lua')
for(const token of ['snap.p=s.p','snap.raid=Raid.snapshot(self,s)','snap.station=Rules.snapshot(s.p)','snap.stationPending=pending==true']) if(!world.includes(token)) throw Error(token)
const code=scenario.replace('-- RULES',()=> 'local Rules='+wrap(raid+'Shared/PilotRaidRules.lua')+'\nlocal Settlement='+wrap(base+'Shared/SettlementRules.lua')+'\n'+server.slice(server.indexOf('function Raid.snapshot'),server.lastIndexOf('return Raid'))).replace('-- CLIENT',()=> 'local function client() return '+wrap('src/Client/Fx.lua').replace('local ids={} -- CONFIG_IDS',config)+' end')
const vm=await LuauState.createAsync()
try {console.log(...await vm.loadstring(code,'ash-transition',true)())}finally{vm.destroy()}
