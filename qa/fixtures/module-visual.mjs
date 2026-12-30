import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const original=read(base+'/src/Client/Detail.lua');const candidate=read(current+'/src/Client/Detail.lua');const models=read(current+'/src/Client/Models.lua').replace(/^local Detail=require[^\n]+\n/,'');const pilot=read(current+'/src/Client/Pilot.client.lua');
const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
CFrame.identity=CFrame.new(0,0,0)
local Enum=setmetatable({},{__index=function(t,k)local v=setmetatable({},{__index=function(_,x)return x end});rawset(t,k,v);return v end})
local function rgb(r,g,b) return v(r,g,b) end
local Color3={fromRGB=rgb}
local ColorSequence={new=function(a,b)return {a,b} end};local NumberSequence={new=function(a,b)return {a,b} end}; local NumberRange={new=function(a,b)return {a,b} end};local NumberSequenceKeypoint={new=function(a,b)return {a,b}end};local UDim2={fromScale=function(a,b)return {a,b}end};local Vector2={new=function(a,b)return {a,b}end}
local Instance={new=function(class)
 local o={ClassName=class,Name=class,children={},Shape="Block",Transparency=0,Reflectance=0,Enabled=false,clearCount=0}
 function o:Clear()self.clearCount+=1 end
 return setmetatable(o,{__newindex=function(self,k,v) if k=="Parent" then if v then table.insert(v.children,self) end end;rawset(self,k,v)end})
end}
`;

const fitting=pilot.slice(pilot.indexOf('local function fittings'),pilot.indexOf('-- A second local model'));
const body=shim+'\n'+fitting+'\nlocal Old=(function() local Detail=(function()\n'+original+'\nend)()\n'+models+'\nend)()\nlocal New=(function() local Detail=(function()\n'+candidate+'\nend)()\n'+models+'\nend)()\n'+String.raw`
local function text(c)return string.format("%.7f,%.7f,%.7f",c.X,c.Y,c.Z)end
local function measure(model)
 local arr,plates={},{}
 local lo,hi={1e9,1e9,1e9},{-1e9,-1e9,-1e9}
 for _,p in ipairs(model.children)do if p.ClassName=="Part" or p.ClassName=="WedgePart" then
  assert(p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery and not p.CastShadow)
  local c=p.CFrame;table.insert(arr,table.concat({p.ClassName,p.Name,p.Shape,tostring(p.Material),text(p.Size),text(c.Position),text(c.RightVector),text(c.up),text(c.back),text(p.Color),tostring(p.Transparency),tostring(p.Reflectance)},"|"))
  local r,u,b=c.RightVector,c.up,c.back
  local h=p.Size*.5
  for _,sx in ipairs({-1,1}) do for _,sy in ipairs({-1,1}) do for _,sz in ipairs({-1,1}) do
    local v=c.Position+r*h.X*sx+u*h.Y*sy+b*h.Z*sz
    local xyz={v.X,v.Y,v.Z}
    for i=1,3 do lo[i]=math.min(lo[i],xyz[i]);hi[i]=math.max(hi[i],xyz[i])end
  end end end
  if p.Name=="Inlay" and math.abs(math.abs(c.Position.X)-3.13)<1e-6 and math.abs(c.Position.Y-.14)<1e-6 and c.Position.Z==0 then table.insert(plates,p) end
 end end
 return arr,plates,lo,hi
end
local function cmp(id,key,enemy,variant,expected)
 local old=Old.ship(Instance.new("Folder"),id,enemy,fittings(key,id),variant)
 local new=New.ship(Instance.new("Folder"),id,enemy,fittings(key,id),variant)
 local a,op,lo,hi=measure(old);local b,np,nlo,nhi=measure(new)
 assert(#a==#b and #op==#np)
 local count=0
 for i=1,#a do if a[i]~=b[i]then count+=1 end end
 assert(count==expected,"diff count "..id.." "..key.." "..count)
 for i=1,3 do assert(math.abs(lo[i]-nlo[i])<1e-6 and math.abs(hi[i]-nhi[i])<1e-6,"AABB changed") end
 if expected>0 then
    assert(#np==2 and #op==2)
    for i=1,2 do assert(np[i].Size.Z==3.8 and math.abs(op[i].Size.Z-5.6)<1e-6 and np[i].Size.X==op[i].Size.X and np[i].Size.Y==op[i].Size.Y) end
 end
 return np
end
local cases=0
for id=4,5 do
 local stock=cmp(id,0,false,nil,2)
 local upgraded=cmp(id,10,false,nil,0)
 assert(stock[1].Size.Z<upgraded[1].Size.Z)
 for _,key in ipairs({20,30,100000,200000,100010,200030,11301,10302}) do
  local hp=fittings(key,id).hp
  cmp(id,key,false,nil,hp==0 and 2 or 0)
  cases+=1
 end
 cases+=2
end
for id=1,3 do cmp(id,0,false,nil,0);cmp(id,10,false,nil,0);cases+=2 end
for variant=1,5 do cmp(5,0,true,variant,0);cases+=1 end
return "PASS "..cases.." targeted fittings: factory armor 3.8 vs purchased 5.6 length (+47%), exact same hull AABB/count/flags, only two stock plates differ, further upgrades/rare armor and light ships/NPC unchanged."
`;
const vm=await LuauState.createAsync();vm.loadstring(candidate,'Detail.lua',true);console.log((await vm.loadstring(body,'module-visual-fixture',true)()).join('\n'));vm.destroy();
