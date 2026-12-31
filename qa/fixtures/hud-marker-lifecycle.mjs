import {createRequire} from 'node:module'
import {pathToFileURL,fileURLToPath} from 'node:url'
import {execFileSync} from 'node:child_process'
import {readFileSync as read} from 'node:fs'
import {resolve,join} from 'node:path'
import {strict as assert} from 'node:assert'
import {createHash} from 'node:crypto'
const [baseArg,patchArg]=process.argv.slice(2)
if(!baseArg||!patchArg)throw Error('usage: node hud-marker-lifecycle.mjs base-root candidate-UI.lua')
const base=resolve(baseArg),patch=resolve(patchArg)
const require=createRequire(join(base,'qa/package.json'))
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')))
const str=p=>read(p,'utf8').replace(/\r\n/g,'\n')
const shim=str(join(base,'qa/fixtures/flight-shim.lua')).split('local Random=')[0]+String.raw`
local function point2(x,y)
 return setmetatable({X=x,Y=y},{
  __index=function(a,k)
   if k=="Magnitude" then return math.sqrt(a.X*a.X+a.Y*a.Y) end
   if k=="Unit" then local m=math.sqrt(a.X*a.X+a.Y*a.Y);return point2(a.X/m,a.Y/m) end
  end,
  __div=function(a,b)return point2(a.X/b,a.Y/b)end,
  __mul=function(a,b)return point2(a.X*b,a.Y*b)end
 })
end
local Vector2={new=point2}
local V=Vector3.new
local created,destroyed,resetWrites=0,0,0
local live={}
local function object(class,parent)
 created+=1
 local data={ClassName=class,Visible=true,Transparency=0,BackgroundTransparency=0,children={}}
 local o
 local function set(k,val)
  if k=="Parent" then
   if data.Parent==val then return end
   if data.Parent then local a=data.Parent.children;local i=table.find(a,o);if i then table.remove(a,i)end end
   if val then table.insert(val.children,o)end
  end
  if k=="Visible" and val==false then resetWrites+=1 end
  data[k]=val
 end
 local function destroy()
  if data.destroyed then return end
  while #data.children>0 do data.children[#data.children]:Destroy() end
  data.destroyed=true;destroyed+=1;live[o]=nil
  set("Parent",nil)
 end
 o=setmetatable({},{__index=function(_,k)
    if k=="Destroy" then return destroy end
    return data[k]
 end,__newindex=function(_,k,v)set(k,v)end})
 live[o]=true;o.Parent=parent
 return o
end
local Instance={new=function(class)return object(class)end}
local function off(x,y)return {X=x,Y=y}end
local ice,red,ink,amber,blue,bold,center="ice","red","ink","amber","blue","bold","center"
local function box(parent,x,y,w,h,color,alpha)
 local f=object("Frame",parent);f.Position=off(x,y);f.Size=off(w,h);f.BackgroundColor3=color;f.BackgroundTransparency=alpha or 0
 return f
end
local function label(parent,x,y,w,h,text,size,color)
 local l=object("TextLabel",parent);l.Position=off(x,y);l.Size=off(w,h);l.Text=text;l.TextColor3=color;l.TextTransparency=0
 return l
end
local function count(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
local markers,dots,dotRoles={},{},{}
local flight,root=object("Flight"),object("Root")
local hud={radar=object("Radar"),aim={},focus={},range={}}
local UI={};local scale={Scale=1};local lastView,snap,objectSelection
local object=nil -- chart's selected object, unrelated to mock object constructor
local selected=1
local Players={LocalPlayer={UserId=42}}
local system={id="cinderReach",sites={{id="port",name="Порт",pos=V(0,0,500)}},courses={}}
local A={range=770,raid={enabled=true,system="cinderReach"},rareEvents={},ships={{rockets=0}},enemies={}}
A.neutralNext=function()end;A.archiveNext=function()end
local neutralTracking=false
local function activeStationCourse()end
local function productionPoint()end
local function productionState()end
local function stationCourseTitle()end
local function inRaid(s)return A.raid.enabled and s.p.system==A.raid.system and s.raid~=nil end
local function lengthText(d)return math.floor(d).." м"end
local function validObject()return true end
local cam={ViewportSize=off(1160,660)}
function cam:WorldToViewportPoint(p)
 if p.Y>400 then return {X=1800,Y=330,Z=20}end
 return {X=580+p.X/10,Y=330+p.Y/10,Z=20}
end
`
const tests=String.raw`
local patched=PATCHED
local trace={}
local function make(id,x,y,mode,kind)
 return {id=id,name=tostring(id),pos=V(x,y or 0,0),mode=mode or "space",
  ship=kind~="npc" and 1 or nil,courier=kind=="courier" or nil,state="Контакт",hp=70,armor=0,shield=10}
end
local function packet(event,n,first,far)
 local raid={}
 for i=1,4 do raid[i]={id=event..":"..i,index=i,pos=V(250+i*12,0,0)}end
 snap={mode="space",p={system="cinderReach",ship=1},pos=V(0,0,0),dir=V(0,0,-1),
  pvpTarget="p-5",lock=0,raid={optIn=true,markers=raid}}
 hud.aim.Visible=false
 local list={make("p-5",500),make("p42",300),make(1,600,0,"space","npc"),make("service1",1000,0,"space","courier")}
 for i=1,n do list[#list+1]=make("p"..tostring(first+i),far and 2400 or (320+i*9)) end
 return list
end
local function v2(v)return v and v.X..","..v.Y or "-"end
local function visibleState()
 local out={}
 if not flight.Visible then return "hidden" end
 for id,m in pairs(markers)do if m.f.Visible then
  table.insert(out,"M:"..tostring(id)..":"..m.name.Text..":"..v2(m.f.Position)..":"..v2(m.icon.Size)..":"..m.icon.Rotation..":"..tostring(m.stroke.Color)..":"..tostring(m.stroke.Transparency)..":"..tostring(m.name.TextTransparency))
 end end
 for id,d in pairs(dots)do if d.Visible then
  table.insert(out,"D:"..tostring(id)..":"..v2(d.Position)..":"..v2(d.Size)..":"..tostring(d.Rotation)..":"..tostring(d.BackgroundColor3)..":"..tostring(d.BackgroundTransparency))
 end end
 table.sort(out)
 return table.concat(out,"|")..":aim:"..tostring(hud.aim.Visible)..":"..tostring(hud.focus.Text)..":"..tostring(hud.range.Text)
end
local function record()
 table.insert(trace,visibleState())
end
local list=packet("first",32,1000,false);UI.render(cam,list);record()
assert(markers.port and dots.port and markers["p-5"] and dots["p-5"] and not markers.p42 and not dots.p42)
assert(markers["p-5"].stroke.Color==red and markers["p-5"].stroke.Transparency==0)
local port,dotPort,stable=markers.port,dots.port,markers["p-5"]
local made=created;for i=1,144 do UI.render(cam,list)end
assert(created==made and markers.port==port and dots.port==dotPort and markers["p-5"]==stable,"stable packet recreation")
record()
-- Keep whole packet membership (not just visible). A live remote player
-- moves outside 2km and then returns, with same radar/HUD instances.
local beforeMark,beforeDot=markers.p1001,dots.p1001
list=packet("first",32,1000,true);UI.render(cam,list);record()
assert(markers.p1001==beforeMark and dots.p1001==beforeDot and not beforeMark.f.Visible and not beforeDot.Visible)
list=packet("first",32,1000,false);UI.render(cam,list);record()
assert(markers.p1001==beforeMark and dots.p1001==beforeDot)
-- 24 full crowds, each new IDs and a fresh event. Fixed chart/NPC identity
-- stays unchanged. All normal visible output must remain identical.
local peak=0
for i=1,24 do
 list=packet("cycle"..i,32,2000+i*100,false)
 UI.render(cam,list);record()
 peak=math.max(peak,count(live))
 assert(markers.port==port and dots.port==dotPort and markers["p-5"]==stable)
 if patched then
  assert(count(markers)<=40 and count(dots)<=41 and count(dotRoles)<=41)
  assert(beforeMark.f.destroyed and beforeDot.destroyed and not markers.p1001)
  assert(not markers["raidLoot:first:1"] and not dots["raidLoot:first:1"] and not dotRoles["raidLoot:first:1"])
 end
end
local beforeReset=resetWrites;UI.render(cam,list);local frameResets=resetWrites-beforeReset
local resident=count(live)
-- Contact removed while hidden/docked/transitioning must not retain
-- historical objects. Current fixed site caches are preserved.
flight.Visible=false;list=packet("gone",0,9000,false);snap.mode="dock";snap.raid.optIn=false;snap.raid.markers={}
UI.render(cam,list)
if patched then assert(count(markers)<=3 and count(dots)<=4 and not dotRoles["raidLoot:cycle24:1"]) end
assert(markers.port==port and dots.port==dotPort)
flight.Visible=true;list=packet("after",32,1000,false);UI.render(cam,list);record()
assert(markers.p1001 and markers.p1001.f.Visible and dots.p1001.Visible)
if patched then assert(markers.p1001~=beforeMark and dots.p1001~=beforeDot) end
-- A genuinely new passive offscreen contact used to briefly display the
-- default frame at origin. New marker starts hidden; selected target still
-- appears at edge under the same authoritative active/offscreen rule.
list[#list+1]=make("p777777",500,600)
UI.render(cam,list)
local fresh=assert(markers.p777777);assert(fresh.f.Visible~=patched)
-- Existing active marker must remain visible even offscreen.
snap.pvpTarget="p777777";UI.render(cam,list);assert(fresh.f.Visible and fresh.stroke.Transparency==0)
record()
snap.pvpTarget=nil;UI.render(cam,list);assert(not fresh.f.Visible)
record()
-- Remove and reappear offscreen: old cached hidden marker and new hidden
-- marker must both respect projection, while radar remains authorized.
list=packet("after",32,1000,false);UI.render(cam,list)
list[#list+1]=make("p777777",500,600);UI.render(cam,list)
assert(not markers.p777777.f.Visible and dots.p777777.Visible)
record()
if patched then assert(count(markers)<=41 and count(dotRoles)<=42 and destroyed>0) end
return table.concat(trace,"\n"),created,destroyed,resident,peak,frameResets,count(markers),count(dots),count(dotRoles)
`
async function run(path,patched){
 const source=str(path)
 const start=source.indexOf('local contactShapes='),end=source.lastIndexOf('return UI')
 assert(start>=0&&end>start,'missing actual UI render tail')
 const vm=await LuauState.createAsync()
 try{
  const code=shim+'\n'+source.slice(start,end)+'\n'+tests.replace('PATCHED',String(patched))
  return await vm.loadstring(code,patched?'patched HUD':'baseline HUD',true)()
 }finally{vm.destroy()}
}
const mode=process.argv[4]
if(mode==='old'||mode==='new'){
 console.log(JSON.stringify(await run(mode==='old'?join(base,'src/Client/UI.lua'):patch,mode==='new')))
 process.exit(0)
}
const pass=mode=>JSON.parse(execFileSync(process.execPath,[fileURLToPath(import.meta.url),base,patch,mode],{encoding:'utf8',maxBuffer:4*1024*1024}))
const a=pass('old'),b=pass('new')
assert.equal(a[0],b[0],'visible route/contact shape, labels, fade, active target, or authorized radar changed')
assert(a[3]>b[3]*20&&a[5]>b[5]*20,'expected long-session memory and reset loop reduction')
console.log('PASS identical visible state trace sha256 '+createHash('sha256').update(a[0]).digest('hex')+'; explicit first-offscreen flash corrected')
console.log('before/after created,destroyed,resident after churn,peak live,one-frame hide writes,marker count,dot count,dotRoles',a.slice(1).join(','),'->',b.slice(1).join(','))
