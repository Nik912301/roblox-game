import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=fileURLToPath(new URL('../..',import.meta.url));const previous=process.argv[2]||base;const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const original=read(previous+'/src/Client/Models.lua');const candidate=read(base+'/src/Client/Models.lua');const pilot=read(base+'/src/Client/Pilot.client.lua');const detail=read(base+'/src/Client/Detail.lua');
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
local Detail=(function()
`+detail+String.raw`
end)()
`;
const mod=s=>s.replace(/^local Detail=require[^\n]+\n/,'');const body=shim+'\nlocal Old=(function()\n'+mod(original)+'\nend)()\nlocal New=(function()\n'+mod(candidate)+'\nend)()\n'+String.raw`
local function color(c)return string.format("%.6f,%.6f,%.6f",c.X,c.Y,c.Z)end
local function vecsig(c)return string.format("%.8f,%.8f,%.8f",c.X,c.Y,c.Z)end
local function measure(model)
 local arr={};local colors={};local attachments,vents=0,0
 local function recurse(o)if o.ClassName=="ParticleEmitter" then vents+=1 end;if o.ClassName=="Attachment" and o.Name=="DamageVent" then attachments+=1 end;for _,p in ipairs(o.children)do recurse(p)end end
 recurse(model)
 for _,p in ipairs(model.children)do if p.ClassName=="Part" or p.ClassName=="WedgePart" then
  assert(p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery and not p.CastShadow)
  local c=p.CFrame;table.insert(arr,table.concat({p.ClassName,p.Name,p.Shape,tostring(p.Material),vecsig(p.Size),vecsig(c.Position),vecsig(c.RightVector),vecsig(c.up),vecsig(c.back),tostring(p.Transparency),tostring(p.Reflectance)},"|"));table.insert(colors,color(p.Color))
 end end
 return table.concat(arr,"\n"),colors,attachments,vents
end
local function diff(a,b)local n=0;assert(#a==#b);for i=1,#a do if a[i]~=b[i]then n+=1 end end;return n end
local cases=0
local function test(id,enemy,variant,l)
 local old=Old.ship(Instance.new("Folder"),id,enemy,l,variant);local model,state=New.ship(Instance.new("Folder"),id,enemy,l,variant)
 local geom,before=measure(old);local g,clean,attachments,vents=measure(model);assert(geom==g and diff(before,clean)==0 and attachments==1 and vents==1 and #state.marks==3 and not state.vent.Enabled)
 New.damageVisible(state,true);New.damage(state,100,100);assert(not state.vent.Enabled)
 New.damage(state,65,100);local h,mid=measure(model);assert(h==geom and diff(clean,mid)==3 and state.stage==1 and not state.vent.Enabled)
 New.damage(state,35,100);local j,critical=measure(model);assert(j==geom and diff(clean,critical)==3 and diff(mid,critical)==3 and state.stage==2 and state.vent.Enabled)
 New.damageVisible(state,false);assert(not state.vent.Enabled and state.vent.clearCount==1)
 New.damageVisible(state,false);assert(state.vent.clearCount==1)
 New.damageVisible(state,true);assert(state.vent.Enabled)
 New.damage(state,80,100);local k,repaired=measure(model);assert(k==geom and diff(clean,repaired)==0 and state.stage==0 and not state.vent.Enabled and state.vent.clearCount==2)
 New.damage(state,nil,100);New.damageVisible(state,false);assert(state.stage==0)
 local other,reset=New.ship(Instance.new("Folder"),id,enemy,l,variant);local m,fresh=measure(other);assert(m==geom and diff(clean,fresh)==0 and reset.stage==0 and not reset.vent.Enabled)
 cases+=1
end
for id=1,5 do
 test(id,false,nil,{})
 test(id,false,nil,{gun=4,hp=4,shield=4,speed=4,hold=4,scanner=4,rare=true})
 for variant=1,5 do test(id,true,variant,{}) end
end
return "PASS "..cases.." ship/variant/fitting fixtures: exact BasePart geometry/materials/flags, clean initial colors, 3 damage panels at 65/35%, one bounded vapour attachment/emitter, repaired/reset state exact, disabled + Clear when hidden, no duplicate Clear, boss/rare/glass/lights unchanged."
`;
const extract=pilot.slice(pilot.indexOf('local hullStep'),pilot.indexOf('local function sync(list)'));const maxTest='local A={modules={{key="hp",step=24}},ships={{hp=78,caps={hp=1}},{hp=90,caps={hp=2}}},enemies={{hp=56},{hp=1300}}}\n'+extract+String.raw`
assert(contactMaximum({id=1})==56 and contactMaximum({id=2})==1300)
assert(contactMaximum({ship=1,fit=0})==78 and contactMaximum({ship=1,fit=10})==102 and contactMaximum({ship=1,fit=40})==102)
assert(contactMaximum({ship=2,fit=200020})==138 and contactMaximum({ship=2,fit=nil})==nil and contactMaximum({ship=2,fit=20,courier=true})==nil)
return "PASS NPC/remote HP maximum and courier/unknown-fit filtering."
`;
const vm=await LuauState.createAsync();for(const [name,src] of [['Models.lua',candidate],['Pilot.client.lua',pilot]])vm.loadstring(src,name,true);const result=(await vm.loadstring(body,'visual-damage-fixture',true)()).join('\n');console.log(result);const max=(await vm.loadstring(maxTest,'contact-max-fixture',true)()).join('\n');console.log(max);vm.destroy();
