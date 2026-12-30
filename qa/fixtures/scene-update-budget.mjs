// Offline source-level regression and operation counter (no Studio FPS claim).
import {createRequire} from 'node:module';
import {pathToFileURL,fileURLToPath} from 'node:url';
import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));
const base=process.argv[2];if(!base)throw Error('Supply previous release folder');
const current=fileURLToPath(new URL('../..',import.meta.url));
const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const old=read(base+'/src/Client/Scene.lua'),next=read(current+'/src/Client/Scene.lua');
function signals(s){let start=s.indexOf('local signalCount,signalWidth\n');if(start<0) start=s.indexOf('function Scene.signals(count,scan)');const end=s.indexOf('local function sector(sys)',start);if(start<0||end<0)throw Error('missing signal block');return s.slice(start,end)}
function effects(s){let start=s.indexOf('local function sound(obj,file,volume,speed)'),end=s.lastIndexOf('return Scene');if(start<0||end<0)throw Error('missing effects block');return s.slice(start,end)}
function outside(s){return s.replace(signals(s),'').replace(effects(s),'')}
if(outside(old)!==outside(next))throw Error('outside claimed blocks changed');
const common=String.raw`
local magnitudeReads,vectorSubtractions,propertyWrites=0,0,0
local mt={}
local function V(x,y,z)return setmetatable({X=x,Y=y,Z=z},mt)end
function mt.__index(a,k) if k=="Magnitude" then magnitudeReads+=1;return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z)end end
function mt.__sub(a,b)vectorSubtractions+=1;return V(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
function mt.__add(a,b)return V(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
function mt.__mul(a,b)return V(a.X*b,a.Y*b,a.Z*b)end
local function sig(x)
    if type(x)=="table" and x.X then return string.format("%.17g %.17g %.17g",x.X,x.Y,x.Z) end
    return tostring(x)
end
local cyan,gold,violet,red,neon="cyan","gold","violet","red","neon"
local Scene={}
local lamps={}
local data={}
local function proxy(o)
    return setmetatable({},{__index=o,__newindex=function(_,k,v)propertyWrites+=1;o[k]=v end})
end
local function createLamps()
    for i=1,3 do
        local row={gem={Color=gold},glow={ImageColor3=gold},beam={Color=gold,Size=V(2,155,2),Transparency=0}}
        data[i]=row
        lamps[i]={gem=proxy(row.gem),glow=proxy(row.glow),beam=proxy(row.beam)}
    end
end
local workspace={}
local log={}
local function emit(kind,...) local row={kind};for _,x in ipairs({...}) do table.insert(row,sig(x)) end;table.insert(log,table.concat(row,"|")) end
local objects=0
local function instance(kind) objects+=1;return {id=objects,kind=kind} end
local CFrame={lookAt=function(p,q) return sig(p).." face "..sig(q) end}
local TweenInfo={new=function(seconds)return seconds end}
local function part(parent,cf,size,color,material)
    assert(parent==workspace);local o=instance("part");emit("part",o.id,cf,size,color,material);return o
end
local function ball(parent,pos,d,col,mat)
    assert(parent==workspace);local o=instance("ball");emit("ball",o.id,pos,d,col,mat);return o
end
local M={glow=function(obj,size,color,opacity)emit("glow",obj.id,size,color,opacity)end}
local Tween={Create=function(_,obj,seconds,goal)
    emit("tween",obj.id,seconds,goal.Transparency,sig(goal.Size));return {Play=function()emit("playTween",obj.id)end}
end}
local Fx={hit=function(distance)emit("hit",distance)end}
local Instance={new=function(kind)
    local o=instance(kind);assert(kind=="Sound");o.Play=function(self)
        assert(self.Parent==workspace);emit("sound",self.id,self.SoundId,self.Volume,self.PlaybackSpeed,self.RollOffMinDistance,self.RollOffMaxDistance)
    end;return o
end}
local Debris={AddItem=function(_,obj,seconds)emit("debris",obj.id,obj.kind,seconds)end}
`;
const tail=String.raw`
local output={}
local metrics={}
local function beamSnapshot()
    local row={}
    for i=1,3 do
        local p=data[i]
        table.insert(row,table.concat({p.gem.Color,p.glow.ImageColor3,p.beam.Color,sig(p.beam.Transparency),sig(p.beam.Size)},":"))
    end
    return table.concat(row,";")
end
local function sample(count,scan)
    Scene.signals(count,scan)
    table.insert(output,beamSnapshot())
end
local function span(key,fn)
    local start=propertyWrites;fn();metrics[key]=propertyWrites-start
end
Scene.signals(0,nil) -- before lazy Caldera construction, must not cache stale state
createLamps()
span("initial",function()sample(0,nil)end)
span("idle",function()for i=1,600 do sample(0,nil)end end)
span("beginZero",function()sample(0,0)end)
span("scan",function()for i=1,30 do sample(0,i/30)end end)
span("same",function()sample(0,1);sample(0,1)end)
span("cancel",function()sample(0,nil)end)
span("stageChange",function()sample(1,nil)end)
span("nextScan",function()for i=1,30 do sample(1,i/30)end end)
span("advance",function()sample(2,.25);sample(2,.5);sample(3,nil)end)
span("complete",function()for i=1,600 do sample(3,nil)end;sample(3,.8);sample(3,nil)end)
span("reset",function()sample(0,nil)end)
span("return",function()sample(0,nil)end)
local sigScene=table.concat(output,"\n")
-- Accepted and rejected effects, exact threshold boundaries, zero rays,
-- camera motion, followed by a representative synthetic burst.
local a={
    {"impact",V(899,0,0),V(0,0,0)}, {"impact",V(900,0,0),V(0,0,0)},
    {"impact",V(1600,0,0),V(0,0,0)}, {"impact",V(1600.01,0,0),V(0,0,0)},
    {"boom",V(1600,0,0),V(0,0,0)}, {"boom",V(1601,0,0),V(0,0,0)},
    {"laser",V(79,0,0),V(90,1,1)}, {"laser",V(80,0,0),V(90,1,1)},
    {"laser",V(0,0,0),V(0,0,0)}, {"laser",V(0,0,0),V(.009,0,0)},
    {"laser",V(0,0,0),V(.01,0,0)}, {"rocket",V(180,8,7),V(202,9,2)},
    {"enemy",V(1500,0,0),V(1501,0,0)}, {"enemy",V(1601,0,0),V(1602,0,0)},
}
Scene.effects(a,V(0,0,0));Scene.effects(a,V(2,0,0));Scene.effects({},V(0,0,0))
local burst={}
for i=1,240 do
    local k=({"impact","laser","rocket","enemy","boom"})[i%5+1]
    local x=(i%3)*510;local z=i%7
    table.insert(burst,{k,V(x,z,0),V(x+42,z+2,1)})
end
Scene.effects(burst,V(7,3,2))
return {scene=sigScene,metrics=metrics,properties=propertyWrites,log=table.concat(log,"\n"),magnitudes=magnitudeReads,subtractions=vectorSubtractions,objects=objects}
`;
const vm=await LuauState.createAsync();
vm.loadstring(next,'Scene.lua',true);
const build=s=>common+signals(s)+effects(s)+tail;
const a=(await vm.loadstring(build(old),'before',true)())[0],b=(await vm.loadstring(build(next),'after',true)())[0];
for(const key of ['scene','log','objects'])if(a.get(key)!==b.get(key))throw Error('Visual/aural result changed: '+key);
const am=a.get('metrics'),bm=b.get('metrics');
const expected={initial:15,idle:0,beginZero:0,scan:30,same:0,cancel:1,stageChange:15,nextScan:30,advance:31,complete:0,reset:15,return:0};
for(const [key,value] of Object.entries(expected))if(bm.get(key)!==value)throw Error('new writes '+key+' '+bm.get(key)+' vs '+value);
if(am.get('idle')!==9000||am.get('complete')!==9030||am.get('scan')!==450)throw Error('baseline mismatch');
if(!(b.get('magnitudes')<a.get('magnitudes')&&b.get('subtractions')<a.get('subtractions')))throw Error('effect budget did not decrease');
const report=`PASS exact ${a.get('properties')/15} beacon snapshots, 3 beacons (idle writes ${am.get('idle')}/${bm.get('idle')}, 30 scan ticks ${am.get('scan')}/${bm.get('scan')}, total writes ${a.get('properties')}/${b.get('properties')}); exact effects/sound/tweens/debris (${a.get('objects')} created objects), ${a.get('magnitudes')}/${b.get('magnitudes')} magnitude reads and ${a.get('subtractions')}/${b.get('subtractions')} vector subtractions in threshold/burst scenarios. Scene compile PASS. Offline operation counts, NOT measured FPS.`;
console.log(report);vm.destroy();
