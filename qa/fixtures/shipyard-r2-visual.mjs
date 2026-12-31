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


const visualDir=visual;const scene=read(visualDir+'/src/Client/Scene.lua'),pilot=read(base+'/src/Client/Pilot.client.lua'),detail=read(visualDir+'/src/Client/Detail.lua'),atlas=read(base+'/src/Shared/Atlas.lua'),rules=read(base+'/src/Shared/SettlementRules.lua');
if(!pilot.includes('Scene.ward(snap.p,mode,snap.now,snap.pos,snap.station)'))throw Error('Pilot state forwarding missing');
const piece=(s,a,b)=>{const start=s.indexOf(a),end=s.indexOf(b,start);if(start<0||end<0)throw Error(a+' missing');return s.slice(start,end)};
const setup=String.raw`
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local neon=Enum.Material.Neon;local dark=rgb(33,43,66)
local sectors={outlands=Instance.new("Folder")}
`;
const tests=String.raw`
local cfg=A.settlement;assert(cfg.enabled)
local p={system=cfg.system,completed={}};local mode='space'
local station={level=0,district='logistics',valid=true,production={revision=0,isolite=0,kit=0,installed=false,pending=false}}
local function syncLevel(tier)
 p.completed={};for i=1,tier do local row=Rules.levels[i];p.completed[row.receipt]=true;if row.requiresProject then p.completed[row.requiresProject]=true end end
 station.level=assert(Rules.level(p));assert(station.level==tier)
end
local function update()updateStationProjection(p,mode,station)end
local function inspect(m,count)
 local found,radius=0,0;local origin=m.WorldPivot
 for _,part in ipairs(m:GetChildren())do if part:IsA('BasePart')then
  found+=1;assert(part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery and not part.CastShadow and part.LocalTransparencyModifier==.30)
  for x=-1,1,2 do for y=-1,1,2 do for z=-1,1,2 do local c=part.CFrame.Position+part.CFrame.RightVector*(part.Size.X*x/2)+part.CFrame.up*(part.Size.Y*y/2)+part.CFrame.back*(part.Size.Z*z/2);radius=math.max(radius,(c-origin.Position).Magnitude)end end end
 end end
 assert(radius<=(mode=='dock' and 56*.105 or 56)+1e-6)
 assert(found==count or count==nil);local status=assert(stationProjectionStatus);assert(status.label and status.sign.AlwaysOnTop==false and status.sign.MaxDistance==(mode=='dock' and 80 or 1400))
 return status,found,radius
end
update();assert(not stationProjection)
local counts,radii={},{};local key=station.district
cfg.production=false;cfg.tycoon=false
for tier=1,3 do
 syncLevel(tier);update();local m=stationProjection;assert(m.Name=='ShipyardR2_logistics_'..tier)
 local status,count,r=inspect(m);counts[tier]=count;radii[tier]=r
 assert(m:FindFirstChild('TransferHub') and m:FindFirstChild('CommandBridge') and m:FindFirstChild('Habitat') and m:FindFirstChild('RingShell') and m:FindFirstChild('SolarCell') and m:FindFirstChild('StandardDock'))
 assert((m:FindFirstChild('TechnologyHousing')~=nil)==(tier>=2) and (m:FindFirstChild('HangarHousing')~=nil)==(tier==3))
 assert(not m:FindFirstChild('FactoryMount') and not m:FindFirstChild('CommissionMount'))
 local n,w=#objects,writes;update();assert(stationProjection==m and #objects==n and writes==w)
end
assert(counts[1]<counts[2] and counts[2]<counts[3]);local base=stationProjection;local status=inspect(base,counts[3]);assert(tostring(status.label.Text):find('L3'))
-- Actual V1 commissioning prefix lifecycle and no grant during pending/malformed.
local allocated=#objects;cfg.production=true;update();assert(stationProjection==base and #objects==allocated)
assert(status.lamps[1].part.Transparency==.55 and status.lamps[2].part.Transparency==.55)
local w=writes;station.production.pending=true;update();assert(writes==w and #objects==allocated and stationProjection==base)
station.production.revision=1;station.production.pending=false;station.production.isolite=1;update()
assert(stationProjection==base and #objects==allocated and status.lamps[1].part.Transparency==.20 and status.lamps[2].part.Transparency==.55)
station.production.revision=2;station.production.kit=1;station.production.isolite=0;update();assert(stationProjection==base and #objects==allocated and status.lamps[2].part.Transparency==.20)
station.production.installed=true;update();assert(stationProjection==base and #objects==allocated and status.label.Text==status.original)
station.production={revision=3,installed=false,pending=true};update();assert(stationProjection==base and #objects==allocated)
station.production={revision=3,installed=true,pending=false};update();local committed=stationProjection
assert(committed~=base and base.destroyed);status=inspect(committed,counts[3]+3);assert(committed:FindFirstChild('CommissionMount') and committed:FindFirstChild('CommissionSorter'))
local n,w=#objects,writes;station.production.pending=true;update();assert(stationProjection==committed and #objects==n and writes==w)
-- An enabled but unacknowledged tycoon/factory does not grant geometry.
cfg.tycoon=true;station.tycoon={active=false,enabled=true,pending=true};update();assert(stationProjection==committed)
station.tycoon={active=true,enabled=false,pending=false};update();local factory=stationProjection;assert(committed.destroyed and factory:FindFirstChild('FactoryMount'));local _,maxCount,maxR=inspect(factory,counts[3]+7)
station.tycoon.enabled=true;station.tycoon.pending=true;n,w=#objects,writes;update();assert(stationProjection==factory and #objects==n and writes==w)
mode='dock';update();local mini=stationProjection;assert(factory.destroyed);inspect(mini,counts[3]+7);local origin=C(14,5,15)*R(0,-.55,0);assert((mini.WorldPivot.Position-origin.Position).Magnitude<1e-8)
station.district='research';update();assert(mini.destroyed and stationProjection:FindFirstChild('CommissionObservation'));inspect(stationProjection,counts[3]+6)
station.district='engineering';local r=stationProjection;update();assert(r.destroyed and stationProjection:FindFirstChild('CommissionGantryBeam'));inspect(stationProjection,counts[3]+8)
-- Disabled flags and invalid/lower/dock/down/leave cleanup.
cfg.production=false;cfg.tycoon=false;local e=stationProjection;update();assert(e.destroyed);status=inspect(stationProjection,counts[3]);assert(status.label.Text==status.original and not stationProjection:FindFirstChild('CommissionMount') and not stationProjection:FindFirstChild('FactoryMount'))
cfg.production=true;syncLevel(2);update();inspect(stationProjection,counts[2]);assert(not stationProjection:FindFirstChild('CommissionMount'))
station.valid=false;update();assert(not stationProjection);station.valid=true;syncLevel(3);update();local l=stationProjection;mode='down';update();assert(l.destroyed and not stationProjection)
mode='space';update();local l=stationProjection;p.system='nacre';update();assert(l.destroyed and not stationProjection)
-- Exact actual Outlands old 56m projection anchor clearance proof.
local function lane(point,a,b)local d=b-a;return (point-(a+d*math.clamp((point-a):Dot(d)/d:Dot(d),0,1))).Magnitude end
local margin,siteMargin,projectMargin=math.huge,math.huge,math.huge
for _,row in ipairs(cfg.districts)do
 for i,site in ipairs(A.systems.outlands.sites)do
  siteMargin=math.min(siteMargin,(row.previewPos-site.pos).Magnitude-56-site.radius)
  for j=1,i-1 do margin=math.min(margin,lane(row.previewPos,site.pos,A.systems.outlands.sites[j].pos)-56-220)end
 end
 for _,project in pairs(cfg.projects)do projectMargin=math.min(projectMargin,(row.previewPos-project.pos).Magnitude-56-project.radius)end
 assert((row.previewPos-cfg.arena.pos).Magnitude>cfg.arena.r+cfg.arena.buffer+56 and row.previewPos.Magnitude+56<A.systems.outlands.edge)
end
assert(margin>100 and siteMargin>=90 and projectMargin>=150)
-- Export actual emitted geometry from all paid tiers in the same frame.
local exported={}
for tier=1,3 do local m=Detail.shipyardR2(nil,C(O),tier,'logistics',false,false)
 for _,p in ipairs(m:GetChildren())do local pos,size,col,cf=p.CFrame.Position,p.Size,p.Color,p.CFrame;local a,b,c=cf.RightVector,cf.up,cf.back
 table.insert(exported,string.format('%d,%s,%s,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.8f,%.5f,%.5f,%.5f,%.4f',tier,p.Name,p.Shape,pos.X,pos.Y,pos.Z,size.X,size.Y,size.Z,a.X,a.Y,a.Z,b.X,b.Y,b.Z,c.X,c.Y,c.Z,col.X,col.Y,col.Z,p.Transparency))end end
return string.format('PASS actual paid receipt tiers %d/%d/%d parts (radius %.3f/%.3f/%.3fm), L3 factory + commission logistics %d parts r %.3f, state/cleanup/dock and old projection margins lane/site/project %.2f/%.2f/%.2fm',counts[1],counts[2],counts[3],radii[1],radii[2],radii[3],maxCount,maxR,margin,siteMargin,projectMargin),table.concat(exported,'\n')
`;
const vm=await LuauState.createAsync();for(const [n,s] of [['Scene',scene],['Detail',detail]])vm.loadstring(s,n,true);
const code=shim+'\nlocal A=(function()\n'+atlas+'\nend)()\nlocal Rules=(function()\n'+rules+'\nend)()\nlocal Detail=(function()\n'+detail+'\nend)()\n'+setup+piece(scene,'local stationProjection,stationProjectionKey','-- Cargo markers')+tests;
try{const [report,geom]=await vm.loadstring(code,'shipyard R2 projection lifecycle',true)();console.log(report);if(process.argv.includes('--export'))writeFileSync(visualDir+'/shipyard-r2-actual-rows.csv',geom)}catch(e){let n=Number(String(e).match(/:(\d+):/)?.[1]);console.log(code.split('\n').slice(n-4,n+2));throw e}finally{vm.destroy()}
