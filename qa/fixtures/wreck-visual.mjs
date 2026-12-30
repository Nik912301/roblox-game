import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const old=read(base+'/src/Client/Scene.lua'),next=read(current+'/src/Client/Scene.lua');
const piece=s=>s.slice(s.indexOf('    for i=-2,2 do\n        local cf=wreck'),s.indexOf('\nend\n\nlocal function surface()'));
const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local rgb=v
local Color3={fromRGB=rgb}
local neon="Neon";local cyan,red,gold=rgb(82,230,255),rgb(255,60,78),rgb(255,169,72)
local steel,dark=rgb(102,127,162),rgb(33,43,66)
local Enum={Material=setmetatable({},{__index=function(_,k)return k end}),PartType={Cylinder="Cylinder",Ball="Ball"}}
local Instance={new=function(class)
 local o={ClassName=class,Name=class,Shape="Block",Transparency=0,Reflectance=0}
 return setmetatable(o,{__newindex=function(self,k,v)if k=="Parent" and v then table.insert(v.parts,self)end;rawset(self,k,v)end})
end}
local Detail=(function()
`+read(base+'/src/Client/Detail.lua')+String.raw`
end)()
local M=(function()
`+read(base+'/src/Client/Models.lua').replace(/^local Detail=require[^\n]+\n/,'')+String.raw`
end)()
local part=M.part
local A=(function()
`+read(base+'/src/Shared/Atlas.lua')+String.raw`
end)()
local field=(function()
`+read(base+'/src/Shared/DebrisField.lua').replace(/^local A=require[^\n]+\n/m,'')+String.raw`
end)()
local Civil={place=function(name,space,cf,r) table.insert(space.civil,{name,cf,r})end}
local state,calls=2707,0
local function rand(a,b)state=state*16807%2147483647;calls+=1;return a+(b-a)*state/2147483647 end
local space
`;

const tail=String.raw`
 local function text(c)return string.format("%.8f,%.8f,%.8f",c.X,c.Y,c.Z)end
 local function tsv(c)return table.concat({c.X,c.Y,c.Z},"\t")end
 local full={};local lines={}
 local cases,changed=0,0
 for _,seed in ipairs({2707,971,12801})do
  state=seed
  space={parts={},civil={}}
  local origin=A.byId.wreck.pos
  local wreck=C(origin)*R(.34,1.8,.72)
  Detail.discovery(space,"wreck",wreck)
`;
const tail2=String.raw`
  local geometry,sigs={},{}
  local neonCount,signal,frames=0,0,0
  for k,p in ipairs(space.parts)do
   assert(p.Anchored and not p.CanQuery and not p.CanTouch and not p.CanCollide and not p.CastShadow)
   local c=p.CFrame;geometry[k]=table.concat({p.ClassName,text(p.Size),text(c.Position),text(c.RightVector),text(c.up),text(c.back),p.Shape,p.Transparency,p.Reflectance},"|")
   sigs[k]=table.concat({p.Material,text(p.Color)},"|")
   if p.Material==neon then neonCount+=1 end
   if p.Size.X==18 and p.Size.Y==2 and p.Size.Z==1 and p.Material==neon then signal+=1 end
   if p.Size.X==42 and p.Size.Y==30 and p.Size.Z==2 then frames+=1 end
   if seed==2707 then
    table.insert(lines,table.concat({0,p.ClassName,p.Shape,p.Material,text(p.Color),p.Transparency,p.Reflectance,tsv(p.Size),tsv(c.Position-origin),tsv(c.RightVector),tsv(c.up),tsv(c.back)},"\t"))
   end
  end
  assert(#space.parts==41 and frames==5 and signal==1)
  cases+=1
  full[cases]={geometry=table.concat(geometry,"\n"),sigs=table.concat(sigs,"\n"),neonCount=neonCount,state=state}
 end
 return {full=full,lines=table.concat(lines,"\n"),cases=cases,calls=calls,stop=A.byId.wreck.stop}
`;
const vm=await LuauState.createAsync();vm.loadstring(next,'Scene.lua',true);let a=(await vm.loadstring(shim+tail+piece(old)+tail2,'before',true)())[0],b=(await vm.loadstring(shim+tail+piece(next)+tail2,'after',true)())[0];
for(const k of ['calls','cases','stop'])if(a.get(k)!==b.get(k))throw Error(k);
for(let i=1;i<=a.get('cases');i++){const x=a.get('full').get(i),y=b.get('full').get(i);for(const k of ['geometry','state'])if(x.get(k)!==y.get(k))throw Error(k);if(x.get('neonCount')!==6||y.get('neonCount')!==1)throw Error('emissions');let count=0;const aa=x.get('sigs').split('\n'),bb=y.get('sigs').split('\n');for(let j=0;j<aa.length;j++)if(aa[j]!==bb[j]){if(j<26||(j-26)%3!==1)throw Error('unexpected row '+j);count++;}if(count!==5)throw Error('changed '+count);}
const report='PASS 3 deterministic initial seeds, 41 parts each, '+a.get('calls')+' RNG calls/state exact. Five frames only material/color change, 6 -> 1 emissive parts; surviving 18x2x1 amber marker intact, all geometric flags/AABBs unchanged, stop='+a.get('stop')+'m unchanged, Scene compile PASS.';console.log(report);vm.destroy();
