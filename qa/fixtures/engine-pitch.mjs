import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const candidate=resolve(process.argv[3]??base+'/src/Client/Fx.lua');const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const source=read(candidate);const ids=JSON.parse(read(base+'/assets/audio/ids.json'));const config='local ids={'+Object.entries(ids).map(([k,v])=>k+'="'+v+'"').join(',')+'} -- CONFIG_IDS';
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
local primary=voice("Engine",true);local fallback=voice("Engine",false);if primary==fallback then primary=nil end
-- Sound is already at idle pitch BEFORE first render or Play.
assert(fallback.PlaybackSpeed==.58);if primary then assert(primary.PlaybackSpeed==.85)end
current.speed=0;current.mode="space";Fx.state(current,{})
local function pitch(s,dt)
 current.speed=s;local start=t;interval(start+2,dt);return fallback.PlaybackSpeed,primary and primary.PlaybackSpeed
end
local results={};local prevF,prevP=.58,.85
for _,speed in ipairs({80,180,300,470,583,620,1130})do
 local f,p=pitch(speed,.04)
 assert(f>=prevF and f<=1.23+1e-8 and f>=.58 and (not p or p>=prevP and p<=1.25+1e-8 and p>=.85))
 if speed<=620 then assert(f>prevF and (not p or p>prevP))end
 if speed==470 then prevCruiseF=f;prevCruiseP=p elseif speed==583 then assert(f-prevCruiseF>.04 and (not p or p-prevCruiseP>.03))end
 prevF,prevP=f,p or prevP;table.insert(results,string.format("%d: %.3f%s",speed,f,p and string.format("/%.3f",p) or ""))
end
-- Time-constant consistency. Hold equal total time at low/high render cadence.
local function response(dt)
 pitch(0,.05);local f0=fallback.PlaybackSpeed;local p0=primary and primary.PlaybackSpeed
 current.speed=583;local start=t;interval(start+.6,dt)
 return fallback.PlaybackSpeed-f0,primary and primary.PlaybackSpeed-p0
end
local f1,p1=response(.01);local f2,p2=response(.1);assert(math.abs(f1-f2)<.0002 and (not p1 or math.abs(p1-p2)<.0002))
-- A one-frame acceleration cannot jump to the cap, and loading primary has
-- already followed the pitch envelope before volume crossfade.
pitch(0,.05);if primary then primary.IsLoaded=false end
current.speed=583;frame(t+.016,.016);assert(fallback.PlaybackSpeed>.58 and fallback.PlaybackSpeed<.70)
if primary then assert(primary.PlaybackSpeed>.85 and primary.PlaybackSpeed<.91)end
interval(t+2,.05);assert(fallback.IsPlaying)
if primary then
 local pre=primary.PlaybackSpeed;primary.IsLoaded=true;frame(t+.016,.016);assert(math.abs(primary.PlaybackSpeed-pre)<.002)
 interval(t+2,.05);assert(primary.IsPlaying and not fallback.IsPlaying)
end
-- Dock/down only decay the previous pitch and preserve the original loop
-- fade/stop. A stale nonzero speed in those modes cannot sustain engine audio.
for _,mode in ipairs({"dock","down"})do
 current.mode="space";current.speed=583;interval(t+2,.05)
 local old=primary and primary.PlaybackSpeed or fallback.PlaybackSpeed
 current.mode=mode;current.speed=583;Fx.state(current,{});frame(t+.016,.016)
 local a=primary and primary.PlaybackSpeed or fallback.PlaybackSpeed;assert(a<old and a>(primary and .85 or .58))
 interval(t+4,.05);assert(not fallback.IsPlaying and fallback.Volume<.001 and math.abs(fallback.PlaybackSpeed-.58)<.0001)
 if primary then assert(not primary.IsPlaying and primary.Volume<.001 and math.abs(primary.PlaybackSpeed-.85)<.0001) end
end
return "PASS engine pitch (fallback/custom) "..table.concat(results,", ").."; 10/100Hz same .6s envelope; load-crossfade pitch tracked; dock/down gradual reset and stopped loops; original pitch caps and ID."
`;
const vm=await LuauState.createAsync();vm.loadstring(source,'Fx compile',true);
for(const withIds of [true,false]){
 const s=withIds?source.replace('local ids={} -- CONFIG_IDS',config):source;
 console.log((await vm.loadstring(shim+s+common+tests,withIds?'engine-custom':'engine-fallback',true)()).join('\n'));
}
vm.destroy();
