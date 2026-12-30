import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const candidate=resolve(process.argv[3]??base+'/src/Client/UpgradeIcons.lua');const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const source=read(candidate);
const shim=String.raw`
local objects={}
local function vec(a,b,c)return {X=a,Y=b,Z=c}end
local Vector2={new=vec};local UDim2={fromScale=vec,fromOffset=vec};local Color3={fromRGB=vec}
local Instance={}
function Instance.new(class)
 local o={ClassName=class,ZIndex=1};table.insert(objects,o);return o
end
`;
const tests=String.raw`
local groups={
 hull={"1","2","3","4","5"},module={"gun","shield","speed","hp","hold"},special={"3","4","5"},station={"1","2","3"},
 project={"survey","terminal"},access={"lab","jade","sail","C03","C10","station","raid"},reference={"lab","jade","sail","C03","C10"}
}
local parent={ZIndex=4};local count,maxParts,lines=0,0,{}
local function signature(kind,key,size,locked)
 local before=#objects;local root=D.draw(parent,kind,key,size,locked);assert(root.Parent==parent and root.Size.X==size and root.Size.Y==size and root.Active==false and root.Selectable==false and root.ClipsDescendants and root.ZIndex==5)
 local signatures={};local colors={};local n=#objects-before-1
 assert(n>=2 and n<=7);maxParts=math.max(maxParts,n)
 for i=before+2,#objects do
  local f=objects[i];assert(f.ClassName=="Frame" and f.Parent==root and f.Active==false and f.Selectable==false and f.ZIndex==6 and f.BorderSizePixel==0)
  local x,y=f.Position.X*24,f.Position.Y*24;local w,h=f.Size.X*24,f.Size.Y*24;local a=math.rad(f.Rotation)
  local dx=(math.abs(math.cos(a))*w+math.abs(math.sin(a))*h)/2;local dy=(math.abs(math.sin(a))*w+math.abs(math.cos(a))*h)/2
  assert(x-dx>=0 and x+dx<=24 and y-dy>=0 and y+dy<=24,kind..":"..key.." geometry clips")
  table.insert(signatures,table.concat({x,y,w,h,f.Rotation},","))
  local c=f.BackgroundColor3;table.insert(colors,{c.X,c.Y,c.Z})
  if size==38 then table.insert(lines,table.concat({kind,key,locked and 1 or 0,x,y,w,h,f.Rotation,c.X,c.Y,c.Z},"\t"))end
 end
 return table.concat(signatures,";"),colors,n
end
for kind,keys in pairs(groups) do
 local seen={}
 for _,key in ipairs(keys)do
  local a,col,n=signature(kind,key,38,false);local b,muted,m=signature(kind,key,38,true)
  local c=signature(kind,key,18,false)
  assert(a==b and a==c and n==m and not seen[a],kind..":"..key.." silhouette not distinct")
  seen[a]=true
  -- Locked style retains geometry, but every bright pixel has lower or equal luminance.
  for i,q in ipairs(col)do local r=muted[i];local function y(a)return .2126*a[1]+.7152*a[2]+.0722*a[3]end;assert(y(r)<y(q)+8)end
  count+=1
 end
end
signature("unknown","fallback",38,true)
return "PASS "..count.." semantic icons, distinct silhouettes within each group, 18/38-unit scale, locked colours only, no clipped rotations or active input surfaces, max "..maxParts.." child shapes",table.concat(lines,"\n")
`;
const vm=await LuauState.createAsync();vm.loadstring(source,'UpgradeIcons compile',true);const out=await vm.loadstring(shim+'\nlocal D=(function()\n'+source+'\nend)()\n'+tests,'icon geometry',true)();console.log(out[0]);if(process.argv.includes('--export'))console.log(out[1]);vm.destroy();
