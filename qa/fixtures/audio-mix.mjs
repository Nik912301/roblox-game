import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(new URL(p,import.meta.url),'utf8').replace(/\r\n/g,'\n');const source=read('../../src/Client/Fx.lua');const ids=JSON.parse(read('../../assets/audio/ids.json'));const config='local ids={'+Object.entries(ids).map(([k,v])=>k+'="'+v+'"').join(',')+'} -- CONFIG_IDS';
const shim=String.raw`
local t=0;local log={};local queue={};local objects={};local audio={};local debris={AddItem=function()end};local game={GetService=function(_,k)return k=="SoundService" and audio or debris end}
local function vec(x,y,z)return setmetatable({x=x,y=y,z=z},{__sub=function(a,b)return vec(a.x-b.x,a.y-b.y,a.z-b.z)end,__index=function(a,k)if k=="Magnitude" then return math.sqrt(a.x*a.x+a.y*a.y+a.z*a.z)end end})end
local Instance={}
function Instance.new(class)
 local o={ClassName=class,IsPlaying=false,IsLoaded=true,Volume=0}
 function o:Play()self.IsPlaying=true;table.insert(log,{name=self.Name,volume=self.Volume,group=self.SoundGroup,id=self.SoundId,t=t})end
 function o:Stop()self.IsPlaying=false end
 function o:Clone()local c=Instance.new(self.ClassName);for k,v in pairs(self)do if type(v)~="function" then c[k]=v end end;return c end
 table.insert(objects,o);return o
end
local task={delay=function(d,fn)table.insert(queue,{time=t+d,fn=fn})end}
local os={clock=function()return t end}
local function advance(now)t=now;local i=1;while i<=#queue do if queue[i].time<=t then local v=table.remove(queue,i);v.fn() else i+=1 end end end
local Fx=(function()
`;
const common=String.raw`
end)()
local function snap(mode,shield,hp,system)return {mode=mode or "space",p={system=system or "nacre",ship=1},fit=0,hp=hp or 78,armor=0,shield=shield or 28,pos=vec(0,0,0),speed=120,energy=100,safe=false}end
local current=snap();local function frame(now,dt)advance(now);Fx.frame({},current,dt or .05,false,false)end
local function interval(to,step)step=step or .05;local start=t;while t+step<to-1e-8 do frame(t+step,step)end;if t<to then frame(to,to-t)end end
local function bus()local g=nil;for _,p in ipairs(objects)do if p.ClassName=="SoundGroup"then assert(not g);g=p end end;assert(g and g.Name=="PerigeeMusic");return g end
local function count(name)local n=0;for _,p in ipairs(log)do if p.name=="Perigee_"..name then n+=1 end end;return n end
local function voice(name,custom)for _,p in ipairs(objects)do if p.ClassName=="Sound" and p.Name=="Perigee_"..name and (not custom or string.find(p.SoundId,"rbxassetid://",1,true))then return p end end end
local g=bus()
`;
const tests=String.raw`
assert(g.Volume==1)
for _,n in ipairs({"Orbit","Pressure"})do assert(voice(n,true).SoundGroup==g)end
for _,n in ipairs({"Engine","Cabin","Bump","UI","Dock","Warp"})do assert(voice(n,true).SoundGroup==nil,n.." on music bus")end
for _,n in ipairs({"Radio","RadioTail"})do local v=voice(n,false);assert(v.SoundGroup==nil and v.SoundId=="rbxasset://sounds/volume_slider.ogg" and not voice(n,true))end
for _,n in ipairs({"ShieldHit","HullHit"})do local v=voice(n,false);assert(v.SoundGroup==nil and v.SoundId=="rbxasset://sounds/action_jump_land.mp3" and not voice(n,true))end
Fx.state(current,{});interval(2);assert(g.Volume==1 and voice("Orbit",true).Volume>.14)
Fx.click();Fx.hit(10);frame(2.05,.05);assert(g.Volume==1,"ordinary cue ducked")
-- A real shield loss triggers a smooth duck, not a simultaneous volume jump.
advance(3);current=snap("space",20);Fx.state(current,{});assert(g.Volume==1 and count("ShieldHit")==1)
frame(3.05,.05);local a=g.Volume;assert(a<1 and a>.67)
interval(3.25);assert(g.Volume<.69 and g.Volume>=.67)
-- Nearby hostile brings a stronger alert and overlaps the existing hold.
advance(3.27);local enemy={id=1,hull=2,hp=50,pos=vec(600,0,0),state="Погоня"};Fx.state(current,{enemy});assert(count("Radio")==1 and g.Volume>=.67)
interval(3.7);assert(count("RadioTail")==1 and g.Volume<.55 and g.Volume>=.52)
-- Repeated packets and a rate-limited loss must not produce another cue or
-- perpetually renew the hold. Music fader and engine volume remain independent.
for i=1,5 do advance(3.70+i*.04);Fx.state(current,{enemy})end
assert(count("Radio")==1 and count("ShieldHit")==1)
local engine=voice("Engine",true);local ev=engine.Volume;interval(4.05);assert(engine.SoundGroup==nil and math.abs(engine.Volume-ev)<.03)
interval(4.6);assert(g.Volume>.72 and g.Volume<1)
interval(8.7);assert(g.Volume>.999)
-- A mode change drops the old hold but releases smoothly; docking does not
-- keep radio duck active. Fresh down damage may still request its own hold.
advance(9);current=snap("space",20,65);Fx.state(current,{});assert(count("HullHit")==1);interval(9.2);local low=g.Volume;assert(low<.65)
advance(9.21);current=snap("dock",20,65);Fx.state(current,{});assert(g.Volume==low);frame(9.26,.05);assert(g.Volume>low and g.Volume<1)
interval(13.5);assert(g.Volume==1)
return "PASS music-only SoundGroup, baseline/crossfade unchanged, UI/Bump no duck, signal attack/release smooth, shield+radio overlap and tail hold, no repeated snapshot duck, mode transition cancels old hold, music returns exactly 1; engine/cabin/cues unaffected."
`;
const fallback=String.raw`
Fx.state(current,{});interval(.5)
local scoreNotes=0;for _,p in ipairs(objects)do if p.ClassName=="Sound" and p.Name=="Perigee_UI" and p.SoundGroup==g then scoreNotes+=1 end end;assert(scoreNotes>0,"fallback notes missing from bus")
advance(1);current=snap("space",10);Fx.state(current,{});assert(g.Volume==1 and count("ShieldHit")==1);interval(1.25);assert(g.Volume<.70 and g.Volume>=.67)
for _,p in ipairs(log)do if p.name=="Perigee_ShieldHit"then assert(p.group==nil and string.find(p.id,"rbxasset://sounds/",1,true))end end
interval(6);assert(g.Volume>.999)
return "PASS built-in fallback music notes route to same bus; fallback damage cue unaffected; smooth return."
`;
const vm=await LuauState.createAsync();vm.loadstring(source,'Fx.lua',true);const a=(await vm.loadstring(shim+source.replace('local ids={} -- CONFIG_IDS',config)+common+tests,'audio-mix-fixture',true)()).join('\n');console.log(a);const b=(await vm.loadstring(shim+source+common+fallback,'audio-mix-fallback',true)()).join('\n');console.log(b);vm.destroy();
