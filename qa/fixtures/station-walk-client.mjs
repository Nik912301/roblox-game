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
source=source.replace('--TREE_MODULES--',()=>['UpgradeTree','SettlementRules','UpgradeIcons'].map(name=>'game.ReplicatedStorage.Perigee.'+name+'=(function()\n'+read(join(root,'src',name==='UpgradeIcons'?'Client':'Shared',name+'.lua'))+'\nend)()').join('\n'));
source+=`
for _,size in ipairs({{640,360},{1455,805}}) do
 X,Y=unpack(size) root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0) camera.ViewportSize=vec(X,Y)
 left,top,right,bottom=0,58,0,58 window.Enabled=false bar.Enabled=false
 profile.system="nacre" s.mode="dock" s.station=nil s.seq+=1 UI.update(s) UI.render(camera,{})
 profile.system=A.settlement.system profile.sail=true profile.chapter2.done.C03=true
 s.mode="space" s.dir=Vector3.new(0,0,-1) s.vel=Vector3.zero s.safe=true s.station={level=1,eligible=true,district=A.settlement.districts[1].id,walk={canEnter=true,phase="none"}}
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
 assert(verify()["Вернуться на корабль • F"])
 UI.exitStationWalk() assert(issued=="stationWalkExit" and index==1) issued=nil
 s.mode="space" s.station.walk={phase="none",canEnter=false}
 s.seq+=1 UI.update(s)
 assert(not verify()["Вернуться на корабль • F"] and verify()["M   Карта"])
 UI.exitStationWalk() assert(not issued)
end
return "PASS walking UI actual source: flag-off, explicit entry/stale guard, loading/cancel, door, reboard (640 and 1455)"
`;
let vm=await LuauState.createAsync();
let uiOut; try { uiOut=(await vm.loadstring(source,'walk-ui',true)()).join(' '); } catch(e) { const n=Number(String(e).match(/:(\d+):/)?.[1]); console.log(source.split('\n').slice(n-3,n+2));throw e; }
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
local player={WaitForChild=function() return scripts end}
local function require(m) return m end
local task={spawn=function(f) f() end}
local commands={}
local function send(cmd,arg) table.insert(commands,{cmd,arg}) end
`+pilot.slice(begin,finish)+`
local s={mode="walk",station={walk={phase="loading",canExit=true}}}
local snap=s
local character={Parent=true}
local humanoid={Parent=character,Health=100}
local body={Parent=character}
function character:FindFirstChildOfClass() return humanoid end
function character:FindFirstChild() return body end
player.Character=character
local cam={CameraType="Scriptable",CFrame={LookVector={X=0,Z=-1},RightVector={X=1,Z=0},Position={}}}
local Enum={CameraType={Custom="Custom",Scriptable="Scriptable"}}
local key={W="W",S="S",D="D",A="A"}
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
local UI={render=function() end}
local Scene={nebula=function() end,walkLighting=function() end}
local systemId="outlands"
local function frame(dt)
`+pilot.slice(renderStart,renderEnd)+`
end
frame(.05) assert(not controls.enabled and cam.CameraType=="Scriptable" and #commands==0)
s.station.walk={phase="active",active=true}
frame(.05) assert(cam.CameraType=="Custom" and cam.CameraSubject==humanoid)
local axes=commands[#commands][2] assert(math.abs(axes[1]-.70710678)<.00001 and math.abs(axes[2]+.70710678)<.00001)
focus=true frame(.05) assert(commands[#commands][2][1]==0 and commands[#commands][2][2]==0)
local before=#commands frame(.05) assert(#commands==before)
focus=false frame(.05) assert(#commands==before+1)
now=1.1 frame(.05) assert(commands[#commands][2][1]==0)
now=0 frame(.05)
humanoid.Health=0 frame(.05) assert(cam.CameraType=="Scriptable" and commands[#commands][2][1]==0)
humanoid.Health=100 player.Character=nil frame(.05) assert(cam.CameraType=="Scriptable")
player.Character=character frame(.05) assert(cam.CameraSubject==humanoid)
A.settlement.walk=false frame(.05) assert(cam.CameraType=="Scriptable" and commands[#commands][2][1]==0)
nativeWalk(false) assert(controls.enabled)
return "PASS Pilot actual walking functions/render branch: native controls, authoritative phase+real humanoid, normalized axes, focus/lease age/death/no character/flag-off stops, reboard control restoration"
`;
const out=(await vm.loadstring(core,'walk-pilot-lifecycle',true)()).join(' ');
console.log(out);assert(out.startsWith('PASS '));
