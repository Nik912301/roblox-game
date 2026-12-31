import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync,writeFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const visual=resolve(process.argv[3]??base);const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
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


const detail=read(visual+'/src/Client/Detail.lua'),geo=read(visual+'/src/Shared/PortHubGeometry.lua'),scene=read(visual+'/src/Client/Scene.lua');
const comp=async()=>{const vm=await LuauState.createAsync();
try{vm.loadstring(scene,'Scene',true);vm.loadstring(detail,'Detail',true);
const code=shim+'\nlocal G=(function()\n'+geo+'\nend)()\nlocal D=(function()\n'+detail+'\nend)()\n'+String.raw`
local m=D.portHub(workspace,"outlands",G.outlands)
local exported={};assert(#m:GetChildren()==#G.outlands)
for i,p in ipairs(m:GetChildren())do local pos,size,col,cf=p.CFrame.Position,p.Size,p.Color,p.CFrame;local a,b,c=cf.RightVector,cf.up,cf.back
 local row=G.outlands[i];assert((row.center-pos).Magnitude<1e-5 and (row.size-size).Magnitude<1e-5 and row.role==p.Name)
 assert(row.cf==cf and ((row.shape=="disc")== (p.Shape=="Cylinder")))
 table.insert(exported,string.format('%d,%s,%s,'..string.rep('%.8f,',18)..'%.4f',3,p.Name,p.Shape,pos.X,pos.Y,pos.Z,size.X,size.Y,size.Z,a.X,a.Y,a.Z,b.X,b.Y,b.Z,c.X,c.Y,c.Z,col.X,col.Y,col.Z,p.Transparency))end
return table.concat(exported,'\n')`;
const [geom]=await vm.loadstring(code,'public R2 mesh',true)();writeFileSync(visual+'/public-r2-rows.csv',geom);console.log('PASS actual Detail.portHub emitted',geom.split('\n').length,'parts, exact shape/pose/size');}finally{vm.destroy()}};await comp();

