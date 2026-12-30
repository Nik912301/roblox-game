import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const src=p=>readFileSync(new URL('../../src/'+p+'.lua',import.meta.url),'utf8').replaceAll('\r','')
const slice=(file,a,b)=>{const s=src(file),i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<i)throw Error(a);return s.slice(i,j)}
const ids=JSON.parse(readFileSync(new URL('../../assets/audio/ids.json',import.meta.url),'utf8'))
const config='local ids={'+Object.entries(ids).map(([k,v])=>k+'="'+v+'"').join(',')+'}'
const fx=src('Client/Fx').replace('local ids={} -- CONFIG_IDS',config)
const vm=await LuauState.createAsync()
const code=`
local now,log,q=0,{},{}
local os={clock=function()return now end}
local function advance(t)
 now=t
 for _,f in ipairs(q)do f()end
 q={}
end
local task={delay=function(d,f)assert(d==.2) table.insert(q,f)end}
local game={GetService=function()return {}end}
local Instance={new=function()
 local o={IsLoaded=true}
 function o:Stop()end
 function o:Play() table.insert(log,{self.Name,self.PlaybackSpeed,self.Volume,self.SoundId}) end
 return o
end}
local function vec(x)
 return setmetatable({x=x},{__sub=function(a,b)return {Magnitude=math.abs(a.x-b.x)}end,__add=function(a,b)return a.x+b.x end})
end
local Combat,World,Scene={},{},{}
local cfg={enabled=true,arena={enabled=true}}
local A={raid=cfg,pvpSector=function()return cfg.arena end,loadout=function()return {}end}
local Raid={isWorld=function()return true end,canFight=function(_,p)return p.raidOptIn end,canJoin=function()return false end,canLeave=function()return false end,canContest=function(_,p)return p.raidOptIn end}
local Rules={containerCount=4,purse=600}
local Profile={raidCount=function()return 0 end}
local spec={name="convoy",raid=true,hull=5,hp=240}
local noop=function()return {}end
local ball,part,V,CFrame,M,TweenInfo,Tween,Debris=noop,noop,noop,{lookAt=noop},{glow=noop},{new=noop},{Create=function()return {Play=noop} end},{AddItem=noop}
local Fx=(function()
${fx}
end)()
${slice('Server/Combat','local function hurt(','\nend\n')}
end
${slice('Server/Combat','local raidAlert=','-- Explicitly selected')}
${slice('Server/World','function World:note','function World:dock')}
${slice('Server/World','function World:contacts','function World:snapshot')}
${slice('Server/Raid','function Raid.snapshot','return Raid')}
${slice('Client/Scene','function Scene.effects','return Scene')}
local e={id=1,hp=240,pos=vec(0),spec=spec}
local a={id=1,seq=0,pos=vec(800),hp=100,armor=25,shield=50,p={system="ash",ship=1,completed={}},mode="space",raidOptIn=true,safe=false}
local b=table.clone(a)
b.id=2 b.pos=vec(850)
local w=setmetatable({system={},players={a,b},enemies={e},haulers={},raid={id="test",npc=e,spawned=true,pending={}}},{__index=World})
local function frame(t)
 advance(t)
 w.time=t w.effects={}
 Combat.raidDefense(w)
 a.raid=Raid.snapshot(w,a)
 Fx.state(a,w:contacts(),w.effects)
 Scene.effects(w.effects,a.pos)
end
frame(0) advance(.21)
assert(#log==2 and log[1][2]==1.32 and log[2][2]==.88)
a.pos=vec(400)
frame(1)
assert(e.raidAlert.pilot==a and a.seq==1 and b.seq==0 and a.shield==50)
assert(#log==3 and log[3][1]=="Perigee_Bump" and log[3][4]=="rbxassetid://${ids.Bump}")
assert(math.abs(log[3][3]-.34*(1-400/900))<.00001)
frame(2)
assert(#log==3)
frame(3.21) advance(3.42)
assert(a.shield==26 and #log==6 and log[4][1]=="Perigee_ShieldHit")
assert(log[5][1]=="Perigee_Radio" and log[5][2]==1.48 and log[6][2]==1.12)
frame(3.5)
assert(#log==6)
frame(6.3)
assert(#log==7 and log[7][1]=="Perigee_Bump")
a.pos=vec(600)
frame(6.5) frame(8.6)
assert(not e.raidAlert and #log==7 and a.shield==26)
return "PASS advisory 1.32/.88; windup Bump only; discharge -24 shield + one radio 1.48/1.12; no retrigger; cancelled windup no attack"
`
try{console.log(...await vm.loadstring(code,'convoy-audio',true)())}finally{vm.destroy()}

