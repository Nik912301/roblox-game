import {createHash} from 'node:crypto';
import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const visual=resolve(process.argv[3]??base);const oldPath=process.argv[4]?resolve(process.argv[4]):null;const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
local oldidx=mt.__index
mt.__index=function(a,k) if k=="R"then return a.X elseif k=="G" then return a.Y elseif k=="B" then return a.Z end return oldidx(a,k)end
cf.__index=function(a,k)if k=="Rotation" then return frame(O,a.RightVector,a.up,a.back)end return cf[k]end
CFrame.identity=CFrame.new(0,0,0)
local function rgb(r,g,b)return v(r/255,g/255,b/255)end
local Color3={fromRGB=rgb}
local function args(...)return {...}end
local Vector2={new=args};local UDim2={fromOffset=args,fromScale=args};local UDim={new=args}
local ColorSequence={new=args};local NumberRange={new=args};local NumberSequence={new=args};local NumberSequenceKeypoint={new=args}
local Enum=setmetatable({},{__index=function(t,k)local x=setmetatable({},{__index=function(_,k)return k end});rawset(t,k,x);return x end})
local objects={}
local Instance={}
local writes,destroyed=0,0
function Instance.new(class)
 local data={ClassName=class,Name=class,Shape="Block",Transparency=0,Reflectance=0,children={}}
 local o
 local function isPart()return class=="Part" or class=="WedgePart" end
 local function find(k)for _,ch in ipairs(data.children)do if ch.Name==k then return ch end end end
 local function set(k,val)
  if k=="Parent" then
   if data.Parent==val then return end
   if data.Parent then local a=data.Parent:GetChildren();local i=table.find(a,o);if i then table.remove(a,i)end end
   if val then table.insert(val:GetChildren(),o)end
  end
  data[k]=val;writes+=1
 end
 local function get(k)
  if k=="GetChildren" then return function()return data.children end
  elseif k=="FindFirstChild" or k=="WaitForChild" then return function(_,n)return find(n)end
  elseif k=="IsA" then return function(_,n)return class==n or (n=="BasePart" and isPart())end
  elseif k=="Position" and data.CFrame then return data.CFrame.Position
  elseif k=="ClearAllChildren" then return function()while #data.children>0 do data.children[1].Parent=nil end end
  elseif k=="ScaleTo" then return function(_,scale)
   local pivot=data.WorldPivot
   for _,ch in ipairs(data.children)do if ch:IsA("BasePart") then local c=ch.CFrame;ch.CFrame=frame(pivot.Position+pivot:VectorToWorldSpace(pivot:PointToObjectSpace(c.Position)*scale),c.RightVector,c.up,c.back);ch.Size=ch.Size*scale end end
  end
  elseif k=="Destroy" then return function()if not data.destroyed then data.destroyed=true;destroyed+=1;set("Parent",nil)end end
  else if data[k]~=nil then return data[k] end;return find(k) end
 end
 o=setmetatable({},{__index=function(_,k)return get(k)end,__newindex=function(_,k,val)set(k,val)end})
 table.insert(objects,o)
 return o
end
local state=2707
local Random={new=function(seed)state=seed;return {NextNumber=function(_,a,b)state=state*16807%2147483647;return a+(b-a)*state/2147483647 end}end}
local workspace=Instance.new("Workspace");local Light=Instance.new("Lighting")
local Tween,Debris,Fx={},{},{}
`;



const source=read(visual+'/src/Client/Scene.lua'),old=oldPath?read(oldPath):null,models=read(base+'/src/Client/Models.lua');
const piece=(s,a,b)=>{const start=s.indexOf(a),end=s.indexOf(b,start);if(start<0||end<0)throw Error(a+' missing');return s.slice(start,end)};
const setup=String.raw`
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local neon=Enum.Material.Neon;local gold=rgb(255,169,72)
local mint=rgb(88,255,177);local violet=rgb(198,126,255)
local geometry={};local callCount=0
local function part(parent,cf,size,color,material,shape)
 local p=Instance.new("Part");p.CFrame=cf;p.Size=size;p.Color=color;p.Material=material;p.Parent=parent
 table.insert(geometry,p);return p
end
local M={}
function M.ball(parent,pos,d,col,mat)return part(parent,C(pos),V(d,d,d),col,mat,"ball")end
local ball=M.ball
local Civil={place=function(...)callCount+=1 end}
local space=Instance.new("Folder")
local sectors={nacre=space};local sceneId="nacre";local sceneSurface=false
local Scene={};local NebulaDetail={update=function()end};local NebulaField={enabled=false}
local function geometrySignature()
 local rows={}
 for _,p in ipairs(geometry)do
  local function v(a)return string.format("%.6f,%.6f,%.6f",a.X,a.Y,a.Z)end
  local c=p.CFrame;table.insert(rows,table.concat({v(c.Position),v(c.RightVector),v(c.up),v(c.back),v(p.Size),v(p.Color),p.Material,p.Transparency},"|"))
 end
 return table.concat(rows,"\n")
end
`;
const common=piece(models,'function M.glow(','-- Damage visuals are a caller-owned state')+'\nlocal ring=M.ring\n';
const beforeTest=String.raw`
local gate={pos=V(0,0,-4400),tag="gate"};gateway(gate);assert(callCount==1)
return geometrySignature(),#geometry,#objects
`;
const afterTest=String.raw`
local gate={pos=V(0,0,-4400),tag="gate"};gateway(gate);assert(callCount==1)
local row=assert(gateOptics[space][1]);assert(#gateOptics[space]==1)
assert(row.image.Image=="rbxasset://textures/ui/InGameMenu/BackgroundGlow.png" and row.image.ImageTransparency==1)
assert(row.image.Parent.Size[1]==128 and row.image.Parent.Size[2]==128)
local core=row.image.Parent.Parent;assert(core.Size.X==9 and core.Material==neon)
local count=#objects
local function tick(dist,mode,transition) Scene.nebula("nacre",mode or "space",gate.pos+V(0,0,dist),.033,transition) end
for _,dist in ipairs({0,17,60})do tick(dist);assert(row.image.ImageTransparency==1)end
tick(120);assert(math.abs(row.image.ImageTransparency-.6)<1e-8)
tick(180);assert(math.abs(row.image.ImageTransparency-.2)<1e-8);local w=writes;tick(200);assert(writes==w)
tick(17,"dock");assert(writes==w);tick(17,"space",true);assert(writes==w)
tick(17);assert(row.image.ImageTransparency==1)
local previous=1;for d=60,180 do tick(d);assert(row.image.ImageTransparency<=previous);previous=row.image.ImageTransparency end
assert(#objects==count)
return geometrySignature(),#geometry,#objects
`;
const vm=await LuauState.createAsync();vm.loadstring(source,'Scene compile',true);
const prefix=shim+setup+common;
const original=old?(await vm.loadstring(prefix+piece(old,'local function gateway(site)','local function tradeSector(sys)')+beforeTest,'gate optics before',true)()):null;
const changed=(await vm.loadstring(prefix+piece(source,'local gateOptics={}','local function tradeSector(sys)')+piece(source,'local function updateGateOptics','-- An own-station projection')+afterTest,'gate optics after',true)());
if(original&&(original[0]!==changed[0]||original[1]!==changed[1]||original[2]!==changed[2]))throw Error('geometry/count differs');
if(createHash('sha256').update(changed[0]).digest('hex')!=='e31d90586071c2b5df817734f4ae20a3737819ac0e2a47c9c4502d11b42d71ca'||changed[1]!==109||changed[2]!==114)throw Error('frozen gateway geometry/count differs');
console.log('PASS gate geometry/signals/count exact '+changed[1]+' parts / '+changed[2]+' mock objects; smooth native halo, camera 17–60m hidden, 120m .6 transparency, >=180m .2; zero stable writes/recreation, dock/warp no update');vm.destroy();
