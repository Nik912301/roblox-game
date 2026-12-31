import {createRequire} from 'node:module';
import {pathToFileURL} from 'node:url';
import {join,resolve} from 'node:path';
import {readFileSync} from 'node:fs';
import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]),draft=resolve(process.argv[3]),catalog=resolve(process.argv[4]);
const read=f=>readFileSync(f,'utf8').replace(/\r\n/g,'\n');
const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'../../.local/qa')]})));
const vm=await LuauState.createAsync();
const sourceFiles=['UI.lua','Pilot.client.lua','ActivityUI.lua'];
for(const name of sourceFiles){vm.loadstring(read(join(draft,'src/Client',name)),name,true);console.log('compile',name)}
const shim=read(join(root,'qa/fixtures/gui.lua'));
let source=shim.slice(0,shim.indexOf('for _,size in ipairs(')).replace('SYSTEM_ID','nacre');
source=source.replace('function methods:GetChildren()', 'function methods:GetPropertyChangedSignal() return {Connect=function() end} end\nfunction methods:GetChildren()');
source=source.replace('class=class,children={},Scale=1', 'class=class,children={},AbsoluteSize=vec(0,0),CanvasPosition=vec(0,0),Scale=1');
for(const [tag,file] of Object.entries({POSTALCAMERA:'tests/PostalCamera.lua',ATLAS:'src/Shared/Atlas.lua',CHAPTER:'src/Shared/Chapter.lua',UI:'src/Client/UI.lua'})){
 let value=read(tag==='UI'?join(draft,file):join(root,file));if(tag==='CHAPTER')value=value.replace(/^local A=require\([^\n]+\)\n/,'');source=source.replace('--'+tag+'--',()=>value)
}
source=source.replace('--TREE_MODULES--',()=>['UpgradeTree','SettlementRules','UpgradeIcons'].map(name=>'game.ReplicatedStorage.Perigee.'+name+'=(function()\n'+read(join(root,'src',name==='UpgradeIcons'?'Client':'Shared',name+'.lua'))+'\nend)()').join('\n')+
 '\ngame.ReplicatedStorage.Perigee.ActivityCatalog=(function()\n'+read(catalog)+'\nend)()\ngame.ReplicatedStorage.Perigee.ActivityUI=(function()\n'+read(join(draft,'src/Client/ActivityUI.lua'))+'\nend)()');
source+=`
local function find(node,name)
 if node.Name==name then return node end
 for _,c in ipairs(node.children) do local n=find(c,name) if n then return n end end
end
local function click(node,name)
 local n=assert(find(node,name),name)
 assert(n.Visible~=false,name.." hidden");n.Activated.fn()
end
local ar=gui.children[2].children[1]
local component=UI.activity
local focus=false
UI.activityFresh=function() return not focus end
UI.activityModal=function() end
UI.activityBrake=function() issued="stop" end
profile.job=A.jobIndex.ore profile.seen={} profile.sail=false
local function checkBounds(node,x,y,w,h,scroll)
 if not node.Visible then return end
 local p,z=node.Position,node.Size
 local nx=x+p[1]*w+p[2];local ny=y+p[3]*h+p[4];local nw=z and z[1]*w+z[2] or w;local nh=z and z[3]*h+z[4] or h
 if node.class=="TextButton" and not scroll then assert(nx>=0 and ny>=0 and nw>=22 and nh>=22 and nx+nw<=X+.1 and ny+nh<=Y+.1,node.Name.." bad bounds") end
 for _,c in ipairs(node.children) do checkBounds(c,nx,ny,nw,nh,scroll or node.class=="ScrollingFrame") end
end
for _,size in ipairs({{640,360},{1455,805},{390,844},{320,568}}) do
 X,Y=unpack(size);root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0);ar.AbsoluteSize=vec(X,Y);camera.ViewportSize=vec(X,Y)
 left,top,right,bottom=0,58,0,58;window.Enabled=false;bar.Enabled=false
 profile.system="nacre";profile.job=A.jobIndex.ore;profile.progress=0;profile.completed.ore=nil
 s.mode="dock";s.safe=true;s.speed=0;s.seq+=1;s.nav=nil;s.danger=false;s.pvp=false
 component.pinned=nil;component.explicit=false;component.tab="all";issued=nil
 UI.update(s)
 assert(component.pinned=="ore","active ore guidance")
 click(ar,"Journal");assert(UI.isMap() and UI.isActivity() and not coreChat)
 checkBounds(component.modal,0,0,X,Y,false)
 assert(#component.rows>0,"empty rows");assert(#component:filtered()>0,"empty filter "..component.tab);assert(find(ar,"Activities"),"no activity list");assert(#find(ar,"Activities").children>0,"no activity list children");click(ar,"Activity:ore");assert(component.selected=="ore")
 click(ar,"Track");assert(component.pinned==nil and not issued,"unpin sent action")
 click(ar,"Track");assert(component.pinned=="ore" and not issued,"pin sent action")
 click(ar,"Close");assert(not UI.isMap() and coreChat)
 focus=true;find(ar,"Action").Activated.fn();assert(not issued,"focused action")
 focus=false;click(ar,"Action");assert(issued=="launch","explicit launch")
 issued=nil;s.mode="space";s.seq+=1;s.pos=A.systems.nacre.byId.port.pos;s.speed=0
 UI.update(s);click(ar,"Action");assert(issued=="nav" and index==A.systems.nacre.byId.belt.index)
 issued=nil;s.nav="belt";UI.update(s);click(ar,"Action");assert(not issued,"wait opened section only")
 if UI.isMap() then UI.toggleMap() end
 s.nav=nil;s.pos=A.systems.nacre.byId.belt.pos;s.speed=0;s.mine=0;UI.update(s)
 click(ar,"Action");assert(issued=="use","explicit mine")
 issued=nil;profile.progress=A.jobs[A.jobIndex.ore].goal;UI.update(s);click(ar,"Action");assert(issued=="home")
 issued=nil;s.mode="dock";s.seq+=1;UI.update(s);click(ar,"Action");assert(issued=="job" and index==A.jobIndex.ore)
 issued=nil;profile.completed.ore=true;UI.update(s);assert(component.pinned==nil)
 click(ar,"Journal");click(ar,"Filterarchive");assert(find(ar,"Activity:ore"),"completed archive")
 click(ar,"Close");s.mode="down";s.seq+=1;UI.update(s);assert(not component.bar.Visible)
 assert(not UI.isActivity());find(ar,"Action").Activated.fn();assert(not issued,"stale down command")
 s.mode="dock";s.seq+=1;profile.completed.ore=nil;profile.progress=0;UI.update(s)
end
profile.system=A.settlement.system;profile.sail=true;profile.chapter2.done.C03=true;profile.settlementDistrict="logistics";profile.credits=23200
s.mode="dock";s.seq+=1;s.stationAvailable=true;s.stationPending=false
s.station={valid=true,level=1,district="logistics",walk={canEnter=true,phase="none"},tycoon={active=false,enabled=false,stock=0,capacity=2,work=0,manualPhase="empty",fabricationCost=25,salePrice=150,cycleSeconds=6}}
component.explicit=false;component.pinned=nil;issued=nil;UI.update(s)
assert(component.pinned=="station:manual","owned station default")
click(ar,"Action");assert(issued=="stationWalkEnter");issued=nil
s.station.walk.canEnter=false;UI.update(s);find(ar,"Action").Activated.fn();assert(not issued,"revoked grant")
if component.opened then component:close() end
s.mode="walk";s.seq+=1;s.station.walk={active=true,phase="active",nearFactory=true,revision=1,free=12};UI.update(s)
click(ar,"Action");assert(issued=="stationWalkOrder" and index==1);issued=nil
s.station.walk.remaining=3;UI.update(s);find(ar,"Action").Activated.fn();assert(issued~="stationWalkOrder","pending order duplicate");issued=nil
if UI.stationWalkView() then UI.toggleStationWalkView() end
s.station.walk={active=true,phase="active",nearConsole=true,revision=2,free=12,amount=1};s.station.tycoon.stock=1;UI.update(s)
click(ar,"Action");assert(issued=="stationWalkLoad" and index==2);issued=nil
s.station.walk={active=true,phase="active",canExit=true,nearDoor=true,revision=3};s.station.tycoon.stock=0;s.station.tycoon.manualPhase="reserved";s.station.tycoon.batches=1;UI.update(s)
click(ar,"Action");assert(issued=="stationWalkExit" and index==1);issued=nil
s.mode="dock";s.seq+=1;UI.update(s);assert(not issued,"walk exit auto launch")
component:update(s,false,true);assert(not component.bar.Visible,"ordinary toast overlaps B")
find(ar,"Action").Activated.fn();assert(not issued,"invisible B action")
UI.toggleActivity();assert(component.opened,"journal unavailable during toast")
component:update(s,false,true);assert(component.opened and not component.bar.Visible,"toast closed journal")
component:close();component:update(s,false,false);assert(component.bar.Visible,"B not restored after toast")
local function hasText(node,word)
 if node.Text and string.find(node.Text,word,1,true) and node.Visible~=false then return true end
 for _,c in ipairs(node.children or {}) do if hasText(c,word) then return true end end
 return false
end
s.mode="walk";s.seq+=1;s.station.tycoon.manualPhase="empty";s.station.tycoon.batches=0;s.station.tycoon.stock=0
s.station.walk={active=true,phase="active",revision=3,free=12,entitlements={factory=false,crew1=false},prices={factory=25,crew1=600}}
UI.update(s);assert(hasText(root,"Янтарная плита"),"missing factory access route")
assert(component.byId["station:manual"].action=="section")
assert(component.byId["station:crew1"].state=="available")
local q=s.station.walk;q.pad="factory";q.padRemaining=.4;UI.update(s)
assert(hasText(root,"Открытие цеха") and hasText(root,"0.4 с") and hasText(root,"25 кр."))
assert(component.byId["station:manual"].action=="section" and component.byId["station:manual"].state=="active")
UI.exitStationWalk();assert(not issued,"factory pad sent command")
q.padRemaining=nil;q.remaining=4.2;UI.update(s);assert(hasText(root,"Сборка") and hasText(root,"на плите"));UI.exitStationWalk();assert(not issued)
q.remaining=nil;q.pad="crew1";q.padRemaining=.3;UI.update(s)
assert(hasText(root,"Найм пилота") and hasText(root,"600 кр."));assert(component.byId["station:crew1"].state=="active")
q.padRemaining=nil;q.entitlements.crew1=true;q.prices.crew1=nil;q.crew={name="Пилот 01",id="pilot1"};UI.update(s)
assert(hasText(root,"корабль не назначен") and component.byId["station:crew1"].state=="done")
q.pad=nil;q.entitlements.factory=true;q.prices.factory=nil;q.nearFactory=true;UI.update(s)
assert(component.byId["station:manual"].action=="stationOrder");UI.exitStationWalk();assert(issued=="stationWalkOrder")
return "PASS R3 paid pad HUD/catalog, server dwell and order, no pad command, crew ownership unassigned, existing installed F order and earlier UI regressions"
`;
const result=await vm.loadstring(source,'activity-ui-b',true)();
console.log(result.join(' '));assert(result.join(' ').includes('PASS'));
vm.destroy();
