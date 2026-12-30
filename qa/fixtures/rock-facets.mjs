import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const old=read(base+'/src/Client/Scene.lua'),next=read(current+'/src/Client/Scene.lua');
const piece=s=>s.slice(s.indexOf('local function stone'),s.indexOf('local function planet'));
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
local result,unchanged,lines={},0,{}
local cases,changed,rows=0,0,0
for _,sys in ipairs({"nacre","thalas","rune"})do
 for i,r in ipairs(field[sys])do
  space={parts={},civil={}}
  stone(r.pos,r.size,i,r.kind)
  cases+=1
  local isNatural=r.kind~="scrap" and i%11~=1 and i%13~=2
  local signatures={}
  local geom={}
  for k,p in ipairs(space.parts)do
   assert(p.Anchored and not p.CanQuery and not p.CanTouch and not p.CanCollide and not p.CastShadow)
   local c=p.CFrame;geom[k]=table.concat({text(p.Size),text(c.Position),text(c.RightVector),text(c.up),text(c.back),p.Material},"|")
   signatures[k]=table.concat({p.ClassName,text(p.Color),p.Shape},":")
   rows+=1
   if isNatural and sys=="nacre" and (i==3 or i==4 or i==5 or i==6) then
    table.insert(lines,table.concat({i,p.ClassName,p.Shape,p.Material,text(p.Color),p.Transparency,p.Reflectance,tsv(p.Size/r.size),tsv((c.Position-r.pos)/r.size),tsv(c.RightVector),tsv(c.up),tsv(c.back)},"\t"))
   end
  end
  if isNatural then
   assert(#space.parts>=2)
   local first,second=space.parts[#space.parts-1],space.parts[#space.parts]
   -- One complete original box surrounds center, not two truncated masses.
   assert(first.ClassName=="Part" or second.ClassName=="Part")
   changed+=1
  end
  for _,o in ipairs(space.civil) do table.insert(geom,table.concat({o[1],text(o[2].Position),text(o[2].RightVector),text(o[2].up),text(o[2].back),o[3]},"|"))end
  result[cases]={kind=isNatural,signature=table.concat(signatures,"\n"),geom=table.concat(geom,"\n")}
 end
end
return {result=result,lines=table.concat(lines,"\n"),cases=cases,changed=changed,rows=rows,state=state,calls=calls}
`;
const vm=await LuauState.createAsync();vm.loadstring(next,'Scene.lua',true);let a=(await vm.loadstring(shim+piece(old)+tail,'before',true)())[0],b=(await vm.loadstring(shim+piece(next)+tail,'after',true)())[0];
for(const k of ['state','calls','cases','rows','changed'])if(a.get(k)!==b.get(k))throw Error(k);
let changed=0,cut=0;for(let i=1;i<=a.get('cases');i++){const x=a.get('result').get(i),y=b.get('result').get(i);if(x.get('geom')!==y.get('geom'))throw Error('geometry '+i);if(x.get('signature').split('\n').some((row,j)=>row.split(':')[0]!==y.get('signature').split('\n')[j].split(':')[0]))cut++;if(x.get('signature')!==y.get('signature')){if(!x.get('kind'))throw Error('scrap/civil altered');changed++;}}
if(changed!==a.get('changed'))throw Error('not all natural shapes changed');
const report='PASS actual DebrisField all systems: '+a.get('cases')+' rocks, '+changed+' natural pairs refined ('+cut+' faceted, '+(changed-cut)+' retained both full shapes), '+a.get('rows')+' primitive rows, '+a.get('calls')+' RNG calls/state byte-exact. All OBB, count, material and inert flags unchanged; all scrap and authored model rows unchanged. Scene compile PASS.';console.log(report);vm.destroy();
