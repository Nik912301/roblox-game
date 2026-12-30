import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const old=read(base+'/src/Client/Pilot.client.lua'),next=read(current+'/src/Client/Pilot.client.lua'),scene=read(base+'/src/Client/Scene.lua');
const piece=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));
const apply=s=>piece(s,'local function apply','remote.OnClientEvent');
if(process.argv.includes('--only-surface-patch')&&old.replace(apply(old),'')!==next.replace(apply(next),''))throw Error('outside apply');
const shim=String.raw`
local workspace={};local Scene={};local Light={}
local function rgb(...)return {...}end
local fogNear,fogFar=15500,52000
local updates,created,ships,signals,notes,releaseCalls,syncCalls=0,0,0,0,0,0,0
local function folder()
 local data={};return setmetatable({},{__index=data,__newindex=function(_,k,v)if k=="Parent" and data.Parent~=v then updates+=1 end;data[k]=v end})
end
local skybox,ground,space=folder(),folder(),nil
space=skybox
local sectors,caldera={}
local function sector(sys)local f=folder();created+=1;sectors[sys.id]=f;return f end
local function buildCaldera()caldera=folder();created+=1 end
local function retintNebula()end;local function retintHaven()end
local A={systems={nacre={id="nacre"},thalas={id="thalas"},rune={id="rune"}}}
A.stats=function()return {hp=78}end
local function fittings()return {}end
local function sync()syncCalls+=1 end;local function release()releaseCalls+=1 end
local M={ship=function(parent)
 ships+=1
 local s={Parent=parent};function s:Destroy()self.Parent=nil end
 return s,{}
end,damage=function()end,damageVisible=function()end}
local Fx={state=function()end};local UI={update=function()end}
local os={clock=function()return 0 end};local print=function()end
local snap,contacts,mode,systemId,pose,ship,shipId,shipMax,shipDamage,levelKey
Scene.signals=function()signals+=1 end;Scene.ward=function()end;Scene.effects=function()end
`;
const test=String.raw`
local function state(sys,mode)
 return {p={system=sys,ship=1,beacons=0},fit=0,mode=mode,pos={Y=mode=="surface" or mode=="down" and 24000 or 0},hp=mode=="down" and 0 or 78}
end
local snapshots={}
local function step(name,sys,m)
 local n,q,p=created,updates,ships
 apply(state(sys,m),{}, {})
 table.insert(snapshots,{name=name,ground=ground.Parent==workspace,caldera=caldera and caldera.Parent==workspace or false,orbit=skybox.Parent==workspace,visible=ship.Parent==workspace,created=created-n,updates=updates-q,ships=ships-p})
end
step("Frost surface","nacre","surface")
step("Frost death","nacre","down")
step("Frost down repeat","nacre","down")
step("Frost recovery","nacre","dock")
step("Space","nacre","space")
step("Space death","nacre","down")
step("Space recovery","nacre","dock")
step("Amber surface","rune","surface")
step("Amber death","rune","down")
step("Amber down repeat","rune","down")
step("Amber recovery","rune","dock")
step("Amber surface again","rune","surface")
step("Amber death again","rune","down")
step("System changes while down","thalas","down")
step("New system dock","thalas","dock")
step("Frost surface revisit","nacre","surface")
step("Frost orbit actual departure","nacre","space")
return {rows=snapshots,created=created,ships=ships,signals=signals}
`;
const fixture=s=>shim+piece(scene,'local sceneId,sceneSurface','local personal=')+apply(s)+test;
const vm=await LuauState.createAsync();vm.loadstring(next,'Pilot.client.lua',true);let a=(await vm.loadstring(fixture(old),'before',true)())[0],b=(await vm.loadstring(fixture(next),'after',true)())[0];
const x=a.get('rows'),y=b.get('rows');const rows=[];
for(let i=1;i<=17;i++){let p=x.get(i),q=y.get(i);if([2,3,9,10,13].includes(i)){if(p.get('orbit')!==true||q.get('orbit')!==false||q.get('visible')!==false||q.get('created')!==0||q.get('updates')!==0||q.get('ships')!==0)throw Error('down death '+i);if((i<=3?q.get('ground'):q.get('caldera'))!==true)throw Error('surface detached '+i)}else{for(let k of ['ground','caldera','orbit','visible','created','ships'])if(p.get(k)!==q.get(k))throw Error('unrelated '+i+' '+k)}rows.push(q.get('name')+': surface='+q.get('ground')+'/'+q.get('caldera')+', orbit='+q.get('orbit')+', visible='+q.get('visible')+', created='+q.get('created')+', attach ops='+q.get('updates'));}
for(let k of ['created','ships','signals'])if(a.get(k)!==b.get(k))throw Error(k);
const report='PASS 17 actual Pilot.apply + Scene.setLocation transitions. Frost/Amber down holds landscape, no attach/detach ops/objects, ship remains hidden; repeats stable; recovery/dock/space death/system changes and actual departure exact. Scene/ship allocation and signals unchanged. Pilot compile PASS.\n'+rows.join('\n');console.log(report);vm.destroy();
