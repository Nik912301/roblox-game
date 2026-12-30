import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const visual=resolve(process.argv[3]??base);const fieldPath=resolve(process.argv[4]??base+'/src/Shared/NebulaField.lua');const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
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


const model=read(visual+'/src/Client/NebulaDetail.lua'),field=read(fieldPath),scene=read(visual+'/src/Client/Scene.lua'),pilot=read(visual+'/src/Client/Pilot.client.lua');
if(!scene.includes('NebulaDetail.update(NebulaField,parent,id,eye,dt,Light)')||!pilot.includes('Scene.nebula(systemId,mode,cam.CFrame.Position,dt,queued~=nil)'))throw Error('integration missing');
const tests=String.raw`
local V=Vector3.new
local ids={"nacre","thalas","rune","outlands","cinderReach"}
local containers={};for _,id in ipairs(ids)do containers[id]=Instance.new("Folder") end
local initial=#objects;local original=F.enabled;F.enabled=false
D.update(F,containers.nacre,"nacre",V(0,0,0),.1,Light);assert(#objects==initial)
F.enabled=true
Light.FogStart=15500;Light.FogEnd=52000;Light.FogColor=rgb(9,17,38)
local function effect()
 local count,found=0,nil
 for _,x in ipairs(Light:GetChildren())do if x.Name=="LocalNebulaHaze" then count+=1;found=x end end
 assert(count<=1);return found
end
local function fogSame()assert(Light.FogStart==15500 and Light.FogEnd==52000 and Light.FogColor.R==9/255)end
local function activeFolder(id)
 local f=assert(containers[id]:FindFirstChild("LocalNebula_"..id));local count=0
 for _,entry in ipairs(f:GetChildren())do
  count+=1;assert(entry.Anchored and entry.Transparency==1 and not entry.CanCollide and not entry.CanTouch and not entry.CanQuery and not entry.CastShadow)
  local board=entry:GetChildren()[1];assert(board.AlwaysOnTop==false and board.MaxDistance==18000 and board.LightInfluence==0)
 end
 assert(count==4*#F[id] and count<=8)
 for _,other in ipairs(ids)do if other~=id then assert(#containers[other]:GetChildren()==0)end end
 return f,count
end
local function images(f)
 local a={};for _,part in ipairs(f:GetChildren())do local board=part:GetChildren()[1];table.insert(a,board:GetChildren()[1])end;return a
end
local function advance(id,eye,count,step,parent)
 for i=1,count do D.update(F,parent or containers[id],id,eye,step or .06,Light)end
end
local cache,counts={},{}
for _,id in ipairs(ids)do
 local r=F[id][1]
 advance(id,r.center+V(0,0,r.radius*2.7),150)
 local f,n=activeFolder(id);cache[id]=f;counts[id]=n
 assert(not effect() or not effect().Enabled)
 local vis=0;for _,p in ipairs(images(f))do if p.ImageTransparency<.99 then vis+=1 end;assert(p.ImageTransparency>=.25)end
 assert(vis>0)
 -- No writes, allocations or recreations at a fully settled camera position.
 local before,w=#objects,writes;advance(id,r.center+V(0,0,r.radius*2.7),30);assert(#objects==before and writes==w)
 -- Enter gradually, preserving visibility of all physical scene contents.
 advance(id,r.center+V(0,0,r.radius*.8),2)
 local fx=effect();assert(fx and fx.Enabled and fx.Contrast<0 and fx.Contrast>-.035)
 local prior=fx.Contrast;advance(id,r.center,1);assert(fx.Contrast<prior and fx.Contrast>-.035)
 advance(id,r.center,200);assert(fx.Enabled and fx.Contrast>=-.035 and fx.Saturation>=-.04)
 assert(fx.TintColor.R>=.9 and fx.TintColor.G>=.9 and fx.TintColor.B>=.9)
 local before,w=#objects,writes;advance(id,r.center,30);assert(#objects==before and writes==w)
 for _,part in ipairs(f:GetChildren())do if part.Name=="DistantLight" and (part.CFrame.Position-r.center).Magnitude<r.radius then assert(part:GetChildren()[1]:GetChildren()[1].ImageTransparency==1)end end
 advance(id,r.center+V(0,0,r.radius*3),200);assert(not fx.Enabled);fogSame()
 -- Far cull every layer, and stable off state has zero writes.
 local farEye=V(100000,100000,100000);advance(id,farEye,200)
 for _,p in ipairs(images(f))do assert(p.ImageTransparency==1)end
 local w=writes;advance(id,farEye,30);assert(writes==w)
end
local count=#objects
for _,id in ipairs(ids)do advance(id,F[id][1].center,2);assert(activeFolder(id)==cache[id] and #objects==count)end
D.update(F,nil,"cinderReach",V(0,0,0),.06,Light);for _,id in ipairs(ids)do assert(#containers[id]:GetChildren()==0)end
assert(not effect().Enabled and #objects==count);local w=writes
for i=1,30 do D.update(F,nil,"cinderReach",nil,.06,Light)end
assert(writes==w and #objects==count);F.enabled=false
D.update(F,containers.nacre,"nacre",F.nacre[1].center,.06,Light);assert(#objects==count and #containers.nacre:GetChildren()==0);fogSame()
F.enabled=true
local function cadence(hz)
 D.update(F,nil,"nacre",nil,.06,Light)
 for i=1,hz do D.update(F,containers.nacre,"nacre",F.nacre[1].center,1/hz,Light)end
 return effect().Contrast
end
local fast,slow=cadence(144),cadence(10);assert(math.abs(fast-slow)<.00015 and #objects==count)
D.update(F,nil,"nacre",nil,.06,Light);assert(not effect().Enabled)
return "PASS 10/144Hz convergence, flag-off, 5 region caches, counts "..counts.nacre.."/"..counts.thalas.."/"..counts.rune.."/"..counts.outlands.."/"..counts.cinderReach..", active region only, entry/exit fade, close glint/far cull, one bounded haze, zero stable writes and repeat allocation, no fog changes; cached objects "..(count-initial)
`;
const vm=await LuauState.createAsync();for(const [n,s] of [['NebulaDetail',model],['NebulaField',field],['Scene',scene],['Pilot',pilot]])vm.loadstring(s,n,true);
const code=shim+'\nlocal D=(function()\n'+model+'\nend)()\nlocal F=(function()\n'+field+'\nend)()\n'+tests;
console.log((await vm.loadstring(code,'Nebula geometry and lifecycle',true)()).join('\n'));vm.destroy();
