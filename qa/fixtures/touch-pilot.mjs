import {createRequire} from 'node:module';import {readFileSync} from 'node:fs';import {resolve,dirname,join} from 'node:path';import {fileURLToPath,pathToFileURL} from 'node:url';import {strict as assert} from 'node:assert';
const base=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..'));const pilot=process.argv[3]||join(base,'src/Client/Pilot.client.lua');
const require=createRequire(join(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=f=>readFileSync(f,'utf8').replace(/\r\n/g,'\n');
const shim=read(join(base,'qa/fixtures/flight-shim.lua')).split('local Random=')[0];
let body=read(join(base,'qa/fixtures/controls.lua'));body=body.slice(0,body.indexOf('sync()\nassert(graphics.raid'));
body=body.replace('local input={InputBegan','local input={TouchEnabled=true,KeyboardEnabled=false,InputBegan');
body=body.replace('function panel.build(_,fn) panel.toggle=fn end','function panel.build(send,fn,stop) panel.send=send panel.toggle=fn panel.stop=stop end');
body=body.replace('local function client()','local now=0 local os=table.clone(os) os.clock=function() return now end\nlocal function client()');
body=body.replace('--PILOT--',()=>read(pilot));
body+=String.raw`
sync();draw();assert(panel.stop,"no touch stop callback")
local finger={UserInputType="Touch",Delta={X=18,Y=-12}}
local guest={UserInputType="Touch",Delta={X=100,Y=100}}
input.InputBegan.fn(finger,false) input.InputBegan.fn(guest,false)
input.InputChanged.fn(guest) input.InputChanged.fn(finger) draw()
assert(sent.control[2]>0 and sent.control[3]>0 and sent.control[2]<2,"single scene swipe did not steer")
assert(input.MouseBehavior=="Default" and input.MouseIconEnabled,"touch locked cursor")
input.InputEnded.fn(finger) draw() assert(sent.control[2]==0 and sent.control[3]==0)
input.InputBegan.fn(finger,true) input.InputChanged.fn(finger) draw() assert(sent.control[2]==0,"GUI-consumed touch steered")
input.InputEnded.fn(finger)
panel.stop() draw() assert(sent.control[5]==true,"touch stop did not send ordinary brake")
now=1 draw() assert(not sent.control[5],"brake stuck after bound")
panel.stop() draw() assert(sent.control[5]) panel.send("nav",2) draw() assert(not sent.control[5],"new explicit course canceled by stale brake")
panel.stop() draw() assert(sent.control[5]) panel.map=true draw() freed() assert(not sent.control[5],"modal retained brake")
panel.map=false draw() assert(not sent.control[5])
input.InputBegan.fn(finger,false) input.InputChanged.fn(finger)
bar.IsFocused=true bar.changed.fn() draw() freed()
bar.IsFocused=false input.InputChanged.fn(finger) draw() assert(sent.control[2]==0 and sent.control[3]==0,"stale swipe after chat focus")
return "PASS actual Pilot touch: scene swipe only, no mouse lock, one finger, bounded brake, explicit nav/overlay/chat release, no stuck input"
`;
const vm=await LuauState.createAsync();const out=(await vm.loadstring(shim+body,'touch-pilot',true)()).join(' ');vm.destroy();assert(out.startsWith('PASS'));console.log(out);
