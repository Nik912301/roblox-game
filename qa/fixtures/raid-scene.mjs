import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const visual=resolve(process.argv[3]??base);const chartRoot=resolve(process.argv[4]??base);const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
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
  if k=="GetChildren" or k=="GetDescendants" then return function()return data.children end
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
local state=2707
local Random={new=function(seed)state=seed;return {NextNumber=function(_,a,b)state=state*16807%2147483647;return a+(b-a)*state/2147483647 end}end}
local workspace=Instance.new("Workspace");local Light=Instance.new("Lighting")
local Tween,Debris,Fx={},{},{}
`;


const source=read(visual+'/src/Client/Scene.lua'),pilot=read(visual+'/src/Client/Pilot.client.lua');
const model=read(visual+'/src/Client/RaidDetail.lua'),chart=read(chartRoot+'/src/Shared/Atlas.lua'),detail=read(base+'/src/Client/Detail.lua');
const hub=source.includes('local PortHubGeometry=require')
 ?read(visual+'/src/Shared/PortHubGeometry.lua'):'return {enabled=false}';
const piece=(s,a,b)=>{const start=s.indexOf(a),end=s.indexOf(b,start);if(start<0||end<0)throw Error(a+' missing');return s.slice(start,end)};
if(!pilot.includes('Scene.raid(snap.p,mode,snap.raid)'))throw Error('Pilot entry missing');
const setup=String.raw`
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local neon=Enum.Material.Neon
local cyan,red,gold=rgb(82,230,255),rgb(255,60,78),rgb(255,169,72)
local steel,dark=rgb(102,127,162),rgb(33,43,66)
local mint=rgb(88,255,177)
local Scene={};local sectors={};local space;local sceneId,sceneSurface
local rng=Random.new(2707)
local calls={}
local function record(k) calls[k]=(calls[k] or 0)+1 end
local function stone(...)record("stone")end
local function gateway(...)record("gateway")end
local function tradeSector(...)record("trade")end
local function rimSector(...)record("rim")end
local function planet(...)record("planet")end
local function outposts(...)record("outposts")end
local Civil={place=function(...)record("Civil")end}
local function ball(parent,pos,d,col,mat)local p=Instance.new("Part");p.CFrame=C(pos);p.Size=V(d,d,d);p.Parent=parent;return p end
local M={glow=function(...)record("glow")end,damage=function()end,damageVisible=function()end,ship=function(parent)record("genericShip");return RaidDetail.cargo(parent,C(0,0,0)) end}
local snap,mode;local player={UserId=42};local others={}
local function fittings()return {}end
`;
const tests=String.raw`
local cfg=A.raid;local profile={system=cfg.system};mode="space";sceneId=cfg.system;sceneSurface=false
local p0=V(2200,0,0);local p1=V(2201,0,0)
local function marker(e,i,p)return {id=e..":"..i,index=i,pos=p}end
local function update(state)Scene.raid(profile,mode,state)end
local npc={id=999,active=true,pos=p0,dir=V(1,0,0),hp=44,maxHp=50}
local e={id=npc.id,raid=true,pos=p0,dir=npc.dir,hp=44,hull=5,variant=5}
snap={p=profile,raid={eventId="eventA",revision=1,npc=npc,markers={marker("eventA",1,p0),marker("eventA",2,p1)}} ,pos=V(0,0,0)}
if not cfg.enabled then
 assert(A.systems[cfg.system]==nil)
 local start=#objects;update(snap.raid);sync({e});assert(#objects==start and next(raidCargo)==nil and next(others)==nil)
 for _,id in ipairs({"nacre","thalas","rune"})do sector(A.systems[id])end
 assert(calls.planet==2 and calls.trade==1 and calls.rim==1 and calls.outposts==1)
 return "PASS disabled raid creates no model; legacy sector dispatch retained"
end
local f=sector(A.systems[cfg.system]);assert(f==sectors[cfg.system]);assert(calls.planet==nil and calls.trade==nil and calls.rim==nil and calls.outposts==nil)
update(snap.raid);sync({e})
local a,b=raidCargo["eventA:1"].model,raidCargo["eventA:2"].model
assert(a.Parent==f and b.Parent==f and #a:GetChildren()==8)
local cruiser=others[e.id];assert(cruiser and cruiser.model.Name=="RaidCruiser" and #cruiser.parts==28 and cruiser.bossLights==nil and calls.genericShip==nil)
local original=cruiser.model
assert(original.Parent==workspace)
local n,w=#objects,writes
update(snap.raid);sync({e});assert(#objects==n and w==writes and others[e.id].model==original)
visibility(cruiser,.1,2850);assert(cruiser.alpha==0 and cruiser.outline==1)
visibility(cruiser,1,1000);assert(cruiser.alpha==1 and cruiser.outline<1 and #objects==n)
-- marker pickup removes only the missing marker; later snapshot moves remaining.
snap.raid.markers={marker("eventA",2,p0)};update(snap.raid)
assert(a.destroyed and not b.destroyed and b.WorldPivot.Position==p0 and raidCargo["eventA:1"]==nil)
-- Missing contact, even with authoritative NPC data, cannot create a model.
sync({});assert(next(others)==nil and original.destroyed);local alloc=#objects;sync({});assert(#objects==alloc)
npc.active=false;sync({e});assert(next(others)==nil and #objects==alloc);npc.active=true
sync({e});local before=others[e.id].model
-- new event with reused numeric contact slot and invalid old marker keys.
snap.raid.eventId="eventB";snap.raid.markers={marker("eventA",3,p0),marker("eventB",1,p0),marker("eventB",2,p0),marker("eventB",3,p0),marker("eventB",4,p0)}
update(snap.raid);sync({e});assert(before.destroyed and b.destroyed and others[e.id].model~=before)
local count=0;for _ in pairs(raidCargo)do count+=1 end;assert(count==3)
-- Four valid, unique ordinals; duplicates and fifth slot cannot create more.
snap.raid.markers={marker("eventB",1,p0),marker("eventB",2,p0),marker("eventB",3,p0),marker("eventB",4,p0),marker("eventB",5,p0)};update(snap.raid)
count=0;for _ in pairs(raidCargo)do count+=1 end;assert(count==4)
mode="dock";update(snap.raid);sync({e});assert(next(raidCargo)==nil and next(others)==nil)
mode="space";update(snap.raid);sync({e});profile.system="nacre";sceneId="nacre";update(snap.raid);sync({e});assert(next(raidCargo)==nil and next(others)==nil)
return "PASS cinder sector no legacy planets; authorised cruiser single model, existing fade; stable reuse, event replacement, active/contact gating; max4 cargo from available marker list only; pickup/move/leave cleanup"
`;
const vm=await LuauState.createAsync();for(const [n,v] of [['Scene',source],['Pilot',pilot],['RaidDetail',model]])vm.loadstring(v,n,true);
for(const enabled of [false,true]){
 const pattern=/enabled=(true|false),id="cinderReach"/;if(!pattern.test(chart))throw Error('missing raid flag');const atlas=chart.replace(pattern,'enabled='+enabled+',id="cinderReach"').replace(/enabled=(true|false),id="outlands"/,'enabled=true,id="outlands"');
 const rocks=read(chartRoot+'/src/Shared/DebrisField.lua').replace(/^local A=require[^\n]+\n/m,'');
 const code=shim+'\nlocal RaidDetail=(function()\n'+model+'\nend)()\nlocal Detail=(function()\n'+detail+'\nend)()\nlocal A=(function()\n'+atlas+'\nend)()\nlocal rocks=(function()\n'+rocks+'\nend)()\nlocal PortHubGeometry=(function()\n'+hub+'\nend)()\n'+setup+piece(source,'local function sector(sys)','function Scene.build()')+piece(source,'local raidCargo={}','local personal=')+piece(pilot,'local bossVisual=','local function apply(')+tests;
 console.log((await vm.loadstring(code,enabled?'raid-on':'raid-off',true)()).join('\n'));
}
vm.destroy();
