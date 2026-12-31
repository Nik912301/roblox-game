import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync,writeFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const visual=resolve(process.argv[3]??base+"/src/Server");const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
local oldidx=mt.__index
mt.__index=function(a,k) if k=="R"then return a.X elseif k=="G" then return a.Y elseif k=="B" then return a.Z end return oldidx(a,k)end
cf.__index=function(a,k)if k=="Rotation" then return frame(O,a.RightVector,a.up,a.back)end return cf[k]end
CFrame.identity=CFrame.new(0,0,0)
function cf:PointToWorldSpace(p) return self.Position+self:VectorToWorldSpace(p) end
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
 local function isPart()return class=="Part" or class=="WedgePart" or class=="SpawnLocation" end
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
  elseif k=="PivotTo" then return function(_,pose)
    local pivot=data.WorldPivot;local shift=pose.Position-pivot.Position
    for _,ch in ipairs(data.children) do if ch:IsA("BasePart") then local t=ch.CFrame;ch.CFrame=frame(t.Position+shift,t.RightVector,t.up,t.back) end end
    data.WorldPivot=pose;writes+=1
  end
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
const module=read(visual+'/FactoryRoomDetail.lua');
const controller=read(process.env.CONTROLLER_OVERRIDE||base+'/src/Server/StationWalkController.lua');
const a=controller.indexOf('    local function part(model,name,offset,size,color,collide,center)');
const b=controller.indexOf('    function adapter.destroyAvatar',a);
if(a<0||b<0)throw Error('adapter boundaries');
const body=controller.slice(a,b);
const helper=controller.slice(controller.indexOf("local function committedFactory("),controller.indexOf("local function orderAllowed("));
const setup=`local CanonicalDetail=(function()
${read(base+'/src/Client/Detail.lua')}
end)()
local CanonicalModels=(function()
${read(base+'/src/Client/Models.lua').replace('local Detail=require(script.Parent:WaitForChild("Detail"))','local Detail=CanonicalDetail')}
end)()
local marker=Instance.new("Folder");marker.Name="Models"
local perigee=Instance.new("Folder");perigee.Name="Perigee";marker.Parent=perigee
local scripts=Instance.new("Folder");scripts.Name="StarterPlayerScripts";perigee.Parent=scripts
local service=Instance.new("Folder");scripts.Parent=service
local game={GetService=function(_,key)assert(key=="StarterPlayer");return service end}
local require=function(obj)assert(obj==marker);return CanonicalModels end
local V=Vector3.new
local F=(function()
`+module+`
end)()
local Room=F
local Manual={profileValid=function(p,id)return p.tycoon and p.tycoon.fixtureCommitted==true end}
local Profile={cabinReceipt="crew:pilot:1",cabinPrice=600,cabin=function(p,id)return p.stationCrew and p.completed and p.completed["crew:pilot:1"]==true and p.stationCrew or nil end}
local Controller={}
`+helper+`
local Rules={roomHalf=V(210,24,125),spawn=V(187,3,104),door=V(187,3,112),factoryConsole=V(101,3,-27),loadingConsole=V(172,3,-27),spawnFacing=V(0,0,-1),canReboard=function()return true end,canEnter=function()return false end,canBuild=function()return false end,canLoad=function()return false end,padAt=function()return nil end}
local A={ships={{name="Strizh"},{name="Shilo"}},settlement={workshopSeconds=6},hold=function()return 12 end,cargo=function()return 0 end}
local Workspace=Instance.new("Workspace")
local adapter={}
`;
const views=controller.match(/table.insert\(views,\{id=.*?\}\)/g).join('\n');
const snapshot=controller.slice(controller.indexOf('function Controller:snapshot('),controller.indexOf('-- Real Roblox adapter.'));
const test=shim+'\n'+setup+'\n'+body+'\n'+snapshot+'\nlocal function snapshotViews(center) local views={}\n'+views+'\nreturn views end\n'+(process.argv[4]==='octagon' ? read(dirname(fileURLToPath(import.meta.url))+'/octagon-test.lua') : process.argv[4]==='entry' ? read(dirname(fileURLToPath(import.meta.url))+'/entry-locks.lua') : process.argv[4]==='locks' ? read(dirname(fileURLToPath(import.meta.url))+'/all-locks.lua') : process.argv[4] ? 'local TEST_ID='+Number(process.argv[4])+'\n'+read(dirname(fileURLToPath(import.meta.url))+'/canonical-variant.lua') : read(dirname(fileURLToPath(import.meta.url))+'/canonical-hangar-test.lua'));
const vm=await LuauState.createAsync();
const out=await vm.loadstring(test,'mainbase visual geometry and state',true)();if(process.argv[4]==='octagon'){console.log(out[0]);writeFileSync(dirname(fileURLToPath(import.meta.url))+'/corridor-parts.csv',out[1])}else if(Number(process.argv[4])>=1){console.log(out[0]);writeFileSync(dirname(fileURLToPath(import.meta.url))+'/hangar-350-'+process.argv[4]+'.csv',out[1])}else console.log(out.join('\n'));vm.destroy();


