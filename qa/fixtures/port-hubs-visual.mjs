import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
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


const model=read(visual+'/src/Client/Detail.lua'),field=read(visual+'/src/Shared/PortHubGeometry.lua'),scene=read(visual+'/src/Client/Scene.lua'),atlas=read(base+'/src/Shared/Atlas.lua'),rocks=read(base+'/src/Shared/DebrisField.lua').replace(/^local A=require[^\n]+\n/m,'');
if(!scene.includes('if PortHubGeometry.enabled and PortHubGeometry[sys.id] then\n        Detail.portHub(space,sys.id,PortHubGeometry[sys.id])'))throw Error('feature fence missing');
const piece=(s,a,b)=>{const start=s.indexOf(a),end=s.indexOf(b,start);if(start<0||end<0)throw Error(a+' missing');return s.slice(start,end)};
const setup=String.raw`
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local neon=Enum.Material.Neon
local gold,mint=rgb(255,169,72),rgb(88,255,177)
local space;local sectors={};local rng=Random.new(2707)
local function stone(...)end
local function gateway(...)end
local function tradeSector(...)end
local function rimSector(...)end
local function planet(...)end
local function outposts(...)end
local Civil={place=function(...)end}
local function ball(parent,pos,d,col,mat)local p=Instance.new("Part");p.CFrame=C(pos);p.Size=V(d,d,d);p.Parent=parent;return p end
local M={glow=function(...)end}
`;
const tests=String.raw`
assert(type(PortHubGeometry.enabled)=="boolean" and PortHubGeometry.outlands~=nil and PortHubGeometry.cinderReach==nil)
PortHubGeometry.enabled=false
local names={"nacre","thalas","rune","outlands"}
for _,id in ipairs({"nacre","thalas","rune","outlands","cinderReach"})do local f=sector(A.systems[id]);assert(not f:FindFirstChild("PortExterior_"..id))end
PortHubGeometry.enabled=true
local outputs,geom={},{}
for i,id in ipairs(names)do
 local rows=PortHubGeometry[id];assert(#rows==(id=="outlands" and 32 or 24))
 local f=sector(A.systems[id]);local m=assert(f:FindFirstChild("PortExterior_"..id));local parts=m:GetChildren();assert(#parts==(id=="outlands" and 60 or 44))
 local keys={};local lo,hi=V(1e8,1e8,1e8),V(-1e8,-1e8,-1e8);local maxR,minR=0,math.huge
 for _,row in ipairs(rows)do
  local p=assert(m:FindFirstChild(row.id));assert(not keys[row.id]);keys[row.id]=true
  assert(p.Size==row.size and (p.Position-row.center).Magnitude==0 and p.Transparency==0 and p.Material~=neon)
  local half=row.size*.5;local q=row.center;local abs=V(math.max(0,math.abs(q.X)-half.X),math.max(0,math.abs(q.Y)-half.Y),math.max(0,math.abs(q.Z)-half.Z));minR=math.min(minR,abs.Magnitude)
 end
 local shells,trims=0,0
 for _,part in ipairs(parts)do
  assert(part:IsA("BasePart") and part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery and not part.CastShadow and part.Material~=neon and #part:GetChildren()==0)
  if part.Name=="HubPaint" then
   trims+=1;local fits=false
   for _,row in ipairs(rows)do
    local delta=part.Position-row.center
    if math.abs(delta.X)+part.Size.X/2<=row.size.X/2+.001 and math.abs(delta.Y)+part.Size.Y/2<=row.size.Y/2+.001 and math.abs(delta.Z)+part.Size.Z/2<=row.size.Z/2+.081 then fits=true break end
   end
   assert(fits,"paint outside matched shell")
  else shells+=1;assert(keys[part.Name])end
  for _,x in ipairs({-1,1})do for _,y in ipairs({-1,1})do for _,z in ipairs({-1,1})do
   local world=part.Position+part.CFrame:VectorToWorldSpace(V(x*part.Size.X/2,y*part.Size.Y/2,z*part.Size.Z/2));lo=lo:Min(world);hi=hi:Max(world);maxR=math.max(maxR,world.Magnitude)
  end end end
  local c=part.CFrame;local co=part.Color;local function v(a)return table.concat({a.X,a.Y,a.Z},"\t")end
  table.insert(geom,table.concat({i,part.ClassName,part.Shape,part.Material,(co.R*255)..","..(co.G*255)..","..(co.B*255),part.Transparency,part.Reflectance,v(part.Size),v(c.Position),v(c.RightVector),v(c.up),v(c.back)},"\t"))
 end
 assert(shells==(id=="outlands" and 32 or 24) and trims==(id=="outlands" and 28 or 20) and minR>175+6 and maxR<(id=="outlands" and 650 or 550))
 table.insert(outputs,string.format("%s: %d+%d Parts, %.1f×%.1f×%.1fm, maxR %.2f, nearest solid to dock origin %.2f",id,shells,trims,hi.X-lo.X,hi.Y-lo.Y,hi.Z-lo.Z,maxR,minR))
end
for _,id in ipairs({"cinderReach"})do local f=sector(A.systems[id]);assert(not f:FindFirstChild("PortExterior_"..id))end
return table.concat(outputs,"\n").."\nPASS flag-off unchanged, 4 main ports including unified industrial hub, exact primary box identities and bounds, paint <=.08m, no Neon/emitters/GUI/physics changes in visual; server collider route validation separate.",table.concat(geom,"\n")
`;
const vm=await LuauState.createAsync();for(const [n,s] of [['Scene',scene],['Detail',model],['PortHubGeometry',field]])vm.loadstring(s,n,true);
const code=shim+'\nlocal PortHubGeometry=(function()\n'+field+'\nend)()\nlocal A=(function()\n'+atlas+'\nend)()\nlocal rocks=(function()\n'+rocks+'\nend)()\nlocal Detail=(function()\n'+model+'\nend)()\n'+setup+piece(scene,'local function sector(sys)','function Scene.build()')+tests;
const result=await vm.loadstring(code,'grand public hub exact geometry',true)();console.log(result[0]);if(process.argv.includes('--export'))console.log('---GEOMETRY---\n'+result[1]);vm.destroy();
