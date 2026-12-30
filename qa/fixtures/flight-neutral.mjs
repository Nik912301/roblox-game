import {createRequire} from 'node:module';
import {pathToFileURL,fileURLToPath} from 'node:url';
import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));
const base=process.argv[2];if(!base)throw Error('Supply base release folder');
const current=fileURLToPath(new URL('../..',import.meta.url));
const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const old=read(base+'/src/Client/Pilot.client.lua'),next=read(current+'/src/Client/Pilot.client.lua');
const piece=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('missing source block '+a);return s.slice(i,j)};
const input=s=>piece(s,'local function release()','local function fittings');
const render=s=>piece(s,'    local active=not queued','    local blend=1-math.exp');
const world=piece(read(base+'/src/Server/World.lua'),'local function axis(n)','local function jump');
// Actual authority-side timeout and route/track cancellation, before simulation.
const flight=piece(read(base+'/src/Server/Flight.lua'),'function Flight.step','    local target=enemies[s.target]')+'end\n';
const shim=String.raw`
local events,keys,packets={}, {}, {}
local Enum={KeyCode=setmetatable({},{__index=function(_,k)return k end}),MouseBehavior={Default='Default',LockCenter='LockCenter',LockCurrentPosition='LockCurrentPosition'},UserInputType={MouseMovement='MouseMovement',MouseButton1='MouseButton1',MouseButton2='MouseButton2'}}
local key=Enum.KeyCode
local focusedText=false
local Input={GetFocusedTextBox=function() return focusedText and {} or nil end,IsKeyDown=function(_,k)return keys[k]==true end}
local function event(name)return {Connect=function(_,fn)events[name]=fn end}end
for _,k in ipairs({'WindowFocusReleased','WindowFocused','TextBoxFocused','InputBegan','InputEnded','InputChanged'})do Input[k]=event(k)end
local mapOpen=false
local UI={steering=function()end,isMap=function()return mapOpen end,toggleMap=function()mapOpen=not mapOpen end,toggleGuide=function()mapOpen=not mapOpen end,ward=function()mapOpen=not mapOpen end}
local chatBar={IsFocused=false,GetPropertyChangedSignal=function()return event('ChatFocus')end}
local Chat={FindFirstChildOfClass=function()return chatBar end}
local Gui={MenuIsOpen=false,MenuOpened=event('MenuOpened')}
local mx,my=0,0;local drag,firing=false,false;local helm,unfocused=false,false
local controlsActive=false
local mode='space';local snap={mode=mode};local queued;local elapsed=0
local World={time=0};local Flight={};local A={systems={nacre={}},power={{}}}
local state={mode='space',p={system='nacre'},input={}}
local function send(cmd,p)
 assert(cmd=='input')
 table.insert(packets,p)
 World:input(state,p)
end
local toggleSteering
`;
const tail=String.raw`
local function reset(nextMode)
 mode=nextMode or 'space';state={mode=mode,p={system='nacre'},input={}};snap={mode=mode};queued=nil;mapOpen=false;unfocused=false;Gui.MenuIsOpen=false;chatBar.IsFocused=false;focusedText=false;elapsed=0;mx,my=0,0;drag=false;helm=false;firing=false;controlsActive=false;keys={};packets={};World.time=0
end
local function step(dt)
 World.time+=dt
 renderStep(dt)
end
local function keyDown()
 keys.W=true;keys.D=true;keys.X=true;keys.LeftShift=true;keys.B=true
 step(.05)
 assert(#packets==1 and state.input.thrust==1 and state.input.yaw==1 and state.input.brake and state.input.boost and state.input.fire,'baseline keyboard packet')
end
local function neutral()
 return state.input.thrust==0 and state.input.yaw==0 and state.input.pitch==0 and state.input.brake==false and state.input.boost==false and state.input.fire==false
end
local function noSpam()
 local count=#packets; for _=1,5 do step(.016) end; assert(#packets==count,'neutral spam')
end
reset();keyDown()
-- This matches HUD map/jobs buttons: UI.toggleMap runs directly, no Pilot InputBegan.
UI.toggleMap();step(.016)
local immediate=(#packets==2 and #packets[2]==0 and neutral())
-- Authority preserves an existing route only if the stale steering was neutralized.
state.nav='port';state.track=true;Flight.step(state,.016,World.time,{})
local routePreserved=(state.nav=='port' and state.track==true)
local gap=World.time-state.input.time
local staleUntil=.55-gap
noSpam()
-- Closing the panel while releasing keys permits a new normal zero command.
keys={};UI.toggleMap();step(.05);assert(neutral(),'closing map must not replay old keyboard axes')
-- Explicit release events remain immediate and don't send a duplicate neutral at next frame.
reset();keyDown();events.InputBegan({KeyCode=key.M},false);assert(#packets==2 and #packets[2]==0 and neutral());step(.016);noSpam()
reset();keyDown();events.WindowFocusReleased();assert(#packets==2 and neutral());step(.016);noSpam();keys={};events.WindowFocused();step(.05);assert(neutral())
reset();keyDown();focusedText=true;events.TextBoxFocused();assert(#packets==2 and neutral());step(.016);noSpam()
reset();keyDown();Gui.MenuIsOpen=true;events.MenuOpened();assert(#packets==2 and neutral());step(.016);noSpam()
reset();keyDown();chatBar.IsFocused=true;events.ChatFocus();assert(#packets==2 and neutral());step(.016);noSpam()
-- Queued jump or a mode transition invokes the normal release before changing the view.
reset('surface');keyDown();release();queued={};step(.016);assert(#packets==2 and neutral());noSpam()
-- Mouse steering cleanup remains unchanged.
reset();drag=true;firing=true;mx,my=72,36;mapOpen=true;step(.016);assert(#packets==1 and #packets[1]==0 and not drag and not firing and mx==0 and my==0);noSpam()
return {immediate=immediate,routePreserved=routePreserved,staleUntil=staleUntil}
`;
const fixture=s=>shim+world+flight+input(s)+'\nlocal function renderStep(dt)\n'+render(s)+'\nend\n'+tail;
const vm=await LuauState.createAsync();vm.loadstring(next,'Pilot.client.lua',true);
const a=(await vm.loadstring(fixture(old),'before',true)())[0],b=(await vm.loadstring(fixture(next),'after',true)())[0];
if(a.get('immediate')!==false||a.get('routePreserved')!==false||Math.abs(a.get('staleUntil')-.534)>1e-8)throw Error('base defect not reproduced');
if(b.get('immediate')!==true||b.get('routePreserved')!==true)throw Error('HUD click failed immediate neutral or preserved route');
console.log('PASS: existing keyboard-only HUD click leaves stale thrust/yaw/brake/boost/fire for up to '+a.get('staleUntil').toFixed(3)+'s and cancels route; patch sends one neutral at next render (16ms), preserves route/track, no repeated neutral. Keyboard M, focus loss/gain, focused textbox, Roblox menu, chat focus, queued surface jump, mouse capture and release pass. Exact Pilot compile PASS.');vm.destroy();
