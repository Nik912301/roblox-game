import {createRequire} from "node:module"
import {readFileSync as read} from "node:fs"
import {dirname,join,resolve} from "node:path"
import {fileURLToPath,pathToFileURL} from "node:url"
const root=resolve(process.argv[2]||"perigee-freight-works-cloud-20261231")
const require=createRequire(join(root,"qa/run.mjs"))
const {LuauState}=await import(pathToFileURL(require.resolve("luau-web")))
const file=process.env.PATCH_ROOT?join(process.env.PATCH_ROOT,"src/Client/Fx.lua"):join(root,"src/Client/Fx.lua")
const ids=JSON.parse(read(join(root,"assets/audio/ids.json"),"utf8"))
const source=read(file,"utf8").replace("local ids={} -- CONFIG_IDS","local ids={"+Object.entries(ids).map(([k,v])=>k+'="'+v+'"').join(",")+"} -- CONFIG_IDS")
const shim=String.raw`
local t=0;local log,queue,objects={},{},{}
local audio={};local debris={AddItem=function()end}
local game={GetService=function(_,k)return k=="SoundService" and audio or debris end,Players={LocalPlayer={WaitForChild=function()return {}end}}}
local function vec(x,y,z)return setmetatable({x=x,y=y,z=z},{__sub=function(a,b)return vec(a.x-b.x,a.y-b.y,a.z-b.z)end,__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.x*a.x+a.y*a.y+a.z*a.z)end end})end
local Instance={new=function(class)
 local o={ClassName=class,IsPlaying=false,IsLoaded=true}
 function o:Play() self.IsPlaying=true;table.insert(log,{name=self.Name,id=self.SoundId,vol=self.Volume,pitch=self.PlaybackSpeed,t=t}) end
 function o:Stop() self.IsPlaying=false end
 table.insert(objects,o);return o
end}
local function dummy(...)return {} end
local UDim2={fromScale=dummy,fromOffset=dummy}
local UDim={new=dummy};local Vector2={new=dummy};local Color3={fromRGB=dummy}
local NumberSequence={new=dummy};local NumberSequenceKeypoint={new=dummy}
local task={delay=function(d,fn)table.insert(queue,{time=t+d,fn=fn})end}
local os={clock=function()return t end}
local function advance(now)
 t=now;local i=1
 while i<=#queue do if queue[i].time<=t then local v=table.remove(queue,i);v.fn()else i+=1 end end
end
local Fx=(function()
`
const setup=String.raw`
end)()
local s={p={system="nacre",ship=1},mode="space",fit=0,pos=vec(0,0,0),hp=78,armor=0,shield=28,safe=false}
local e={id=1,hull=2,hp=50,pos=vec(1000,0,0),state="Погоня"}
local function step(now,contacts)
 advance(now);Fx.state(s,contacts or {},{})
end
local function count(name)
 local n=0;for _,p in ipairs(log)do if p.name=="Perigee_"..name then n+=1 end end;return n
end
`
const cases={
 proximity:String.raw`
step(0,{e});advance(.21);assert(count("Radio")==1 and count("RadioTail")==1)
step(3.1,{}) -- rearm after confirmed clear for three seconds
step(3.2,{e});assert(count("Radio")==1,"must honor cooldown")
step(4.9,{e});assert(count("Radio")==1)
step(5.1,{e});assert(count("Radio")==2,"REGRESSION: cooldown swallowed new persistent threat advisory")
advance(5.31);assert(count("RadioTail")==2)
for i=1,20 do step(5.4+i*.1,{e})end
assert(count("Radio")==2,"continuous contact must not retrigger")
-- A brief region crossing during cooldown does not play an obsolete advisory later.
step(9.6,{});step(9.7,{e});step(9.8,{})
step(10.3,{});assert(count("Radio")==2)
-- A safe lane cancels any suppressed advisory. No playback while protected.
s.safe=true;step(10.4,{e});step(11,{e});assert(count("Radio")==2)
s.safe=false;step(11.1,{e});assert(count("Radio")==3,"new unsafe encounter after safe lane may warn")
return "PASS persistent new proximity warning deferred until cooldown, no replay after exit"
`,
 jump:String.raw`
step(0,{e});assert(count("Radio")==1)
advance(.1);Fx.jump() -- actual Pilot queues new-system snapshot for .85s here
advance(.21);assert(count("RadioTail")==0,"REGRESSION: stale radio tail played during jump")
for _,o in ipairs(objects)do if o.Name=="Perigee_Radio" then assert(not o.IsPlaying)end end
assert(count("Warp")==1)
s.p.system="thalas";s.safe=true;step(.96,{})
assert(count("Radio")==1 and count("RadioTail")==0)
-- An already-playing tail is also stopped on a later jump.
s.safe=false;step(6.1,{e});advance(6.31);assert(count("RadioTail")==1)
advance(6.32);Fx.jump()
for _,o in ipairs(objects)do if o.Name=="Perigee_RadioTail" then assert(not o.IsPlaying)end end
assert(count("Warp")==2)
return "PASS jump starts immediate warning cancellation before queued snapshot"
`}
const name=process.argv[3]||"proximity"
if(!cases[name])throw Error("unknown case")
const vm=await LuauState.createAsync()
try {
const result=await vm.loadstring(shim+source+setup+cases[name],"CombatAudioEdge",true)()
console.log(result.join(" "))
if(!result.join(" ").includes("PASS"))throw Error("missing PASS")
} finally {vm.destroy()}
