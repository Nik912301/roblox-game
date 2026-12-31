import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const visual=resolve(process.argv[3]??base+"/src/Server");const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
local oldidx=mt.__index
mt.__index=function(a,k) if k=="R"then return a.X elseif k=="G" then return a.Y elseif k=="B" then return a.Z end return oldidx(a,k)end
cf.__index=function(a,k)if k=="Rotation" then return frame(O,a.RightVector,a.up,a.back)end return cf[k]end
CFrame.identity=CFrame.new(0,0,0)
local function rgb(r,g,b)return v(r/255,g/255,b/255)end
local Color3={fromRGB=rgb}
local function typeof(p)if getmetatable(p)==mt then return "Vector3" end return type(p) end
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
   if val then table.insert(val:GetChildren(),o);if data.Name=="RaidCargoCrate" then local n=0;for _,p in ipairs(val:GetChildren())do if p.Name=="RaidCargoCrate" then n+=1 end end;assert(n<=4)end end
  end
  data[k]=val;writes+=1
 end
 local function get(k)
  if k=="GetChildren" then return function()return data.children end
  elseif k=="GetDescendants" then return function()local all={};local function add(obj)for _,ch in ipairs(obj:GetChildren())do table.insert(all,ch);add(ch)end end;add(o);return all end
  elseif k=="PivotTo" then return function(_,pose)data.WorldPivot=pose;writes+=1 end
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
`;
const module=read(visual+'/FactoryRoomDetail.lua'); const vm=await LuauState.createAsync();
const walk=read(visual+'/StationWalkRules.lua')
const controller=read(visual+'/StationWalkController.lua')
for(const key of ['Walk.spawn=V(0,3,-20)','Walk.loadingConsole=V(24,3,14)','Walk.factoryConsole=V(-12,3,12)','Walk.factoryRadius=5'])if(!walk.includes(key))throw Error(key)
for(const key of ['Room.create(model,c)','Room.update(e.room.factory','Room.stock(e.room.factory'])if(!controller.includes(key))throw Error(key)
const manual=read(visual+'/TycoonManual.lua')
const policy=manual.slice(manual.indexOf('local policy='),manual.indexOf('local tickets='))
const rules=read(base+'/src/Shared/TycoonDeliveryRules.lua')
const test=shim+'\nlocal Rules=(function()\n'+rules+'\nend)()\n'+policy+'\nlocal V=Vector3.new\nlocal F=(function()\n'+module+'\nend)()\n'+String.raw`
local room=Instance.new("Model");local center=V(36000,12000,0)
local v=F.create(room,center)
local function checkParts()
 local count,solids=0,0
 for _,p in ipairs(v.model:GetDescendants())do if p:IsA("BasePart")then
  count+=1;assert(p.Anchored and not p.CanTouch);local offset=p.Position-center;local half=p.Size*.5
  assert(math.abs(offset.X)+half.X<=35 and math.abs(offset.Z)+half.Z<=29)
  assert(offset.Y-half.Y>=-1e-8 and offset.Y+half.Y<=15)
  if p.CanCollide then solids+=1;assert(math.abs(offset.X)-half.X>=8);assert(p.CanQuery)
   -- door, central corridor, spawn, loading console, factory action coordinate
   for _,pt in ipairs({V(0,3,-24),V(0,3,-20),F.loadingConsole,F.buildConsole})do
    local d=pt-offset;assert(math.abs(d.X)>half.X+1.5 or math.abs(d.Z)>half.Z+1.5)
   end
  else assert(not p.CanQuery) end
 end end
 return count,solids
end
assert(F.update(v,0,false,true));local a,b=checkParts();assert(a==29 and b==2 and v.installed==nil)
assert(F.update(v,0,false,false));assert(v.installed==nil and v.label.Text:find("СВОБОДНА"))
local state=assert(Rules.new({owner="42",online=true,stationLevel=1,commissioned=false},policy))
assert(state.factory==1 and v.installed==nil and v.buildTitle.Text=="СТАНОК")
for _,p in ipairs({v.model.FactoryWayfinding,v.model.LoadingWayfinding}) do
 local offset=p.Position-center
 local dest=p.Name=="FactoryWayfinding" and F.buildConsole or F.loadingConsole
 assert(offset.X==dest.X and offset.Z==dest.Z and offset.Y-p.Size.Y*.5>6)
 local g=p.ConsoleSign
 assert(not p.CanCollide and not p.CanQuery and not p.CanTouch and not g.AlwaysOnTop and g.Face==Enum.NormalId.Front)
 assert((offset-V(0,3,-20)).Magnitude<g.MaxDistance)
end
local committed={tycoon=state,tycoonFactoryEnabled=true}
assert(F.update(v,committed.tycoon.factory,committed.tycoonFactoryEnabled,false))
assert(v.buildTitle.Text=="ЦЕХ I" and v.installed.BeltBase and v.installed.Sorter and v.installed.Hopper)
local c,d=checkParts();assert(c==41 and d==5 and v.installed)
F.stock(v,{17,18})
assert(v.model.Batch_17 and v.model.Batch_18)
local count,solid=checkParts();assert(count==43 and solid==7)
F.stock(v,{18});assert(not v.model.Batch_17 and v.boxes[1].Name=="Batch_18" and not v.boxes[2])
F.stock(v,{});assert(not v.boxes[1])
local existing=v.installed;local writes0=writes;assert(F.update(v,1,true,false) and v.installed==existing and writes==writes0)
assert(F.update(v,1,false,true) and v.installed==existing);assert(v.label.Text:find("ОЖИДАНИЕ"));assert(not F.update(v,2,true,false) and v.installed==existing)
assert(F.update(v,1,false,false) and v.label.Text:find("ПАУЗА"));F.update(v,0,false,false);assert(v.buildTitle.Text=="СТАНОК" and not v.installed and #v.model:GetDescendants()>0)
local e,f=checkParts();assert(e==a and f==b);F.destroy(v);assert(#room:GetChildren()==0)
return "PASS 29→41 parts, 2 exact stock IDs (2→5 solid); continuous clear walkway, console approach and room bounds, pending/status/reuse/invalid tier and cleanup"
`;console.log((await vm.loadstring(test,'factory-room geometry and state',true)()).join('\n'));vm.destroy();
