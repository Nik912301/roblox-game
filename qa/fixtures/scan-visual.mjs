import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const pilot=read(current+'/src/Client/Pilot.client.lua'),fx=read(base+'/src/Client/Fx.lua');
const select=pilot.slice(pilot.indexOf('local function scanProgress'),pilot.indexOf('local elapsed,helmBlend'));
const sweep=fx.slice(fx.indexOf('local sweep\n'),fx.indexOf('return Fx',fx.indexOf('local sweep\n')));
if(!pilot.includes('Fx.scan(ship,scanProgress(snap,visibleShip==ship,queued~=nil,os.clock()-receivedAt))'))throw Error('wrong entry');
const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
local Fx={}
local Color3={fromRGB=Vector3.new}
local Enum={Material={Neon="Neon"}}
local created,removed,live,maxLive=0,0,0,0
local objects={}
local Instance={new=function(class)
 local o={ClassName=class}
 created+=1;live+=1;maxLive=math.max(live,maxLive)
 function o:Destroy()if self.destroyed then return end;self.destroyed=true;self.Parent=nil;removed+=1;live-=1 end
 table.insert(objects,o);return o
end}
local function model(x)return {GetPivot=function()return CFrame.new(x,0,0)end}end
local ship=model(100);local alt=model(200)
`;
const test=String.raw`
 local function frame(state,p,own,queued,age,vessel)
  if own==nil then own=true end
  local a=scanProgress(state,own,queued or false,age or 0)
  assert(a==p,"progress mismatch: "..tostring(a).." vs "..tostring(p))
  Fx.scan(vessel or ship,a)
  if p==nil then assert(live==0 and sweep==nil) else
   assert(live==1 and sweep and not sweep.destroyed and sweep.Parent==(vessel or ship))
   assert(sweep.CanCollide==false and sweep.CanTouch==false and sweep.CanQuery==false and sweep.CastShadow==false)
   assert(math.abs(sweep.CFrame.Position.Z-(4-p*11))<1e-8)
   assert(math.abs(sweep.Transparency-(1-.75*math.sin(math.pi*p)))<1e-8)
  end
 end
 frame({mode="space"},nil)
 frame({mode="space",rareStage="scan",rareProgress=0},0)
 local ref=sweep
 frame({mode="space",rareStage="scan",rareProgress=.6},.6)
 assert(sweep==ref)
 frame({mode="space",rareStage="scan",rareProgress=1},nil)
 frame({mode="space",rareStage="return",rareProgress=.6},nil)
 frame({mode="space",archiveProgress=0},0)
 ref=sweep
 frame({mode="space",archiveProgress=.7},.7)
 assert(sweep==ref)
 frame({mode="space",archiveProgress=.7},nil,true,false,1.01)
 frame({mode="space",archiveProgress=.8},.8,true,false,.2)
 frame({mode="space",archiveProgress=.8},nil,true,true,.2)
 frame({mode="space",archiveProgress=1},nil)
 frame({mode="space",research=.2},.2)
 local old=sweep
 frame({mode="space",research=.2},.2,true,false,0,alt)
 assert(old.destroyed and sweep~=old)
 frame({mode="dock",research=.2},nil,true,false,0,alt)
 frame({mode="space",research=.2},.2)
 frame({mode="space",research=.2},nil,false,false,0)
 frame({mode="surface",scan=.5},.5)
 frame({mode="surface",scan=1},nil)
 frame({mode="surface",rareStage="scan",rareProgress=.3,archiveProgress=.4},nil)
 frame({mode="space",rareStage="scan",rareProgress=-.1},nil)
 frame({mode="space",rareStage="scan",rareProgress=0/0},nil)
 frame({mode="space",archiveProgress="unknown"},nil)
 frame({mode="space",research=.4},.4)
 frame({mode="down",research=.4},nil)
 frame({mode="space",archiveProgress=.2},.2)
 frame({mode="space"},nil)
 assert(created==removed and maxLive==1)
 return "PASS 25 frames: rare and archive start/active/finish, stale (>1s)/warp/dock/down/preview/nil and invalid values clean up; normal research/surface preserved; fits replace previous sweep, never >1 alive; "..created.." created / "..removed.." destroyed, same positions/transparency and inert flags."
`;
const vm=await LuauState.createAsync();vm.loadstring(pilot,'Pilot.client.lua',true);let result=(await vm.loadstring(shim+select+sweep+test,'scan-sweep-fixture',true)()).join('\n');console.log(result);vm.destroy();
