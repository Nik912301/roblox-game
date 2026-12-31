import {createRequire} from 'node:module';
import {pathToFileURL,fileURLToPath} from 'node:url';
import {join,dirname,resolve} from 'node:path';
import {readFileSync} from 'node:fs';
import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..'));
const uiFile=process.argv[3]||join(root,'src/Client/UI.lua'),pilotFile=process.argv[4]||join(root,'src/Client/Pilot.client.lua');
const read=f=>readFileSync(f,'utf8').replace(/\r\n/g,'\n');
const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'.local/qa'),join(root,'../../.local/qa'),join(root,'../../../.local/qa')]})));
const shim=read(join(root,'qa/fixtures/gui.lua'));
const end=shim.indexOf('for _,size in ipairs(');
let source=shim.slice(0,end).replace('SYSTEM_ID','nacre').replace('assert(next(buttons))','-- walking without door intentionally has no button');
for(const [tag,file] of Object.entries({POSTALCAMERA:'tests/PostalCamera.lua',ATLAS:'src/Shared/Atlas.lua',CHAPTER:'src/Shared/Chapter.lua',UI:'src/Client/UI.lua'})){
 let value=read(tag==='UI'?uiFile:join(root,file));if(tag==='CHAPTER')value=value.replace(/^local A=require\([^\n]+\)\n/,'');assert.equal(source.split('--'+tag+'--').length,2);source=source.replace('--'+tag+'--',()=>value);
}
source=source.replace('local UI=(function()', 'local nativeTypeof=typeof\nlocal function typeof(v) return type(v)=="table" and v.X~=nil and v.Z~=nil and "Vector3" or nativeTypeof(v) end\nlocal UI=(function()')
source=source.replace('--TREE_MODULES--',()=>['UpgradeTree','SettlementRules','UpgradeIcons'].map(name=>'game.ReplicatedStorage.Perigee.'+name+'=(function()\n'+read(join(root,'src',name==='UpgradeIcons'?'Client':'Shared',name+'.lua'))+'\nend)()').join('\n'));
source+=`
for _,size in ipairs({{640,360},{1455,805}}) do
 X,Y=unpack(size) root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0) camera.ViewportSize=vec(X,Y)
 left,top,right,bottom=0,58,0,58 window.Enabled=false bar.Enabled=false
 profile.system="nacre" s.mode="dock" s.station=nil s.seq+=1 UI.update(s) UI.render(camera,{})
 profile.system=A.settlement.system profile.sail=true profile.chapter2.done.C03=true
 s.mode="dock" s.dir=Vector3.new(0,0,-1) s.vel=Vector3.zero s.safe=true
 s.station={level=1,eligible=true,district=A.settlement.districts[1].id,walk={canEnter=true,phase="none"}}
 A.settlement.enabled=true A.settlement.walk=true
 s.station.tycoon={active=false,enabled=false,stock=0,capacity=2,work=0,manualPhase="empty",fabricationCost=25,salePrice=150,cycleSeconds=6}
 s.seq+=1 UI.update(s)
 local dockEntry=assert(verify()["На свою базу  /  F"],"missing main dock entry")
 assert(verify()["Вылет / Enter"],"missing secondary flight action")
 dockEntry() assert(issued=="stationWalkEnter" and index==1) issued=nil
 s.station.walk.canEnter=false UI.update(s)
 assert(not verify()["На свою базу  /  F"],"revoked entry button persisted")
 dockEntry() assert(not issued and not UI.enterStationWalk(),"stale button admitted")
 s.station.walk.canEnter=true UI.update(s)
 assert(verify()["На свою базу  /  F"],"new grant did not redraw dock")
 verify()["Фабрика"]()
 assert(verify()["На свою базу  /  F"],"factory page missing entry")
 UI.enterStationWalk() assert(issued=="stationWalkEnter" and index==1) issued=nil
 s.mode="space" UI.update(s)
 s.seq+=1 A.settlement.enabled=true A.settlement.walk=false
 UI.update(s)
 assert(not verify()["На станцию"] and not issued)
 A.settlement.walk=true
 UI.update(s)
 local entry=assert(verify()["На станцию"])
 s.station.walk.canEnter=false entry() assert(not issued,"stale button admitted")
 s.station.walk.canEnter=true entry() assert(issued=="stationWalkEnter" and index==1)
 issued=nil
 s.mode="walk" s.station.walk={phase="loading",canExit=true}
 UI.update(s) UI.render(camera,{})
 local exit=assert(verify()["Отменить переход • F"])
 assert(not verify()["На станцию"] and not UI.isMap())
 UI.ward() UI.toggleMap()
 assert(not UI.isMap())
 exit() assert(issued=="stationWalkExit" and index==1) issued=nil
 s.station.walk={phase="active",active=true,nearDoor=false,canExit=false}
 UI.update(s)
 assert(not verify()["Вернуться на корабль • F"])
 exit() UI.exitStationWalk() assert(not issued,"stale/remote door")
 s.station.walk.nearDoor=true s.station.walk.canExit=true
 UI.update(s)
 assert(verify()["Вернуться на корабль • F"] and not verify()["Управление • Tab"])
 local view={id="hangar",title="Личный ангар",eye=Vector3.new(-28,13,-20),target=Vector3.new(12,3,-5)}
 s.station.walk.views={view}
 UI.update(s)
 assert(verify()["Управление • Tab"] and not UI.stationWalkView())
 verify()["Управление • Tab"]()
 assert(issued=="stationWalkReview" and index==1) issued=nil
 UI.exitStationWalk() assert(not issued,"read-only view cannot interact")
 assert(UI.stationWalkView()==view and verify()["Личный ангар"] and verify()["От первого лица • Tab"] and not issued)
 -- A second room exists only in this synthetic authorized snapshot.
 local other={id="room2",title="Комната 2",eye=Vector3.new(12,9,15),target=Vector3.new(3,3,2)}
 s.station.walk.views={view,other}
 UI.update(s)
 verify()["Комната 2"]() assert(UI.stationWalkView()==other and not issued)
 s.station.walk.views={view,other}
 for i=3,7 do table.insert(s.station.walk.views,{id="room"..i,title="Комната "..i,eye=Vector3.new(i,9,15),target=Vector3.new(i,3,2)}) end
 UI.update(s)
 for i=2,7 do assert(verify()["Комната "..i],"missing granted tab "..i) end
 verify()["Комната 7"]() assert(UI.stationWalkView()==s.station.walk.views[7])
 UI.exitStationWalk() assert(not issued,"seventh view must remain read-only")
 s.station.walk.views={view} UI.update(s)
 assert(UI.stationWalkView()==view and not verify()["Комната 2"] and not verify()["Комната 7"])
 verify()["От первого лица • Tab"]() assert(issued=="stationWalkReview" and index==2)
 issued=nil assert(not UI.stationWalkView() and not issued)
 -- Check the walking modal against the real node generator and real buttons.
 local R=game.ReplicatedStorage.Perigee
 local function findNode(item,name)
    if not item.Visible then return end
    if item.Name==name then return item end
    for _,child in ipairs(item.children) do local found=findNode(child,name);if found then return found end end
 end
 local function factoryState()
    local t=R.UpgradeTree.build(A,R.SettlementRules,s)
    assert(t.valid)
    for _,b in ipairs(t.branches) do
        if b.id=="workshop" then
            assert(b.nodes[1].title=="Грузовой причал" and b.nodes[2].requires[1]==b.nodes[1].id)
            return b.nodes[2].state
        end
    end
 end
 profile.credits=23200 profile.completed["settlement:level:1"]=true
 profile.seen.lab=true profile.seen.jade=true
 profile.settlementDistrict="logistics" s.station.tycoon={stock=0,active=false,batches=0}
 assert(factoryState()=="available","eligible owner needs workshop")
 profile.settlementDistrict=A.settlement.districts[2].id
 assert(factoryState()=="locked","wrong district")
 profile.settlementDistrict="logistics" s.station.tycoon.active=true
 assert(factoryState()=="completed","committed factory missing")
 s.station.tycoon.active=false
 UI.workshopTree() assert(issued=="stationWalkReview" and index==1 and UI.isUpgradeGraph()) issued=nil
 UI.update(s) UI.render(camera,{})
 assert(findNode(root,"GraphNode:workshop:line") and findNode(root,"GraphNode:workshop:logistics"))
 assert(not issued)
 UI.workshopTree() assert(issued=="stationWalkReview" and index==2 and not UI.isUpgradeGraph()) issued=nil
 s.station.walk.nearDoor=false s.station.walk.canExit=false
 s.station.walk.revision=9 s.station.walk.nearFactory=true
 s.station.tycoon={stock=0,active=false,batches=0}
 UI.update(s)
 assert(verify()["Цех + партия  •  F"])
 UI.exitStationWalk() assert(issued=="stationWalkOrder" and index==9) issued=nil
 s.station.walk.nearFactory=false s.station.walk.nearConsole=true s.station.walk.free=8 s.station.walk.amount=2
 s.station.tycoon.stock=2 UI.update(s)
 assert(verify()["Загрузить 8 т  •  F"])
 UI.exitStationWalk() assert(issued=="stationWalkLoad" and index==9) issued=nil
 s.station.walk.nearConsole=false s.station.walk.nearDoor=true s.station.walk.canExit=true
 s.station.tycoon=nil
 s.station.walk.views={} UI.update(s)
 assert(not verify()["Управление • Tab"])
 UI.exitStationWalk() assert(issued=="stationWalkExit" and index==1) issued=nil
 s.mode="dock" s.station.walk={phase="none",canEnter=true}
 s.seq+=1 UI.update(s)
 assert(verify()["На свою базу  /  F"] and not issued,"reentry after direct dock return")
 s.mode="space" s.station.walk={phase="none",canEnter=false}
 s.seq+=1 UI.update(s)
 assert(not verify()["Вернуться на корабль • F"] and verify()["M   Карта"])
 UI.exitStationWalk() assert(not issued)
end
return "PASS main base UI actual source: authorized dock entry, factory button, live grants/revocation, space legacy, physical interaction, read-only overview, return to dock (640 and 1455)"
`;
let vm=await LuauState.createAsync();
let uiOut; try { vm.loadstring(read(uiFile),'UI-syntax',true); const fn=vm.loadstring(source,'walk-ui',true);uiOut=(await fn()).join(' '); } catch(e) { const n=Number(String(e).match(/:(\d+):/)?.[1]); console.log(source.split('\n').slice(n-3,n+2));throw e; }
console.log(uiOut);assert(uiOut.startsWith('PASS '));
const pilot=read(pilotFile);vm.loadstring(pilot,'Pilot-syntax',true);
const begin=pilot.indexOf('local nativeControls,nativeDisabled,nativeLoading'),finish=pilot.indexOf('UI.build(send',begin);
assert(begin>=0&&finish>begin);
const renderStart=pilot.indexOf('    if mode=="walk" then',pilot.indexOf('Run:BindToRenderStep'));
const renderEnd=pilot.indexOf('    walkElapsed=0\n    cam.CameraType=Enum.CameraType.Scriptable',renderStart);
assert(renderStart>=0&&renderEnd>renderStart);
let core=`
local A={settlement={walk=true}}
local mode="walk"
local controls={Enable=function(self) self.enabled=true end,Disable=function(self) self.enabled=false end}
local module={GetControls=function() return controls end}
local scripts={WaitForChild=function() return module end}
local player={CameraMode="Prior",CameraMinZoomDistance=2,CameraMaxZoomDistance=100,WaitForChild=function() return scripts end}
local Input={MouseBehavior="Default",MouseIconEnabled=true}
local Enum={CameraMode={Classic="Classic",LockFirstPerson="Locked"},CameraType={Custom="Custom",Scriptable="Scriptable"},MouseBehavior={Default="Default"}}
local function typeof(v) return type(v)=="table" and v.X~=nil and "Vector3" or type(v) end
local CFrame={lookAt=function(eye,target) return {Position=eye,Target=target,LookVector={X=0,Z=-1},RightVector={X=1,Z=0}} end,new=function(target) return {Position=target} end}
local vecMeta={}
function vecMeta.__sub(a,b) return {Magnitude=math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)} end
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z},vecMeta) end
local viewed
local snap
local function suppressHeld() end
local UI={stationWalkView=function() return viewed end,render=function() end,isUpgradeGraph=function() return false end,isActivity=function() return false end}
local function require(m) return m end
local task={spawn=function(f) f() end}
local commands={}
local function send(cmd,arg) table.insert(commands,{cmd,arg}) end
`+pilot.slice(begin,finish)+`
local s={mode="walk",station={walk={phase="loading",canExit=true}}}
snap=s
local character={Parent=true}
local humanoid={Parent=character,Health=100}
local body={Parent=character,Position=vec(187,5,104)}
function character:FindFirstChildOfClass() return humanoid end
function character:FindFirstChild() return body end
player.Character=character
local cam={CameraType="Scriptable",CFrame={LookVector={X=0,Z=-1},RightVector={X=1,Z=0},Position={}}}
local key={W="W",S="S",D="D",A="A",LeftShift="LeftShift"}
local pressed={W=true,D=true}
local function held(k) return pressed[k] and 1 or 0 end
local focus=false
local function blocked() return focus end
local queued=nil
local now=0
local os={clock=function() return now end}
local receivedAt=0
local walkElapsed=0
local Fx={frame=function() end}
local Scene={nebula=function() end,walkLighting=function() end}
local systemId="outlands"
local function frame(dt)
`+pilot.slice(renderStart,renderEnd)+`
end
frame(.05) assert(not controls.enabled and cam.CameraType=="Scriptable" and #commands==0 and player.CameraMode=="Prior" and player.CameraMinZoomDistance==2 and player.CameraMaxZoomDistance==100)
local entryLook=vec(187,3,15)
s.station.walk={phase="active",active=true,entryLook=entryLook}
frame(.05) assert(cam.CFrame.Target==entryLook,"R2 entry camera must face authorized aisle")
assert(cam.CameraType=="Custom" and cam.CameraSubject==humanoid and player.CameraMode=="Classic" and player.CameraMinZoomDistance==.5 and player.CameraMaxZoomDistance==55)
local axes=commands[#commands][2] assert(math.abs(axes[1]-.70710678)<.00001 and math.abs(axes[2]+.70710678)<.00001)
assert(axes[3]==false)
pressed.LeftShift=true;frame(.05);assert(commands[#commands][2][3]==true)
pressed.LeftShift=false;frame(.05);assert(commands[#commands][2][3]==false)
local original=cam.CFrame
-- Native CameraModule owns current zoom/frame, the walking render must not reset it.
local zoomed={LookVector=original.LookVector,RightVector=original.RightVector,Position={X=5,Y=8,Z=28}}
cam.CFrame=zoomed frame(.05) assert(cam.CFrame==zoomed and player.CameraMaxZoomDistance==55)
viewed={eye={X=-28,Y=13,Z=-20},target={X=12,Y=3,Z=-5}}
frame(.05)
assert(cam.CameraType=="Scriptable" and player.CameraMode=="Classic" and cam.CFrame.Position==viewed.eye and cam.CFrame.Target==viewed.target)
assert(commands[#commands][2][1]==0 and commands[#commands][2][2]==0)
local prior=#commands frame(.05) assert(#commands==prior)
viewed=nil frame(.05) assert(cam.CameraType=="Custom" and cam.CFrame==zoomed and player.CameraMode=="Classic" and player.CameraMaxZoomDistance==55 and #commands==prior+1,"native walk camera not restored after review")
focus=true frame(.05) assert(commands[#commands][2][1]==0 and commands[#commands][2][2]==0)
local before=#commands frame(.05) assert(#commands==before)
focus=false frame(.05) assert(#commands==before+1)
now=1.1 frame(.05) assert(commands[#commands][2][1]==0)
now=0 frame(.05)
humanoid.Health=0 frame(.05) assert(cam.CameraType=="Scriptable" and commands[#commands][2][1]==0 and player.CameraMode=="Prior" and player.CameraMinZoomDistance==2 and player.CameraMaxZoomDistance==100)
humanoid.Health=100 player.Character=nil frame(.05) assert(cam.CameraType=="Scriptable")
player.Character=character frame(.05) assert(cam.CameraSubject==humanoid and cam.CFrame.Target==entryLook and player.CameraMinZoomDistance==.5 and player.CameraMaxZoomDistance==55)
A.settlement.walk=false frame(.05) assert(cam.CameraType=="Scriptable" and commands[#commands][2][1]==0)
nativeWalk(false) restoreWalkCamera() assert(controls.enabled and player.CameraMode=="Prior" and player.CameraMinZoomDistance==2 and player.CameraMaxZoomDistance==100)
return "PASS Pilot actual walking camera/render branch: R2 authorized entryLook, native Classic .5-55, review restores native frame, fixed camera/zero axes on management, death/respawn prior mode/zoom restored"
`;
const out=(await vm.loadstring(core,'walk-pilot-lifecycle',true)()).join(' ');
console.log(out);assert(out.startsWith('PASS '));
