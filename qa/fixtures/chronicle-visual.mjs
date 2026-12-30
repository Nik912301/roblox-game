import {createHash} from 'node:crypto';
import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
if(createHash('sha256').update(readFileSync(current+'/assets/models/Relay.rbxmx')).digest('hex')!=="be7dd1e38a7fa192e350065491b91dab3306f68f5789ec2af01b6e67671b51fc")throw Error('Relay model changed: refresh model fixture');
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
local writes=0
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
  elseif k=="Destroy" then return function()set("Parent",nil)end
  else return data[k] or find(k) end
 end
 o=setmetatable({},{__index=function(_,k)return get(k)end,__newindex=function(_,k,val)set(k,val)end})
 table.insert(objects,o)
 return o
end
local state=2707
local Random={new=function(seed)state=seed;return {NextNumber=function(_,a,b)state=state*16807%2147483647;return a+(b-a)*state/2147483647 end}end}
local workspace=Instance.new("Workspace");local Light=Instance.new("Lighting")
local Tween,Debris,Fx={},{},{}
`+String.raw`local templates={}
templates["Relay"]={}
table.insert(templates["Relay"],{Name="Body",Size=v(4,3,5),CFrame=frame(v(0,0,0),v(1,0,0),v(0,1,0),v(0,0,1)),Color=rgb(118,140,151),Material="Metal",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(3,1,0.25),CFrame=frame(v(0,0,-2.55),v(1,0,0),v(0,1,0),v(0,0,1)),Color=rgb(38,70,94),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Light",Size=v(2,0.2,0.1),CFrame=frame(v(0,0,-2.7),v(1,0,0),v(0,1,0),v(0,0,1)),Color=rgb(170,207,238),Material="Neon",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(8,0.3,0.4),CFrame=frame(v(-5,0,0),v(1,0,0),v(0,1,0),v(0,0,1)),Color=rgb(92,109,130),Material="DiamondPlate",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(-3,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.990268069,-0.139173101),v(0.000000000,0.139173101,0.990268069)),Color=rgb(30,70,105),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(-4.5,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.981627183,-0.190808995),v(0.000000000,0.190808995,0.981627183)),Color=rgb(38,90,128),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(-6,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.970295726,-0.241921896),v(0.000000000,0.241921896,0.970295726)),Color=rgb(45,109,144),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(-7.5,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.956304756,-0.292371705),v(0.000000000,0.292371705,0.956304756)),Color=rgb(38,90,128),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(-9,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.939692621,-0.342020143),v(0.000000000,0.342020143,0.939692621)),Color=rgb(30,70,105),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(8,0.3,0.4),CFrame=frame(v(5,0,0),v(1,0,0),v(0,1,0),v(0,0,1)),Color=rgb(92,109,130),Material="DiamondPlate",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(3,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.990268069,0.139173101),v(0.000000000,-0.139173101,0.990268069)),Color=rgb(30,70,105),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(4.5,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.981627183,0.190808995),v(0.000000000,-0.190808995,0.981627183)),Color=rgb(38,90,128),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(6,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.970295726,0.241921896),v(0.000000000,-0.241921896,0.970295726)),Color=rgb(45,109,144),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(7.5,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.956304756,0.292371705),v(0.000000000,-0.292371705,0.956304756)),Color=rgb(38,90,128),Material="Glass",Shape="Block"})
table.insert(templates["Relay"],{Name="Body",Size=v(1.4,0.22,4),CFrame=frame(v(9,0,0),v(1.000000000,0.000000000,0.000000000),v(0.000000000,0.939692621,0.342020143),v(0.000000000,-0.342020143,0.939692621)),Color=rgb(30,70,105),Material="Glass",Shape="Block"})
`+String.raw`
function templates:WaitForChild(name)
 local source=assert(self[name],name)
 return {Clone=function()
  local model=Instance.new("Model");model.Name=name
  for _,row in ipairs(source)do local p=Instance.new("Part");for key,val in pairs(row)do p[key]=val end;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false;p.Parent=model end
  return model
 end}
end
local Detail=(function()
`+read(current+'/src/Client/Detail.lua')+String.raw`
end)()
local M=(function()
`+read(base+'/src/Client/Models.lua').replace(/^local Detail=require[^\n]+\n/,'')+String.raw`
end)()
local Civil=(function()
`+read(base+'/src/Client/Civil.lua').replace(/^local templates=[^\n]+\n/,'').replace(/^local Detail=require[^\n]+\n/,'')+String.raw`
end)()
`;


const scene=read(current+'/src/Client/Scene.lua');
const chronicle=read(current+'/src/Shared/Atlas.lua');
const helper=scene.slice(scene.indexOf('local lensService,lensAccent'),scene.indexOf('local function outposts()'));
const tail=String.raw`
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local lab=A.byId.lab
local terminal=C(lab.pos)*R(.32,-.6,.18)*C(0,62,0)
local relay=Civil.place("Relay",workspace,terminal,3.5,"spectrum","Research")
rememberLens(relay);assert(lensService and #lensService==3 and lensAccent==false)
local function sig(parts)
 local arr={}
 for _,p in ipairs(parts)do if p:IsA("BasePart") then local c=p.CFrame;table.insert(arr,table.concat({p.Name,p.Material,p.Shape,p.Size.X,p.Size.Y,p.Size.Z,c.Position.X,c.Position.Y,c.Position.Z,c.RightVector.X,c.RightVector.Y,c.RightVector.Z,c.up.X,c.up.Y,c.up.Z,p.CanCollide==true and 1 or 0,p.CanQuery==true and 1 or 0,p.CanTouch==true and 1 or 0,p.CastShadow==true and 1 or 0},"|"))end end
 return table.concat(arr,"\n")
end
local children=relay:GetChildren();assert(#children==25)
local before=sig(children)
local unchanged={}
for _,p in ipairs(children)do if not string.find(p.Name,"RelayServiceStrip_",1,true)then unchanged[p]={color=p.Color,alpha=p.Transparency}end end
local function check(active)
 assert(lensAccent==active and sig(children)==before and #relay:GetChildren()==25)
 for p,ref in pairs(unchanged)do assert(p.Color==ref.color and p.Transparency==ref.alpha)end
 for i,row in ipairs(lensService)do
  local p=row.part
  if active and i==1 then assert(math.abs(p.Color.R-153/255)<1e-8 and math.abs(p.Color.G-219/255)<1e-8)
  elseif active and i==3 then assert(math.abs(p.Color.R-237/255)<1e-8 and math.abs(p.Color.G-185/255)<1e-8)
  else assert(p.Color==row.color)end
  assert(p.Transparency==(active and i==2 and .72 or row.transparency))
 end
end
local p={system="nacre",chapter2={done={}},completed={}}
local c=A.chronicle
local cases=0
local function step(mode,pos,active,expected)
 local n,q=#objects,writes;chronicleAccent(p,mode,pos);check(active);assert(#objects==n and writes-q==expected,"writes "..(writes-q).." exp "..expected);cases+=1
end
assert(A.chronicleStage(p)==0);step("space",lab.pos,false,0)
p.chapter2.done.C10=true;assert(A.chronicleStage(p)==1);step("space",lab.pos,false,0)
p.completed[c.accepted]=true;assert(A.chronicleStage(p)==2)
step("space",lab.pos+V(lab.radius+1,0,0),false,0)
step("dock",lab.pos,false,0)
step("space",nil,false,0)
step("space",lab.pos,true,3)
step("space",lab.pos,true,0)
step("space",lab.pos+V(lab.radius+1,0,0),false,3)
step("space",lab.pos,true,3)
p.system="thalas";step("space",lab.pos,false,3)
p.system="nacre";step("space",lab.pos,true,3)
step("surface",lab.pos,false,3);step("space",lab.pos,true,3)
step("down",lab.pos,false,3);step("space",lab.pos,true,3)
p.completed[c.verified]=true;assert(A.chronicleStage(p)==3);step("space",lab.pos,false,3)
p.completed[c.record]=true;assert(A.chronicleStage(p)==4);step("space",lab.pos,false,0)
return "PASS "..cases.." actual chronicleStage and Relay fixtures. No extra objects, 25 BaseParts exact geometry/material/flags and other decor/faction sign unchanged, only 3 existing strip properties updated per enter/leave; repeated/locked/stage1/stage3/stage4/outside/dock/down/surface/other system/nil all restored or zero writes."
`;
const vm=await LuauState.createAsync();for(const path of ['Detail.lua','Scene.lua','Pilot.client.lua'])vm.loadstring(read(current+'/src/Client/'+path),path,true);
const body=shim+'\nlocal A=(function()\n'+chronicle+'\nend)()\n'+helper+tail;
const res=(await vm.loadstring(body,'chronicle-visual-fixture',true)()).join('\n');console.log(res);vm.destroy();
