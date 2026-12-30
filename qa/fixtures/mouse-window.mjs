import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const old=read(base+'/src/Client/Pilot.client.lua'),next=read(current+'/src/Client/Pilot.client.lua');
const piece=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));
const control=s=>piece(s,'local function release()','Input.WindowFocusReleased');
const mouse=s=>piece(s,'Input.InputEnded:Connect','local function held');
const render=s=>piece(s,'    local active=not queued','    local blend=1-math.exp');
const axis=piece(read(base+'/src/Server/World.lua'),'local function axis(n)','function World:input');
// A combined release intentionally contains independently tested Q/scan hunks.
if(process.argv.includes('--only-mouse-patch') && old.replace(render(old),'')!==next.replace(render(next),''))throw Error('outside input render block');
const shim=String.raw`
local events,keys,packets={}, {}, {}
local Enum={KeyCode=setmetatable({},{__index=function(_,k)return k end}),MouseBehavior={Default="Default",LockCenter="LockCenter",LockCurrentPosition="LockCurrentPosition"},UserInputType={MouseMovement="MouseMovement",MouseButton1="MouseButton1",MouseButton2="MouseButton2"}}
local key=Enum.KeyCode
local Input={GetFocusedTextBox=function()return nil end,IsKeyDown=function(_,k)return keys[k]==true end}
for _,k in ipairs({"InputChanged","InputEnded"})do Input[k]={Connect=function(_,fn)events[k]=fn end}end
local mapOpen=false
local UI={steering=function()end,isMap=function()return mapOpen end}
local Chat={FindFirstChildOfClass=function()return nil end};local Gui={MenuIsOpen=false}
local mx,my=0,0;local drag,firing=false,false;local helm,unfocused=false,false
local mode="space";local queued;local elapsed=0
local function send(cmd,p)assert(cmd=="input");table.insert(packets,p)end
local function held(k)return Input:IsKeyDown(k) and 1 or 0 end
local toggleSteering
`;
const tail=String.raw`
local function reset(steering)
 mode="space";queued=nil;mapOpen=false;unfocused=false;Gui.MenuIsOpen=false;elapsed=0;mx,my=0,0;drag=not steering;helm=steering;firing=false;keys={};packets={}
end
local function step(dt,dx,dy)
 events.InputChanged({UserInputType="MouseMovement",Delta={X=dx or 0,Y=-(dy or 0)}})
 renderStep(dt)
end
local out={}
for _,fps in ipairs({24,30,60,120,144,240})do
 reset(false)
 for i=1,fps do step(1/fps,240/fps,120/fps)end
 local avgX,avgY=0,0
 for _,p in ipairs(packets)do avgX+=p[2];avgY+=p[3]end
 out[fps.."_count"]=#packets;out[fps.."_x"]=avgX/#packets;out[fps.."_y"]=avgY/#packets
end
reset(false)
keys.W=true;keys.D=true;keys.Up=true;keys.LeftShift=true;keys.X=true;keys.B=true
for i=1,3 do step(1/60,0,0)end
assert(#packets==1 and packets[1][1]==1 and packets[1][2]==1 and packets[1][3]==1 and packets[1][4]==0 and packets[1][5] and packets[1][6] and packets[1][7])
reset(true)
step(.5,120,60)
out.longX=packets[1][2];out.longY=packets[1][3]
reset(true)
step(.5,3000,-3000)
assert(axis(packets[1][2])==1 and axis(packets[1][3])==-1)
-- No mouse capture -> motion ignored.
reset(false);drag=false
step(.08,100,100)
assert(#packets==1 and packets[1][2]==0 and packets[1][3]==0)
-- RMB release clears accumulated movement before sending a later packet.
reset(false);step(.01,100,100);events.InputEnded({UserInputType="MouseButton2"});step(.05,100,100)
assert(#packets==1 and packets[1][2]==0 and packets[1][3]==0 and not drag)
-- C capture toggling clears accumulated motion and sends neutral controls.
reset(true);step(.01,100,100);toggleSteering();step(.05,100,100)
assert(#packets==2 and #packets[1]==0 and packets[2][2]==0 and packets[2][3]==0 and not helm)
-- Dock, map and queued warp always release capture; no stale mouse packet.
reset(true);step(.01,100,100);mode="dock";step(.05,100,100);assert(#packets==0 and not helm and mx==0 and my==0)
reset(true);step(.01,100,100);mapOpen=true;step(.05,100,100);assert(#packets==1 and #packets[1]==0 and not helm and mx==0 and my==0)
reset(false);step(.01,100,100);queued={};step(.05,100,100);assert(#packets==1 and #packets[1]==0 and not drag and mx==0 and my==0)
return out
`;
const fixture=s=>shim+axis+control(s)+mouse(s)+'\nlocal function renderStep(dt)\n'+render(s)+'\nend\n'+tail;
const vm=await LuauState.createAsync();vm.loadstring(next,'Pilot.client.lua',true);let a=(await vm.loadstring(fixture(old),'before',true)())[0],b=(await vm.loadstring(fixture(next),'after',true)())[0];let summary=[];
for(let fps of [24,30,60,120,144,240]){const n=String(fps);if(a.get(n+'_count')!==b.get(n+'_count'))throw Error('cadence '+fps);if(Math.abs(b.get(n+'_x')-.5)>1e-8||Math.abs(b.get(n+'_y')-.25)>1e-8)throw Error('scale '+fps);summary.push(n+' fps sample: '+a.get(n+'_x').toFixed(4)+' -> '+b.get(n+'_x').toFixed(4)+' yaw, '+b.get(n+'_count')+' packets unchanged');}
if(a.get('60_x')!==b.get('60_x')||a.get('60_y')!==b.get('60_y')||Math.abs(b.get('longX')-.5)>1e-8||Math.abs(b.get('longY')-.25)>1e-8)throw Error('baseline/gap');
const report='PASS exact Pilot input blocks: constant simulated mouse velocity, '+summary.join('; ')+'. 500ms gap remains .50 yaw/.25 pitch; existing server clamp ±1, keyboard values/flags, no capture/RMB release/toggle/dock/map/warp cleanup all exact. Pilot compile PASS.';
console.log(report);vm.destroy();
