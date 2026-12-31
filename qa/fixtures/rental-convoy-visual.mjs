import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';import {resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';
const base=resolve(process.argv[2]??resolve(dirname(fileURLToPath(import.meta.url)),'../..'));const require=createRequire(resolve(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const visual=resolve(process.argv[3]??base);const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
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
  if k=="GetChildren" then return function()return data.children end
  elseif k=="GetDescendants" then return function()local all={};local function add(obj)for _,ch in ipairs(obj:GetChildren())do table.insert(all,ch);add(ch)end end;add(o);return all end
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



const pilot=read(visual+'/src/Client/Pilot.client.lua'),ui=read(visual+'/src/Client/UI.lua'),detail=read(base+'/src/Client/Detail.lua'),models=read(base+'/src/Client/Models.lua').replace(/^local Detail=require[^\n]+\n/,'');
const piece=(s,a,b)=>{const start=s.indexOf(a),end=s.indexOf(b,start);if(start<0||end<0)throw Error(a+' missing');return s.slice(start,end)};
const flags=piece(pilot,'local function convoyRole(e)','local function vessel(');if(flags!==piece(ui,'local function convoyRole(e)','local function contactRole('))throw Error('Pilot and UI role checks differ');
const setup=String.raw`
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local A={settlement={enabled=true,tycoon=true,tycoonRental=false,rentalEscortsReady=false},modules={{key="hp",step=24}},enemies={},ships={}}
local snap,mode;local player={UserId=42};local others={}
local Civil={place=function()error("unexpected courier")end};local RaidDetail={}
local function fittings(key,id)return {}end
local function contact(id,escort,pos)
 return {id=id,name="ignored sample",ship=escort and 2 or 4,hull=escort and 2 or 4,mode="space",freight=true,rental=true,escort=escort,visualOnly=true,parentId=escort and "freight:1" or nil,pos=pos,dir=V(1,0,0)}
end
`;
const tests=String.raw`
mode="space";snap={p={system="nacre"},pos=V(0,0,0)}
local f=contact("freight:1",false,V(350,0,0));local l=contact("freight:1:escort:1",true,V(340,0,34));local r=contact("freight:1:escort:2",true,V(340,0,-34))
local contacts={f,l,r};local n=#objects;sync(contacts);assert(next(others)==nil and #objects==n)
A.settlement.tycoonRental=true;A.settlement.rentalEscortsReady=true
sync(contacts);local freight=assert(others[f.id]);local left=assert(others[l.id]);local right=assert(others[r.id]);assert(freight.model.Name=="RentalFreight" and left.model.Name=="RentalEscort" and right.model.Name=="RentalEscort")
assert(#freight.parts==43 and #left.parts==33 and #right.parts==33 and freight.id==4 and left.id==2 and right.id==2)
for _,obj in pairs(others)do assert(obj.glow==nil and obj.damage==nil and obj.convoy and obj.fit==0);for _,part in ipairs(obj.parts)do assert(part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery and not part.CastShadow)end end
local n,w=#objects,writes;sync(contacts);assert(others[f.id]==freight and others[l.id]==left and #objects==n and w==writes)
visibility(freight,.1,2850);assert(freight.alpha==0);visibility(freight,1,1000);assert(freight.alpha==1)
-- invalid parent, wrong hull, missing flags and non-space contacts do not become player or hostile models.
local bad=contact("freight:1:escort:3",true,V(300,0,0));local bad2=contact("freight:2",false,V(300,0,0));bad2.visualOnly=false
sync({f,l,r,bad,bad2});assert(next(others) and others[bad.id]==nil and others[bad2.id]==nil and #objects==n)
-- Fit must remain fixed even if sent accidentally, and distance follows ordinary envelope.
f.fit=44444;sync(contacts);assert(others[f.id]==freight);r.pos=V(3300,0,0);sync(contacts);assert(right.model.destroyed and others[r.id]==nil)
sync({});assert(next(others)==nil and freight.model.destroyed and left.model.destroyed)
mode="dock";sync(contacts);assert(next(others)==nil)
return "PASS actual existing bare hulls 43/33/33 parts, neutral matte livery, no combat glow or damage, exact flags/mode/distance, stable reuse and cleanup"
`;
const vm=await LuauState.createAsync();for(const [n,s] of [['Pilot',pilot],['UI',ui]])vm.loadstring(s,n,true);
const code=shim+'\nlocal Detail=(function()\n'+detail+'\nend)()\nlocal M=(function()\n'+models+'\nend)()\n'+setup+piece(pilot,'local bossVisual=','local function apply(')+tests;console.log((await vm.loadstring(code,'convoy model actual geometry',true)()).join('\n'));
const head=String.raw`
local ice,red,ink,bold,center,blue="ice","red","ink","bold","center","blue"
local function off(x,y)return {X=x,Y=y}end
local function point(x,y,z)return setmetatable({x=x,y=y,z=z},{__sub=function(a,b)return point(a.x-b.x,a.y-b.y,a.z-b.z)end,__index=function(o,k)if k=="Magnitude" then return math.sqrt(o.x*o.x+o.y*o.y+o.z*o.z) end end})end
local function scene()
 local markers,dots,dotRoles={},{},{}
 local flight={};local hud={radar={},aim={},focus={},range={}};local A={range=1000,ships={{rockets=0}},enemies={},settlement={enabled=true,tycoon=true,tycoonRental=false,rentalEscortsReady=false}}
 local Players={LocalPlayer={UserId=99}};local scale={Scale=1};local guiCount=0;local shapeWrites=0
 local function instance()
  guiCount+=1;local data={Destroy=function(self) self.destroyed=true end}
  return setmetatable({},{__index=data,__newindex=function(_,k,v)data[k]=v;if k=="Size" or k=="Rotation" then shapeWrites+=1 end end})
 end
 local function box(parent,x,y,w,h,color,alpha)local f=instance();f.Parent=parent;f.Position=off(x,y);f.Size=off(w,h);f.BackgroundColor3=color;f.BackgroundTransparency=alpha;return f end
 local function label(parent,x,y,w,h,txt,fs,color,weight,align)local l=instance();l.Text=txt;l.Position=off(x,y);l.Size=off(w,h);return l end
 local Instance={new=function()return instance()end}
 local cam={WorldToViewportPoint=function(_,p)if p.y>500 then return {X=1800,Y=300,Z=20}end;return {X=580,Y=330,Z=20} end}
 local function shape(m) if not m or not m.icon then return "" end;return m.icon.Size.X..":"..m.icon.Size.Y..":"..m.icon.Rotation end
`;

const uiTail=String.raw`
local function snapshot(target,pvpTarget,mode)return {mode=mode or "space",p={ship=1},pos=point(0,0,0),target=target,pvpTarget=pvpTarget,lock=0,track=false}end
local function convoy(id,escort,dist,parent)return {id=id,ship=escort and 2 or 4,hull=escort and 2 or 4,mode="space",freight=true,rental=true,visualOnly=true,escort=escort,parentId=parent,pos=point(dist,0,0)}end
local f=convoy("freight:1",false,300);local l=convoy("freight:1:escort:1",true,310,"freight:1");local r=convoy("freight:1:escort:2",true,320,"freight:1")
local rows={f,l,r};draw(snapshot(),rows);assert(next(markers)==nil and next(dots)==nil)
A.settlement.tycoonRental=true;A.settlement.rentalEscortsReady=true
draw(snapshot(),rows);assert(markers[f.id].name.Text:find("Фрахт",1,true) and not markers[f.id].name.Text:find("Игрок",1,true));assert(markers[l.id].name.Text:find("Эскорт 1",1,true) and markers[r.id].name.Text:find("Эскорт 2",1,true))
assert(markers[f.id].stroke.Color==ice and markers[l.id].stroke.Color==blue and not hud.aim.Visible)
local roleF=shape(markers[f.id]);local roleE=shape(markers[l.id]);assert(roleF~=roleE and roleF~="12:12:0" and roleE~="12:12:0")
local before,w=guiCount,shapeWrites;draw(snapshot(),rows);assert(guiCount==before and shapeWrites==w)
-- A stale targeting identifier may not turn a friendly escort into an aim lock.
draw(snapshot(nil,l.id),rows);assert(not hud.aim.Visible and markers[l.id].stroke.Color==blue)
local old=markers[l.id].f;local dot=dots[l.id];draw(snapshot(),{f,r});assert(markers[l.id]==nil and dots[l.id]==nil and old.destroyed and dot.destroyed)
-- Unique trip IDs are disposed, not retained as hidden gui instances.
for i=2,25 do local c=convoy("freight:"..i,false,300);draw(snapshot(),{c});local n=0;for _ in pairs(convoyMarks)do n+=1 end;assert(n==1);n=0;for _ in pairs(markers)do n+=1 end;assert(n==1)end
draw(snapshot(),{});assert(next(convoyMarks)==nil and next(markers)==nil and next(dots)==nil)
local malformed=convoy("freight:3:escort:3",true,300,"freight:3");draw(snapshot(),{malformed});assert(next(markers)==nil)
draw(snapshot(),{f,l,r});pruneConvoyMarks(true);assert(next(markers)==nil and next(dots)==nil and next(convoyMarks)==nil)
return "PASS neutral cargo/escort labels, 2 distinct non-player shapes, no aim/red PvP even stale target, stable role writes, removed/25 trips no retained marker, flags invalid ignored"
end
return scene()
`;
const uiCode=head+piece(ui,'-- Existing contact information gets a non-colour cue','function UI.render(cam,contacts)')+'\nlocal function draw(s,contacts)\n local w,h=1160,660\n for _,m in pairs(markers)do m.f.Visible=false end;for _,d in pairs(dots)do d.Visible=false end\n local function blip(id,pos,color,role)\n if not dots[id] then dots[id]=box(hud.radar,0,0,6,6,color) end\n local dx,dy=contactDot(id,dots[id],role);dots[id].Position=off(71+dx,71+dy);dots[id].BackgroundColor3=color;dots[id].Visible=true\n end\n'+piece(ui,'    for _,e in ipairs(contacts) do\n        local dist=(e.pos-s.pos).Magnitude','\nend\nreturn UI')+'\nend\n'+uiTail;
console.log((await vm.loadstring(uiCode,'convoy contact presentation',true)()).join('\n'));vm.destroy();
