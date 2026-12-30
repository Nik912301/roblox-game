import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const modelSource=resolve(process.argv[3]??base+'/src/Client/RaidDetail.lua');const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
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


const model=read(modelSource);
const tests=String.raw`
local function check(make,limit,expected,expectedName,pose)
 local owner=Instance.new("Folder")
 local m=make(owner,pose)
 assert(m.Parent==owner and m.Name==expectedName and m.WorldPivot==pose)
 local lo,hi=Vector3.new(1e8,1e8,1e8),Vector3.new(-1e8,-1e8,-1e8)
 local maxRadius,neon=0,0
 local children=m:GetChildren();assert(#children==expected)
 for _,p in ipairs(children)do
  assert(p:IsA("BasePart") and p.Anchored and p.CanCollide==false and p.CanTouch==false and p.CanQuery==false and p.CastShadow==false)
  assert(#p:GetChildren()==0)
  if p.Material==Enum.Material.Neon then neon+=1;assert(p.Transparency>=.20) end
  for _,x in ipairs({-1,1})do for _,y in ipairs({-1,1})do for _,z in ipairs({-1,1})do
   local world=p.CFrame.Position+p.CFrame:VectorToWorldSpace(Vector3.new(x*p.Size.X/2,y*p.Size.Y/2,z*p.Size.Z/2))
   local c=pose:PointToObjectSpace(world)
   maxRadius=math.max(maxRadius,(world-pose.Position).Magnitude)
   lo=lo:Min(c);hi=hi:Max(c)
  end end end
 end
 assert(maxRadius<=limit and neon>0 and neon<=4)
 local size=hi-lo;assert(size.Z>size.X and size.Z>size.Y or expectedName=="RaidCargoCrate")
 m:Destroy();assert(m.Parent==nil and #owner:GetChildren()==0)
 return string.format("%s: %d Parts, %d static markers, %.2f x %.2f x %.2f m, OBB-corner max %.3f m",expectedName,#children,neon,size.X,size.Y,size.Z,maxRadius),maxRadius
end
local summary={}
local poses={CFrame.new(0,0,0),CFrame.new(1234,654,-897)*CFrame.Angles(.37,1.3,-.59),CFrame.new(-888,-156,215)*CFrame.Angles(-.7,-2.1,1.27)}
for i,pose in ipairs(poses) do
 local cruiser,r=check(D.cruiser,120,28,"RaidCruiser",pose)
 local cargo,c=check(D.cargo,12,8,"RaidCargoCrate",pose)
 if i==1 then table.insert(summary,cruiser);table.insert(summary,cargo) else assert(math.abs(r-rr)<1e-6 and math.abs(c-cc)<1e-6) end
 rr=r;cc=c
end
return table.concat(summary,"\n").."\nPASS arbitrary orientation/translation, inert parts/no emitters, cleanup."
`;
const vm=await LuauState.createAsync();vm.loadstring(model,'RaidDetail compile',true);
console.log((await vm.loadstring(shim+'\nlocal D=(function()\n'+model+'\nend)()\n'+tests,'Raid model fixture',true)()).join('\n'));vm.destroy();
