import {createRequire} from "node:module"
import {readFileSync as read} from "node:fs"
import {join,resolve} from "node:path"
import {pathToFileURL} from "node:url"
import {execFileSync} from "node:child_process"
const root=resolve(process.argv[2]), draft=resolve(process.argv[3])
const req=createRequire(join(root,"qa/run.mjs"))
const {LuauState}=await import(pathToFileURL(req.resolve("luau-web")))
const station=execFileSync("python",["-B",join(root,"qa/fixtures/station.py"),join(root,"Perigee-Freight-Works.rbxlx")],{encoding:"utf8"})
const shim=read(join(root,"qa/fixtures/flight-shim.lua"),"utf8").replace("--STATION--",()=>station)
const shared=["SettlementRules","PilotRaidRules","RaidRepeatPolicy","StationPilotRules","PortHubGeometry","TycoonDeliveryRules","Atlas","Chapter","DebrisField"]
let mods='local os=table.clone(os);os.time=function()return 3600 end\n'
for(const n of [...shared,"Profile","Obstacles","Collisions","Flight","StationProduction","TycoonManual","Raid","Combat","World"]){
 const f=join(root,"src",shared.includes(n)?"Shared":"Server",n+".lua")
 mods+="modules."+n+"=(function()\n"+read(f,"utf8")+"\nend)()\n"
}
mods+="local OldFlight,OldWorld=modules.Flight,modules.World\n"
for(const n of ["Flight","World"])mods+="modules."+n+"=(function()\n"+read(join(draft,"src/Server",n+".lua"),"utf8")+"\nend)()\n"
const ids=JSON.parse(read(join(root,"assets/audio/ids.json"),"utf8"))
const config="local ids={"+Object.entries(ids).map(([k,v])=>k+'="'+v+'"').join(",")+"} -- CONFIG_IDS"
const source=read(join(draft,"src/Client/Fx.lua"),"utf8")
const audio=String.raw`
local t=0;local log,objects={},{}
local audio={};local debris={AddItem=function()end}
local oldGetService=game.GetService
game.GetService=function(self,k)
 if k=="SoundService" then return audio elseif k=="Debris" then return debris end
 return oldGetService(self,k)
end
game.Players={LocalPlayer={WaitForChild=function()return {}end}}
local Instance={}
function Instance.new(class)
 local o={ClassName=class,IsPlaying=false,IsLoaded=true}
 function o:Play()self.IsPlaying=true;table.insert(log,{name=self.Name,vol=self.Volume,pitch=self.PlaybackSpeed,t=t})end
 function o:Stop()self.IsPlaying=false end
 function o:Clone()local c=Instance.new(self.ClassName);for k,v in pairs(self)do if type(v)~="function" then c[k]=v end end;return c end
 table.insert(objects,o);return o
end
local function dummy(...)return {} end
local UDim2={fromScale=dummy,fromOffset=dummy}
local UDim={new=dummy};local Vector2={new=dummy};local Color3={fromRGB=dummy}
local NumberSequence={new=dummy};local NumberSequenceKeypoint={new=dummy}
local task={delay=function()end}
local os={clock=function()return t end}
local Fx=(function()
`
const fixture=String.raw`
end)()
local A,P,W,F=modules.Atlas,modules.Profile,modules.World,modules.Flight
local aNet,bNet=OldWorld.network(),W.network()
local wa,wb=aNet.nacre,bNet.nacre
local oa,ob=P.new(),P.new()
local a,b=wa:add(901,"pilot",oa,"session"),wb:add(901,"pilot",ob,"session")
local steps=0
local function eq(x,y,path,skip)
 if x==y then return end
 if type(x)=="table" and type(y)=="table" then
  for k,v in pairs(x)do if not (skip and skip[k]) then eq(v,y[k],path.."."..tostring(k))end end
  for k,v in pairs(y)do if not (skip and skip[k]) and x[k]==nil then error("extra "..path.."."..tostring(k))end end
 else assert(x==y,"physics mismatch "..path.." "..tostring(x).." vs "..tostring(y))end
end
local function check()
 eq(a,b,"actor",{world=true,boostActive=true})
 local old,new=a.world:snapshot(a),b.world:snapshot(b)
 eq(old,new,"snapshot",{boostActive=true,cooling=true})
 if old.cooling~=nil then assert(new.cooling==old.cooling) end
 if b.mode=="space" then assert(new.cooling==(b.cooling==true)) else assert(new.boostActive==false and new.cooling==nil) end
 steps+=1
 return new
end
local function advance(thrust,boost,n,brake)
 for _=1,n do
  local dt=1/30
  a.world.time+=dt;b.world.time+=dt
  local u={thrust,0,0,0,brake==true,boost,false}
  a.world:input(a,u);b.world:input(b,u)
  local ra=OldFlight.step(a,dt,a.world.time,a.world.enemies)
  local rb=F.step(b,dt,b.world.time,b.world.enemies)
  assert(ra==rb);check()
 end
 return b.world:snapshot(b)
end
local function count(name)local n=0;for _,p in ipairs(log)do if p.name=="Perigee_"..name then n+=1 end end;return n end
local function vol(name)local n=0;for _,o in ipairs(objects)do if o.ClassName=="Sound" and o.Name=="Perigee_"..name then n+=o.Volume or 0 end end;return n end
local function playing(name)for _,o in ipairs(objects)do if o.Name=="Perigee_"..name and o.IsPlaying then return true end end;return false end
local cam={ViewportSize={X=1920,Y=1080}}
local function frame(snap,now,thrust,shift)
 local dt=math.max(.0001,now-t);t=now;Fx.frame(cam,snap,dt,thrust or false,shift or false)
end
local function apply(snap,now,thrust,shift)Fx.state(snap,{},{});frame(snap,now,thrust,shift)end
local function interval(snap,to)
 while t+.05<to do frame(snap,t+.05,true,true)end
 if t<to then frame(snap,to,true,true)end
end
assert(check().boostActive==false)
OldFlight.launch(a);F.launch(b)
assert(check().boostActive==false)
while not b.cooling and b.world.time<10 do advance(1,true,1) end
assert(b.cooling and b.energy<=1 and b.boostActive==true)
advance(0,false,15)
local idle=check();assert(idle.energy>1 and idle.energy<30 and idle.cooling and not idle.boostActive and not idle.drive)
local before=b.energy
local denied=advance(1,true,3);assert(denied.energy>before and denied.cooling and not denied.boostActive)
apply(idle,1,false,false)
apply(denied,1.1,true,true)
assert(count("Boost")==0,"false manual boost cue while server denying")
interval(denied,3)
local nonBoostVolume=vol("Engine")
assert(nonBoostVolume>0,"normal engine floor lost")
-- Stale input (no new packet beyond timeout) cannot activate.
a.world.time+=.7;b.world.time+=.7
OldFlight.step(a,.03,a.world.time,a.world.enemies);F.step(b,.03,b.world.time,b.world.enemies)
assert(not check().boostActive)
while b.cooling and b.world.time<15 do advance(0,false,1) end
local recharge=b.energy
local accepted=advance(1,true,3);assert(accepted.energy<recharge and not accepted.cooling and accepted.boostActive and not accepted.drive)
-- Actual server accepted boost, despite no local held input.
apply(accepted,3.1,false,false);assert(count("Boost")==1)
interval(accepted,5)
local loaded=false
for _,o in ipairs(objects) do if o.Name=="Perigee_Engine" and o.SoundId:sub(1,13)=="rbxassetid://" then loaded=true end end
local expected=(.035+.15*math.min(1,accepted.speed/200)+.07)*(loaded and 1 or .38)
assert(count("Boost")==1 and math.abs(vol("Engine")-expected)<.01,"authoritative boost engine target missing")
local stopped=advance(0,false,1);assert(not stopped.boostActive)
apply(stopped,5.1,true,true);assert(count("Boost")==1 and playing("Boost"),"normal one-shot tail lost")
interval(stopped,7)
-- Actual nav boost, then nav arrival early-return (telemetry must clear).
local gate=wb.system.byId.gate
a.pos,b.pos=Vector3.new(0,2000,0),Vector3.new(0,2000,0)
a.vel,b.vel=Vector3.zero,Vector3.zero;a.energy,b.energy=100,100;a.cooling,b.cooling=false,false
a.nav,b.nav="gate","gate"
local nav=advance(0,true,1);assert(nav.nav=="gate" and nav.drive=="boost" and nav.boostActive==true)
apply(nav,7.1,false,true);assert(count("Boost")==2)
-- Very near nav destination: Flight.step returns before applying energy.
a.pos,b.pos=gate.pos,gate.pos;local at=advance(0,true,1)
assert(not at.boostActive and at.nav==nil)
-- Set actual applied boost at open position again, then actual gate jump.
a.nav,b.nav=nil,nil;a.energy,b.energy=100,100;a.cooling,b.cooling=false,false
local pre=advance(1,true,1);assert(pre.boostActive)
a.p.seen.lab,b.p.seen.lab=true,true;a.pos,b.pos=gate.pos,gate.pos;a.vel,b.vel=Vector3.zero,Vector3.zero
a.world:command(a,"use",0);b.world:command(b,"use",0)
local arrival=check();assert(a.world.system.id=="thalas" and b.world.system.id=="thalas" and not arrival.boostActive and b.boostActive==false)
-- Queue old boosted render state while warp active: do not replay stale boost.
Fx.jump();assert(not playing("Boost"));frame(pre,7.2,true,true);frame(pre,8.0,true,true);assert(count("Boost")==2)
apply(arrival,8.1,true,true);assert(count("Boost")==2)
-- Dock/down/surface and leave/reset: false telemetry, no new boost even if keys held.
OldFlight.land(a);F.land(b);local surface=check();assert(not surface.boostActive and not b.boostActive)
local surf=advance(1,true,2);assert(not surf.boostActive)
apply(surf,8.2,true,true);assert(count("Boost")==2)
OldFlight.leave(a);F.leave(b);assert(not check().boostActive)
a.mode,b.mode="down","down"
OldFlight.loss(a);F.loss(b);local dead=check();assert(not dead.boostActive and not b.boostActive)
apply(dead,8.3,true,true);assert(count("Boost")==2 and not playing("Boost"))
OldFlight.reset(a);F.reset(b);local dock=check();assert(not dock.boostActive and not b.boostActive)
apply(dock,8.4,true,true);assert(count("Boost")==2)
-- Missing telemetry (old packet) fails silent; no input prediction.
local missing=table.clone(accepted);missing.boostActive=nil
apply(missing,11,true,true);assert(count("Boost")==2)
print("PASS authoritative denied/accepted manual/nav/arrival/jump/surface/down/dock, stale packet/fallback, exact physics and all prior snapshot fields ("..steps.." checks), no false/duplicate cue, engine floor")
`
const vm=await LuauState.createAsync()
try{
 for(const variant of ["configured","fallback"]){
 const code=shim.replace("--MODULES--",()=>mods+audio+(variant==="configured"?source.replace("local ids={} -- CONFIG_IDS",config):source)+fixture)
 const result=await vm.loadstring(code,"BoostAuthority",true)()
 console.log(variant,result.join(" "))
 if(!result.join(" ").includes("PASS authoritative"))throw Error("missing proof")
 }
}finally{vm.destroy()}
