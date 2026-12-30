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


const model=read(visual+'/src/Client/StationProductionDetail.lua'),scene=read(visual+'/src/Client/Scene.lua'),pilot=read(base+'/src/Client/Pilot.client.lua'),detail=read(base+'/src/Client/Detail.lua'),atlas=read(base+'/src/Shared/Atlas.lua');
if(!pilot.includes('Scene.ward(snap.p,mode,snap.now,snap.pos,snap.station)'))throw Error('Pilot state forwarding missing');
const piece=(s,a,b)=>{const start=s.indexOf(a),end=s.indexOf(b,start);if(start<0||end<0)throw Error(a+' missing');return s.slice(start,end)};
const setup=String.raw`
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local neon=Enum.Material.Neon;local dark=rgb(33,43,66)
local sectors={outlands=Instance.new("Folder")}
`;
const tests=String.raw`
local cfg=A.settlement;assert(cfg.enabled)
local p={system=cfg.system};local mode="space"
local station={level=3,district="logistics",production={revision=0,isolite=0,kit=0,installed=false,pending=false}}
local function update()updateStationProjection(p,mode,station)end
local function inspect(m,count)
 local found=0
 for _,part in ipairs(m:GetChildren())do if part:IsA("BasePart")then
  found+=1;assert(part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery and not part.CastShadow and part.LocalTransparencyModifier==.30)
 end end
 assert(found==count)
 local status=assert(stationProjectionStatus);assert(status.label and status.sign.AlwaysOnTop==false and status.sign.MaxDistance==(mode=="dock" and 80 or 1400))
 return status
end
cfg.production=false;update();local base=stationProjection;local status=inspect(base,13);assert(status.label.Text=="ПРОЕКЦИЯ  •  L3")
local allocated=#objects;cfg.production=true;update();assert(stationProjection==base and #objects==allocated)
assert(string.find(status.label.Text,"СБОР  •  0/3",1,true) and status.lamps[1].part.Transparency==.55 and status.lamps[2].part.Transparency==.55)
local w=writes;station.production.pending=true;update();assert(writes==w and #objects==allocated and stationProjection==base)
station.production.revision=1;station.production.pending=false;station.production.isolite=1;update()
assert(stationProjection==base and #objects==allocated and string.find(status.label.Text,"СБОРКА  •  1/3",1,true))
assert(status.lamps[1].part.Transparency==.20 and status.lamps[2].part.Transparency==.55)
station.production.revision=2;station.production.kit=1;station.production.isolite=0;update();assert(stationProjection==base and #objects==allocated)
assert(string.find(status.label.Text,"ДОСТАВКА  •  2/3",1,true) and status.lamps[2].part.Transparency==.20)
-- Unacknowledged/malformed 'installed' cannot introduce geometry.
station.production.installed=true;update();assert(stationProjection==base and #objects==allocated and status.label.Text==status.original)
station.production=true;update();assert(stationProjection==base and #objects==allocated)
station.production={revision=3,installed=false,pending=true};update();assert(stationProjection==base and #objects==allocated)
station.production={revision=3,installed=true,pending=false};update();local committed=stationProjection
assert(committed~=base and base.destroyed);status=inspect(committed,22);assert(string.find(status.label.Text,"МОДУЛЬ ВВЕДЁН  •  3/3",1,true))
local mount=assert(committed:FindFirstChild("Mount"));local origin=C(cfg.districtById.logistics.previewPos);assert((origin:PointToObjectSpace(mount.Position)-V(0,13,-23.5)).Magnitude<1e-8)
local n,w=#objects,writes;station.production.pending=true;update();assert(stationProjection==committed and #objects==n and writes==w)
mode="dock";update();local mini=stationProjection;assert(committed.destroyed);inspect(mini,22)
local origin=C(14,5,15)*R(0,-.55,0);local mount=mini:FindFirstChild("Mount");assert((origin:PointToObjectSpace(mount.Position)-V(0,13,-23.5)*.105).Magnitude<1e-8 and math.abs(mount.Size.X-2.52)<1e-8)
station.district="research";update();assert(mini.destroyed and stationProjection:FindFirstChild("ObservationDome"));inspect(stationProjection,21)
station.district="engineering";local r=stationProjection;update();assert(r.destroyed and stationProjection:FindFirstChild("GantryBeam"));inspect(stationProjection,22)
-- A disabled flag or lower level immediately restores original uncommissioned preview.
cfg.production=false;local e=stationProjection;update();assert(e.destroyed);status=inspect(stationProjection,13);assert(status.label.Text==status.original and stationProjection:FindFirstChild("Mount")==nil)
cfg.production=true;station.level=2;update();inspect(stationProjection,10);assert(stationProjection:FindFirstChild("Mount")==nil)
station.level=3;update();local l=stationProjection;mode="down";update();assert(l.destroyed and stationProjection==nil)
mode="space";update();local l=stationProjection;p.system="nacre";update();assert(l.destroyed and stationProjection==nil)
return "PASS flag-off L3 exact 13 parts; committed 0/1/2 stages use old geometry and text; pending/invalid no grant; rev3 22/21/22 inert parts and actual L3 dock scale; stable writes zero; disabled/lower/dock/down/leave cleanup"
`;
const vm=await LuauState.createAsync();for(const [n,s] of [['Scene',scene],['StationProductionDetail',model]])vm.loadstring(s,n,true);
const code=shim+'\nlocal A=(function()\n'+atlas+'\nend)()\nlocal Detail=(function()\n'+detail+'\nend)()\nlocal StationProductionDetail=(function()\n'+model+'\nend)()\n'+setup+piece(scene,'local stationProjection,stationProjectionKey','-- Cargo markers')+tests;
console.log((await vm.loadstring(code,'Production projection lifecycle',true)()).join('\n'));vm.destroy();
