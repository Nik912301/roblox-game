import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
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

const source=read(base+'/src/Client/Scene.lua');
const pilot=read(base+'/src/Client/Pilot.client.lua');
const chart=read(base+'/src/Shared/Atlas.lua');
const hub=source.includes('local PortHubGeometry=require')
 ?read(base+'/src/Shared/PortHubGeometry.lua'):'return {enabled=false}';
const detail=read(base+'/src/Client/Detail.lua');
const piece=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));
if(!pilot.includes('Scene.ward(snap.p,mode,snap.now,snap.pos,snap.station)'))throw Error('Pilot entry missing');
const setup=String.raw`
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local neon=Enum.Material.Neon
local cyan,red,gold=rgb(82,230,255),rgb(255,60,78),rgb(255,169,72)
local steel,dark=rgb(102,127,162),rgb(33,43,66)
local mint=rgb(88,255,177)
local Scene={};local sectors={}
local space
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
local M={glow=function(...)record("glow")end}
local function chronicleAccent(...)end
`;
const testOff=String.raw`
assert(A.settlement.enabled==false and A.systems.outlands==nil)
for _,id in ipairs({"nacre","thalas","rune"})do sector(A.systems[id])end
local n=#objects;local w=writes;local d=destroyed
local profile={system="nacre"}
for _,mode in ipairs({"dock","space","down","surface"})do updateStationProjection(profile,mode,{level=3,district="logistics"})end
assert(#objects==n and writes==w and destroyed==d and stationProjection==nil)
local counts={}
for k,v in pairs(calls)do table.insert(counts,k..":"..v)end;table.sort(counts)
return table.concat(counts,",").."; allocated "..n
`;
const testOn=String.raw`
assert(A.settlement.enabled and A.systems.outlands)
local f=sector(A.systems.outlands)
assert(f==sectors.outlands)
local counts,lines={},{}
local function export(id,m,at)
 for _,p in ipairs(m:GetChildren())do if p:IsA("BasePart") then
  assert(p.Anchored and not p.CanQuery and not p.CanTouch and not p.CanCollide and not p.CastShadow)
  local function t(v)return table.concat({v.X,v.Y,v.Z},"\t")end
  local c=p.CFrame;local co=p.Color
  table.insert(lines,table.concat({id,p.ClassName,p.Shape,p.Material,(co.R*255)..","..(co.G*255)..","..(co.B*255),p.Transparency,p.Reflectance,t(p.Size),t(c.Position-at),t(c.RightVector),t(c.up),t(c.back)},"\t"))
 end end
end
local districts=0
for i,row in ipairs(A.settlement.districts)do
 local m=assert(f:FindFirstChild("SettlementDistrict_"..row.model))
 assert((m.WorldPivot.Position-row.pos).Magnitude==0)
 districts+=1;counts[i]=#m:GetChildren();export(i,m,row.pos)
end
assert(districts==3 and calls.planet==nil and calls.outposts==nil and calls.rim==nil and calls.trade==nil)
local profile={system="outlands"}
local n=#objects
updateStationProjection(profile,"space",{level=0});assert(#objects==n and stationProjection==nil)
updateStationProjection(profile,"space",{level=2,district="unknown"});assert(#objects==n)
local function owned(tier,mode,id)
 updateStationProjection(profile,mode,{level=tier,district=id})
 local m=assert(stationProjection)
 local row=A.settlement.districtById[id]
 assert(m.Parent==(mode=="dock" and workspace or f))
 local p=m.WorldPivot.Position
 assert((p-(mode=="dock" and V(14,5,15) or row.previewPos)).Magnitude<1e-8)
 local count=0;local label
 for _,part in ipairs(m:GetChildren())do
  if part:IsA("BasePart") then
   assert(part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery and not part.CastShadow and part.LocalTransparencyModifier==.30)
   count+=1
   local board=part:FindFirstChild("OwnStationProjection")
   if board then assert(board.AlwaysOnTop==false and board.MaxDistance==(mode=="dock" and 80 or 1400));label=board:GetChildren()[1] end
  end
 end
 assert(label and string.find(label.Text,"L"..tier,1,true))
 return m,count
end
local stationCounts={}
for tier=1,3 do
 local m,c=owned(tier,"space","logistics");stationCounts[tier]=c
 export(3+tier,m,A.settlement.districtById.logistics.previewPos)
 local k,q=#objects,writes;local again=owned(tier,"space","logistics");assert(m==again and #objects==k and writes==q)
end
assert(stationCounts[1]<stationCounts[2] and stationCounts[2]<stationCounts[3])
local prior=stationProjection
local miniature,c=owned(3,"dock","logistics");assert(prior.Parent==nil and prior.destroyed and miniature~=prior and c==stationCounts[3])
export(7,miniature,V(14,5,15))
local q,n2=writes,#objects;assert(owned(3,"dock","logistics")==miniature and writes==q and #objects==n2)
local research=owned(2,"dock","research");assert(miniature.Parent==nil and miniature.destroyed)
profile.system="nacre";updateStationProjection(profile,"dock",{level=2,district="research"});assert(stationProjection==nil and research.Parent==nil and research.destroyed)
profile.system="outlands";local m=owned(1,"space","engineering");updateStationProjection(profile,"down",{level=1,district="engineering"});assert(not stationProjection and m.destroyed)
local m=owned(1,"space","engineering");A.settlement.enabled=false;updateStationProjection(profile,"space",{level=1,district="engineering"});assert(not stationProjection and m.destroyed)
return {report="PASS 3 distinct public district models, exact source centers; parts "..table.concat(counts,"/").."; own L1/L2/L3 parts "..table.concat(stationCounts,"/").."; correct scope/anchor/mini scale/label/inert flags; no stable writes, invalid/off/leave/destroy cleanup, at most one model",geom=table.concat(lines,"\n")}
`;
const constructor=(enabled,scene,tests,helper=true)=>{
 const flag=/enabled=(true|false),id="outlands"/;if(!flag.test(chart))throw Error('missing outlands flag');const atlas=chart.replace(flag,'enabled='+enabled+',id="outlands"');
 const wrapper=helper?piece(scene,'local stationProjection,stationProjectionKey','local personal='):String.raw`local stationProjection
local function updateStationProjection()end
`;
 return shim+'\nlocal Detail=(function()\n'+detail+'\nend)()\nlocal A=(function()\n'+atlas+'\nend)()\nlocal rocks=(function()\n'+read(base+'/src/Shared/DebrisField.lua').replace(/^local A=require[^\n]+\n/m,'')+'\nend)()\nlocal PortHubGeometry=(function()\n'+hub+'\nend)()\nPortHubGeometry.enabled=false -- isolate the original settlement dispatch fixture\n'+setup+piece(scene,'local function sector(sys)','function Scene.build()')+wrapper+tests;
};
const vm=await LuauState.createAsync();for(const n of ['Scene.lua','Pilot.client.lua'])vm.loadstring(read(base+'/src/Client/'+n),n,true);
const offExpected='Civil:7,gateway:4,glow:6,outposts:1,planet:2,rim:1,stone:96,trade:1; allocated 148';
const b=(await vm.loadstring(constructor(false,source,testOff),'feature-off',true)()).join('\n');
if(b!==offExpected)throw Error('feature off dispatch differs: '+b);
console.log('PASS feature off same First Flight sector dispatch: '+b);
const on=(await vm.loadstring(constructor(true,source,testOn),'feature-on',true)())[0];console.log(on.get('report'));console.log('Scene/Pilot compile PASS.');vm.destroy();
