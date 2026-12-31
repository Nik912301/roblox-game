import {createRequire} from 'node:module';
import {pathToFileURL} from 'node:url';
import {join,resolve} from 'node:path';
import {readFileSync} from 'node:fs';
import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]),draft=resolve(process.argv[3]);
const read=f=>readFileSync(f,'utf8').replace(/\r\n/g,'\n');
const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'../../.local/qa')]})));
const vm=await LuauState.createAsync();
for(const name of ['Pilot.client.lua','StationRoomLighting.lua']){vm.loadstring(read(join(draft,'src/Client',name)),name,true);console.log('compile',name)}
const shim=`
local V={}
local function v(x,y,z) return setmetatable({X=x,Y=y,Z=z or 0},V) end
V.__sub=function(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
V.__add=function(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
local Vector2={new=v}
local Color3={fromRGB=function(r,g,b)return {R=r/255,G=g/255,B=b/255}end,new=function(r,g,b)return {R=r,G=g,B=b}end}
local UDim2={fromOffset=function(x,y)return {0,x,0,y}end,fromScale=function(x,y)return {x,0,y,0}end,new=function(a,b,c,d)return {a,b,c,d}end}
local Enum={Font={},TextXAlignment={},TextYAlignment={}}
local function event() return {Connect=function(self,fn) self.fn=fn;return {Disconnect=function() self.fn=nil end}end} end
local methods={}
function methods:GetChildren() return table.clone(self.children) end
function methods:GetAttribute(key) return self.attributes[key] end
function methods:GetPropertyChangedSignal() return event() end
function methods:FindFirstChild(n) for _,x in ipairs(self.children)do if x.Name==n then return x end end end
function methods:IsA(n) return self.class==n or (n=="BasePart" and self.class=="Part") end
function methods:GetDescendants()
 local out={}
 local function walk(m)for _,x in ipairs(m.children)do table.insert(out,x);walk(x)end end
 walk(self);return out
end
local Instance={}
function Instance.new(class)
 return setmetatable({class=class,children={},attributes={},AbsoluteSize=v(1455,805),Activated=event(),DescendantAdded=event()},{
  __index=methods,__newindex=function(self,k,val)if k=="Parent" and val then table.insert(val.children,self)end rawset(self,k,val) end})
end
local function new(kind,name,parent)
 local o=Instance.new(kind);o.Name=name;if parent then o.Parent=parent end;return o
end
local Workspace=new("Workspace","Workspace")
local Lighting={Ambient=Color3.fromRGB(65,70,80),OutdoorAmbient=Color3.fromRGB(42,47,56),ExposureCompensation=-.2}
local studio=false
local Run={IsStudio=function()return studio end}
local game={GetService=function(_,n)return ({Workspace=Workspace,Lighting=Lighting,RunService=Run})[n]end}
local function model(name,center)
 local m=new("Model",name,Workspace)
 local spawn=new("Part","PrivateSpawn",m);spawn.Position=center+v(187,.5,104)
 local shell=new("Model","ShipyardR2",m)
 local settings={{"Hangar",v(121,0,66),v(162,1,108)},{"Factory",v(103,0,-64),v(84,1,104)},{"CargoHold",v(173,0,-60),v(57,1,96)},{"Warehouse",v(33,0,-61),v(56,1,98)},{"CommandCentre",v(-185,0,0),v(50,1,80)},{"Cabin_-145_-34",v(-145,0,-34),v(30,1,44)},{"Cabin_-145_34",v(-145,0,34),v(30,1,44)},{"IndustrialCorridor",v(103,0,0),v(197,1,24)}}
 local lights={}
 for i,r in ipairs(settings)do
  local rm=new("Model",r[1],shell)
  local floor=new("Part","RoomFloor",rm);floor.Size=r[3];local p=center+r[2];floor.CFrame={PointToObjectSpace=function(_,pos)return pos-p end}
  local lamp=new("Part","RoomLight",rm);local l=new("PointLight","Fixture",lamp);l.Brightness=.62;l.Range=48;l.Enabled=i~=2 and i~=7;lights[i]=l
 end
 return m,lights
end
local function near(a,b) return math.abs(a-b)<.00001 end
local function find(node,name)
 if node.Name==name then return node end
 for _,c in ipairs(node.children) do local x=find(c,name)if x then return x end end
end
`;
const pilot=read(join(draft,'src/Client/Pilot.client.lua'));
const module=read(join(draft,'src/Client/StationRoomLighting.lua'));
assert(!/StationLightingDebug|debugLight|key\.F8/.test(pilot));
assert(!/ScreenGui|TextButton|TextBox|RunService|IsStudio|ExportOutput/.test(module));
assert(pilot.indexOf('UI.roomLighting:leave()')<pilot.indexOf('Scene.walkLighting(false)'));
const test=`
local center=v(36000,12000,0)
local own,lights=model("PersonalStation_1",center)
local other,otherLights=model("PersonalStation_2",center+v(768,0,0))
local oldA,oldO,oldE=Lighting.Ambient,Lighting.OutdoorAmbient,Lighting.ExposureCompensation
local d=M.new()
local q={active=true,phase="active",center=center}
d:update(q,center+v(121,3,66),nil,1)
assert(d.current=="hangar" and near(otherLights[1].Brightness,.62))
assert(Lighting.Ambient.R>oldA.R and Lighting.ExposureCompensation>oldE)
local expected={2,2.5,2.25,1,2.5,1.75,.5,1.75};for i,value in ipairs(expected) do assert(near(lights[i].Brightness,.62*value)) end
assert(not lights[2].Enabled and not lights[7].Enabled,"locked fixture enabled")
d:update(q,center+v(121,3,66),{id="factory"},2)
assert(d.current=="factory")
d:update(q,center+v(-145,3,-34),nil,3)
assert(d.current=="captain")
d:update(q,center+v(-145,3,34),nil,4)
assert(d.current=="crew" and Lighting.Ambient.R<oldA.R)
d:update(q,center+v(100,3,0),nil,5)
assert(d.current=="corridor")
d:leave()
assert(Lighting.Ambient==oldA and Lighting.OutdoorAmbient==oldO and Lighting.ExposureCompensation==oldE)
for i,l in ipairs(lights) do assert(near(l.Brightness,.62) and l.Range==48) end
assert(not lights[2].Enabled and not lights[7].Enabled)
d:update(q,center+v(121,3,66),nil,6)
assert(near(lights[1].Brightness,.62*2))
d:update(nil,nil,nil,7)
assert(near(lights[1].Brightness,.62) and Lighting.Ambient==oldA)
assert(near(otherLights[1].Brightness,.62))
return "PASS automatic 8 calibrated defaults, own model, locked fixture state, preview/feet, exact restore/reentry and no UI/F8"
`;
const source=shim+'\nlocal M=(function()\n'+module+'\nend)()\n'+test;
const out=(await vm.loadstring(source,'station-room-lighting',true)()).join(' ');
console.log(out);assert(out.includes('PASS'));vm.destroy();