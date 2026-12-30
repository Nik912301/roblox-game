import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const prev=read(base+'/src/Client/Fx.lua'),source=read(current+'/src/Client/Fx.lua');const ids=JSON.parse(read(base+'/assets/audio/ids.json'));const config='local ids={'+Object.entries(ids).map(([k,v])=>k+'="'+v+'"').join(',')+'} -- CONFIG_IDS';
const shim=String.raw`
local t=0;local log={};local queue={};local objects={};local audio={};local debris={AddItem=function()end};local game={GetService=function(_,k)return k=="SoundService" and audio or debris end}
local playerGui={}
game.Players={LocalPlayer={WaitForChild=function()return playerGui end}}
local function value(...)return {...}end
local Color3={fromRGB=value};local Vector2={new=value};local UDim2={fromScale=value,fromOffset=value};local UDim={new=value}
local NumberSequence={new=value};local NumberSequenceKeypoint={new=value}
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

const tail=String.raw`
end)()
local snap={mode="space",p={system="nacre",ship=1},fit=0,hp=78,armor=0,shield=28,pos=vec(0,0,0),speed=120,energy=100,safe=false}
local cam={ViewportSize={X=1920,Y=1080}}
local function fmt(n)return string.format("%.9f",n)end
local function seq(v)if type(v)=="table" then local s={}for i,n in ipairs(v)do table.insert(s,seq(n))end;return table.concat(s,",") elseif type(v)=="number" then return fmt(v)else return tostring(v)end end
local function guiCount()
 local n=0
 for _,o in ipairs(objects)do if ({ScreenGui=true,Frame=true,UIGradient=true,UICorner=true,UIStroke=true})[o.ClassName] then n+=1 end end
 return n
end
Fx.jump()
local g,wash
for _,o in ipairs(objects)do if o.Name=="PerigeeSlip" then g=o end;if o.ClassName=="Frame" and o.AnchorPoint==nil then wash=o end end
assert(g and wash and guiCount()==80)
local max=0;local values,powers,other,logs={},{},{},{}
local old=0;local step=1/240;local maxStep=0
for i=0,720 do
 advance(i*step)
 if t>=.85 then snap.p.system="thalas" end
 local p=Fx.frame(cam,snap,step,false,false)
 local opacity=1-wash.BackgroundTransparency
 if t<=2.6 then max=math.max(max,opacity);maxStep=math.max(maxStep,math.abs(opacity-old));old=opacity end
 if t>2.6 then assert(g.Enabled==false)end
 table.insert(powers,fmt(p))
 table.insert(values,opacity)
 if i%60==0 or i==203 or i==204 or i==205 then
 local sig={}
 for _,o in ipairs(objects)do
  if o~=wash then
    table.insert(sig,table.concat({o.ClassName,o.Name or "",seq(o.BackgroundColor3),seq(o.BackgroundTransparency),seq(o.Position),seq(o.Size),seq(o.Transparency),seq(o.Volume),seq(o.PlaybackSpeed),seq(o.Enabled),seq(o.TimePosition),seq(o.IsPlaying),seq(o.SoundId)},":"))
  end
 end
 table.insert(other,table.concat(sig,";"))
 end
end
assert(guiCount()==80)
advance(5);Fx.jump();assert(guiCount()==80);Fx.frame(cam,snap,step,false,false);assert(g.Enabled and wash.BackgroundTransparency==1)
advance(5.85);Fx.frame(cam,snap,step,false,false);assert(math.abs((1-wash.BackgroundTransparency)-max)<.0001)
advance(8);Fx.frame(cam,snap,step,false,false);assert(not g.Enabled and guiCount()==80)
for _,row in ipairs(log)do table.insert(logs,table.concat({row.name,row.id,fmt(row.volume),fmt(row.t)},"|"))end
return {values=values,powers=table.concat(powers,"\n"),other=table.concat(other,"\n"),log=table.concat(logs,"\n"),max=max,maxStep=maxStep,color=seq(wash.BackgroundColor3)}
`;
const vm=await LuauState.createAsync();vm.loadstring(source,'Fx.lua',true);
const fixture=s=>shim+s.replace('local ids={} -- CONFIG_IDS',config)+tail;
const a=(await vm.loadstring(fixture(prev),'before',true)())[0],b=(await vm.loadstring(fixture(source),'after',true)())[0];
for(const k of ['powers','other','log'])if(a.get(k)!==b.get(k))throw Error(k+' changed');
if(!(Math.abs(a.get('max')-.18)<1e-5&&Math.abs(b.get('max')-.52)<1e-5&&b.get('maxStep')<.017))throw Error('opacity bound '+b.get('maxStep'));
const vals=b.get('values');let over=0,half=0,peak=0;for(let i=1;i<=625;i++){if(vals.get(i)>.25)over++;if(vals.get(i)>.4)half++;if(vals.get(i)>vals.get(peak||1))peak=i;}
if(Math.abs(vals.get(205)-vals.get(204))>.001||Math.abs(vals.get(206)-vals.get(205))>.001)throw Error('cut not smooth');
let increasing=true;for(let i=2;i<=625;i++){if(i<=205&&vals.get(i)<vals.get(i-1)-1e-8||i>206&&vals.get(i)>vals.get(i-1)+1e-8)increasing=false}if(!increasing)throw Error('flicker');
const report='PASS actual Fx.jump/frame twice, 240Hz sampled: 80 GUI objects reused, all other properties on 16 checkpoints/FX power/audio log exact, peak '+b.get('max').toFixed(4)+', max per-240Hz step '+b.get('maxStep').toFixed(4)+', >25% opacity '+(over/240).toFixed(3)+'s / >40% '+(half/240).toFixed(3)+'s, monotonic rise/fall, continuous at .85s cut, no blackout, old/new wash colors '+a.get('color')+' -> '+b.get('color')+'. Compile PASS.';
console.log(report);vm.destroy();
