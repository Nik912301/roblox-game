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


const source=read(visual+'/src/Client/Scene.lua'),detail=read(visual+'/src/Client/Detail.lua'),atlas=read(base+'/src/Shared/Atlas.lua'),rocks=read(base+'/src/Shared/DebrisField.lua').replace(/^local A=require[^\n]+\n/m,'');
if(!source.includes('neutralObservation(p,mode,pos)\n    if anomaly then'))throw Error('ward entry missing');
const piece=(s,a,b)=>{const start=s.indexOf(a),end=s.indexOf(b,start);if(start<0||end<0)throw Error(a+' missing');return s.slice(start,end)};
const setup=String.raw`
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local neon=Enum.Material.Neon;local dark,steel,gold=rgb(33,43,66),rgb(102,127,162),rgb(255,169,72)
local space=Instance.new("Folder")
local sectors={thalas=Instance.new("Folder"),rune=Instance.new("Folder"),nacre=Instance.new("Folder")}
local Civil={place=function()end}
local rng=Random.new(2707);local draws=0
local function rand(a,b)draws+=1;return rng:NextNumber(a,b)end
local function part(parent,cf,size,color,material,shape)
 local p=Instance.new(shape=="wedge" and "WedgePart" or "Part");p.CFrame=cf;p.Size=size;p.Color=color;p.Material=material;p.Parent=parent
 p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
 return p
end
`;
const tests=String.raw`
local notes=A.neutralNotes;assert(#notes==2)
local p={system="nacre",completed={}}
local n=#objects;neutralObservation(p,"space",V(0,0,0));assert(#objects==n)
local function corners(m,origin)
 local maxRadius=0
 for _,q in ipairs(m:GetChildren())do
  assert(q.Anchored and not q.CanCollide and not q.CanQuery and not q.CanTouch and not q.CastShadow)
  for _,x in ipairs({-1,1})do for _,y in ipairs({-1,1})do for _,z in ipairs({-1,1})do
   local world=q.CFrame.Position+q.CFrame:VectorToWorldSpace(V(x*q.Size.X/2,y*q.Size.Y/2,z*q.Size.Z/2))
   maxRadius=math.max(maxRadius,(world-origin).Magnitude)
  end end end
 end
 return maxRadius
end
local models,counts={},{}
for i,row in ipairs(notes)do
 p.system=row.system
 neutralObservation(p,"space",row.pos+V(0,0,851));assert(activeSurvey==nil)
 neutralObservation(p,"space",row.pos+V(0,0,849));local v=assert(activeSurvey);assert(v.model.Parent==sectors[row.system])
 local r=corners(v.model,row.pos);assert(r<42 and r<row.radius)
 local gap=math.huge
 for _,rock in ipairs(rocks[row.system])do gap=math.min(gap,(row.pos-rock.pos).Magnitude-rock.size*.7-r)end
 assert(gap>0 and A.protected(A.systems[row.system],row.pos))
 counts[i]=#v.parts;models[i]=v.model;assert(counts[i]==(i==1 and 6 or 8))
 for _,q in ipairs(v.parts)do assert(q.LocalTransparencyModifier>=.99 and q.Transparency>=.55) end
 neutralObservation(p,"space",row.pos);for _,q in ipairs(v.parts)do assert(q.LocalTransparencyModifier==0)end
 local n,w=#objects,writes;neutralObservation(p,"space",row.pos);assert(#objects==n and writes==w)
 neutralObservation(p,"dock",row.pos);assert(activeSurvey==nil and v.model.Parent==nil)
 neutralObservation(p,"space",row.pos);assert(activeSurvey==v and #objects==n)
 p.completed[row.receipt]=true;neutralObservation(p,"space",row.pos);assert(activeSurvey==nil and v.model.Parent==nil)
 print(row.id,"radius",r,"extra rock clearance",gap,"parts",counts[i])
end
assert(models[1]~=models[2]);local n=#objects;neutralObservation(p,"space",notes[2].pos);assert(#objects==n and activeSurvey==nil)
-- Exact largest pre-existing Rune scrap selected; sector's stone loop invokes
-- the alternate geometry once, not every scrap or any other system.
local picks,maxSize=0,0;local maxRock
for _,rock in ipairs(rocks.rune)do if rock.cluster=="runeShards" and rock.kind=="scrap" then if rock.size>maxSize then maxSize=rock.size;maxRock=rock end end end
assert(maxRock)
local oldStone=stone
local function capture(sys)
 local f=Instance.new("Folder");space=f
 stone=function(pos,size,index,kind,oldFreight)if oldFreight then picks+=1;assert(sys.id=="rune" and size==maxSize and pos==maxRock.pos and kind=="scrap")end end
 sectorProbe(sys)
end
for _,id in ipairs({"nacre","thalas","rune","outlands","cinderReach"})do capture(A.systems[id])end
assert(picks==1);stone=oldStone
-- Same actual seed and primary geometry. Compare ordinary and one variant.
local originalSpace=Instance.new("Folder");space=originalSpace;rng=Random.new(2710);draws=0
stone(maxRock.pos,maxRock.size,1,"scrap",false);assert(draws==3 and #space:GetChildren()==3)
local specialSpace=Instance.new("Folder");space=specialSpace;rng=Random.new(2710);draws=0
stone(maxRock.pos,maxRock.size,1,"scrap",true);assert(draws==3 and #space:GetChildren()==5)
local old,new=originalSpace:GetChildren(),specialSpace:GetChildren()
for i=1,3 do assert((old[i].Size-new[i].Size).Magnitude<1e-8 and (old[i].CFrame.Position-new[i].CFrame.Position).Magnitude<1e-8 and (old[i].CFrame.RightVector-new[i].CFrame.RightVector).Magnitude<1e-8)end
local radius=corners(specialSpace,maxRock.pos);assert(radius<=maxRock.size*.70+1e-6 and new[2]:IsA("BasePart") and new[2].ClassName=="WedgePart")
print("old freight",maxRock.size,"render radius",radius,"collision radius",maxRock.size*.7)
return "PASS real observation positions/clearance, 6/8 quiet open parts, no extra marker after completion, fade/cache; existing biggest Rune scrap only, unchanged main envelope/three RNG draws, extra two within existing collision sphere"
`;
const vm=await LuauState.createAsync();for(const [n,s] of [['Scene',source],['Detail',detail]])vm.loadstring(s,n,true);
const sector=piece(source,'local function sector(sys)','    for _,zone in ipairs(A.patrols or {}) do').replace('local function sector(sys)','local function sectorProbe(sys)')+'\nreturn folder\nend\n';
const code=shim+'\nlocal A=(function()\n'+atlas+'\nend)()\nlocal rocks=(function()\n'+rocks+'\nend)()\nlocal Detail=(function()\n'+detail+'\nend)()\n'+setup+piece(source,'local function stone','local function planet')+sector+piece(source,'local surveyViews,activeSurvey','local personal=')+tests;
console.log((await vm.loadstring(code,'Neutral sight geometry and lifecycle',true)()).join('\n'));vm.destroy();
