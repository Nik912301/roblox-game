import {createRequire} from "node:module"
import {readFileSync as read} from "node:fs"
import {join,resolve} from "node:path"
import {pathToFileURL} from "node:url"
const root=resolve(process.argv[2]), file=resolve(process.argv[3])
const req=createRequire(join(root,"qa/run.mjs"))
const {LuauState}=await import(pathToFileURL(req.resolve("luau-web")))
const ids=JSON.parse(read(join(root,"assets/audio/ids.json"),"utf8"))
const source=read(file,"utf8")
const cfg="local ids={"+Object.entries(ids).map(([k,v])=>k+'="'+v+'"').join(",")+"} -- CONFIG_IDS"
const shim=String.raw`
local t=0;local log,queue,objects={},{},{}
local audio={};local debris={AddItem=function()end}
local game={GetService=function(_,k)return k=="SoundService" and audio or debris end,Players={LocalPlayer={WaitForChild=function()return {}end}}}
local function vec(x,y,z)return setmetatable({x=x,y=y,z=z},{__sub=function(a,b)return vec(a.x-b.x,a.y-b.y,a.z-b.z)end,__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.x*a.x+a.y*a.y+a.z*a.z)end end})end
local Instance={}
function Instance.new(class)
 local o={ClassName=class,IsPlaying=false,IsLoaded=true}
 function o:Play() self.IsPlaying=true;table.insert(log,{name=self.Name,id=self.SoundId,vol=self.Volume,pitch=self.PlaybackSpeed,t=t}) end
 function o:Stop() self.IsPlaying=false end
 function o:Clone()local c=Instance.new(self.ClassName);for k,v in pairs(self)do if type(v)~="function" then c[k]=v end end;return c end
 table.insert(objects,o);return o
end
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
const fixture=String.raw`
end)()
local s={p={system="nacre",ship=1},mode="space",fit=0,pos=vec(0,0,0),hp=78,armor=0,shield=28,safe=true,speed=200,energy=100}
local cam={ViewportSize={X=1920,Y=1080}}
local function frame(now,thrust,shift)
 local dt=math.max(.0001,now-t);advance(now);Fx.frame(cam,s,dt,thrust or false,shift or false)
end
local function interval(to)
 while t+.05<to do frame(t+.05) end;if t<to then frame(to)end
end
local function state(mode)
 s.mode=mode;if mode~="space" then s.drive=nil;s.boostActive=false end;Fx.state(s,{},{})
end
local function voices(name)
 local found={}
 for _,o in ipairs(objects) do if o.Name=="Perigee_"..name and o.ClassName=="Sound" then table.insert(found,o) end end
 return found
end
local function playing(name)
 for _,o in ipairs(voices(name)) do if o.IsPlaying then return true end end;return false
end
local function count(name)
 local n=0;for _,p in ipairs(log)do if p.name=="Perigee_"..name then n+=1 end end;return n
end
local function vol(name)
 local n=0;for _,o in ipairs(voices(name)) do n+=o.Volume or 0 end;return n
end
-- Stable cockpit loop then boost activation.
state("space");interval(2);assert(playing("Cabin"))
s.boostActive=true;frame(2.02,true,true);assert(count("Boost")==1 and playing("Boost"))
-- Ordinary release is allowed to ring out; only actual mode/warp stops it.
s.boostActive=false;frame(2.1,false,false);assert(playing("Boost") and count("Boost")==1)
local cabin=vol("Cabin")
state("down")
assert(not playing("Boost"),"REGRESSION: old boost one-shot continues on true down transition")
frame(2.13);assert(vol("Cabin")>0 and vol("Cabin")<cabin,"Cabin should fade not cut on down")
interval(5.5);assert(not playing("Cabin") and not playing("Engine"),"REGRESSION: down keeps cabin loop")
-- Normal dock ambience restored, no boost on dock.
state("dock");interval(6.5);assert(playing("Cabin") and vol("Cabin")>cabin and count("Boost")==1)
state("space");s.boostActive=true;frame(6.6,true,true);assert(count("Boost")==2)
frame(6.7,true,true);assert(count("Boost")==2)
state("dock");assert(not playing("Boost"))
-- Surface transition also cancels old one-shot and no new surface boost.
interval(9);state("space");s.boostActive=true;frame(9.1,true,true);assert(count("Boost")==3 and playing("Boost"))
state("surface");assert(not playing("Boost"))
frame(9.15,true,true);assert(count("Boost")==3 and playing("Cabin"))
-- Warp queues the old snapshot; even old drive=boost must not restart it.
interval(11.5);state("space");s.drive="boost";s.boostActive=true;frame(11.6)
assert(count("Boost")==4 and playing("Boost"))
advance(11.65);Fx.jump();assert(not playing("Boost"),"REGRESSION: old boost still playing during actual warp")
frame(11.7);frame(12.1);assert(count("Boost")==4)
-- Test queued stale drive beyond cooldown; no duplicate if frame/cut delayed.
frame(13.6);assert(count("Boost")==4)
s.p.system="thalas";s.drive=nil;s.boostActive=false;state("space")
frame(13.7);assert(count("Boost")==4)
s.drive="boost";s.boostActive=true;frame(13.8);assert(count("Boost")==5 and playing("Boost"))
frame(13.9);assert(count("Boost")==5)
return "PASS true down/dock/surface/warp cancel Boost, ordinary tail preserved, down Cabin smooth stop, new authoritative scene one boost"
`
const vm=await LuauState.createAsync()
try {
 for(const variant of ["configured","fallback"]){
  const result=await vm.loadstring(shim+(variant==="configured"?source.replace("local ids={} -- CONFIG_IDS",cfg):source)+fixture,"NonMusicLifecycle",true)()
  console.log(variant,(result).join(" "))
  if(!result.join(" ").includes("PASS"))throw Error("missing PASS")
 }
}finally{vm.destroy()}
