import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const original=read(base+'/src/Client/Detail.lua');const candidate=read(current+'/src/Client/Detail.lua');const scene=read(current+'/src/Client/Scene.lua');const oldScene=read(base+'/src/Client/Scene.lua');if(scene.replace('Detail.pirateBase(space,C(zone.pos)*R(.18,.5,0),zone.name,zone.risk)','Detail.pirateBase(space,C(zone.pos)*R(.18,.5,0),zone.name)')!==oldScene)throw Error('Scene unrelated changes');
const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
CFrame.identity=CFrame.new(0,0,0)
local Enum=setmetatable({},{__index=function(t,k)local v=setmetatable({},{__index=function(_,x)return x end});rawset(t,k,v);return v end})
local function rgb(r,g,b)return tostring(r)..","..tostring(g)..","..tostring(b) end
local Color3={fromRGB=rgb};local UDim2={fromScale=function(a,b)return {a,b}end,fromOffset=function(a,b)return {a,b}end}
local Instance={new=function(class)
 local o={ClassName=class,Name=class,children={},Shape="Block",Transparency=0,Reflectance=0}
 return setmetatable(o,{__newindex=function(self,k,v)if k=="Parent" then if v then table.insert(v.children,self)end end;rawset(self,k,v)end})
end}
`;
const tail=String.raw`
local function vecsig(v)return string.format("%.8f,%.8f,%.8f",v.X,v.Y,v.Z)end
local function cfsig(c)return vecsig(c.Position)..":"..vecsig(c.RightVector)..":"..vecsig(c.up)..":"..vecsig(c.back)end
local function measure(model)
 local parts={};local sign
 for _,p in ipairs(model.children)do if p.ClassName=="Part" or p.ClassName=="WedgePart" then
  assert(p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery and not p.CastShadow)
  table.insert(parts,{name=p.Name,cf=cfsig(p.CFrame),size=vecsig(p.Size),shape=p.ClassName..":"..p.Shape,color=p.Color,material=p.Material,trans=p.Transparency})
  if p.Name=="FactionMark_ash" then assert(#p.children==1 and p.children[1].Name=="FactionInscription" and p.children[1].MaxDistance==900 and p.children[1].AlwaysOnTop==false);sign=p.children[1].children[1].Text end
 end end;return parts,sign
end
local names={"Тайная гавань","Форт Пепла","Тайник стаи","Логово мародёров"};local risks={3,4,3,4};local total=0
for i,name in ipairs(names)do
 local risk=risks[i];local cf=CFrame.new(100*i,10*i,-900*i)*CFrame.Angles(.18,.5,0);local a=Old.pirateBase(Instance.new("Folder"),cf,name);local b=New.pirateBase(Instance.new("Folder"),cf,name,risk)
 assert(a.Name==b.Name and cfsig(a.WorldPivot)==cfsig(b.WorldPivot));local old,os=measure(a);local new,ns=measure(b);assert(#old==25 and #new==25 and os==ns)
 local shapes,sizes=0,0
 for j,x in ipairs(old)do local y=new[j];assert(x.name==y.name and x.cf==y.cf,"mount/name changed")
  if x.shape~=y.shape then shapes+=1 end
  if x.size~=y.size then sizes+=1;assert(risk==4 and x.size=="5.00000000,23.00000000,5.00000000" and y.size=="12.00000000,23.00000000,9.00000000")end
  if j>=23 then assert(x.size==y.size and x.shape==y.shape and x.color==y.color and x.material==y.material and x.trans==y.trans,"faction sign changed") end
 end
 assert(shapes==(risk==3 and 5 or 4) and sizes==(risk==4 and 2 or 0));total+=#new
end
return "PASS 4 existing named outposts, "..total.." inert parts (25 each), exact centres/orientations/names/WorldPivot and faction signs; P3 5 faceted parts; P4 4 faceted braces + 2 thick mast housings; Scene forwards existing risk only."
`;
const vm=await LuauState.createAsync();vm.loadstring(candidate,'Detail.lua',true);vm.loadstring(scene,'Scene.lua',true);const report=(await vm.loadstring(shim+'\nlocal Old=(function()\n'+original+'\nend)()\nlocal New=(function()\n'+candidate+'\nend)()\n'+tail,'pirate-base-fixture',true)()).join('\n');console.log(report);vm.destroy();
