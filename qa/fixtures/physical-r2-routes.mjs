// Exact Tech-Atlas source, shared visual rows; no Studio or online session.
import {createRequire} from 'node:module';
import {pathToFileURL} from 'node:url';
import {join,resolve,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {readFileSync,readdirSync,existsSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..')), geometry=resolve(process.argv[3]||join(root,'src/Shared/PortHubGeometry.lua')), obstacles=resolve(process.argv[4]||join(root,'src/Server/Obstacles.lua'));
const draft=resolve(process.argv[5]||dirname(geometry)+'/../..');
const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'../../.local/qa')]})));
const places=readdirSync(root,{withFileTypes:true}).filter(x=>x.isFile()&&x.name.toLowerCase().endsWith('.rbxlx'));
assert.equal(places.length,1,'Expected one place in candidate root');
let shim=read(join(root,'qa/fixtures/flight-shim.lua')).replace('--STATION--',()=>execFileSync('python',['-B',join(root,'qa/fixtures/station.py'),join(root,places[0].name)],{encoding:'utf8',windowsHide:true}));
let modules='';
for(const name of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules',...(existsSync(join(root,'src/Shared/TycoonDeliveryRules.lua'))?['TycoonDeliveryRules']:[]),'Atlas','Chapter','DebrisField','Profile','PortHubGeometry','Obstacles','Collisions','Flight','StationProduction',...(existsSync(join(root,'src/Server/TycoonManual.lua'))?['TycoonManual']:[]),'Raid','Combat','World']){
 const dir=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry'].includes(name)?'Shared':'Server';
 const value=read(name==='PortHubGeometry'?geometry:name==='Obstacles'?obstacles:join(root,'src/'+dir+'/'+name+'.lua'));
 if(name==='Obstacles'){
   modules+='modules.PortHubGeometry.enabled=false\nlocal off=(function()\n'+value+'\nend)()\nfor _,id in ipairs({"nacre","thalas","rune","outlands"}) do for _,z in ipairs(off.forSystem(modules.Atlas.systems[id]).space) do assert(not z.id or not string.find(z.id,"portExterior:",1,true)) end end\nmodules.PortHubGeometry.enabled=true\n';
 }
 modules+='modules.'+name+'=(function()\n'+value+'\nend)()\n';
}
const body=`local A,W,P,O,G=modules.Atlas,modules.World,modules.Profile,modules.Obstacles,modules.PortHubGeometry
local routeCount,boxCount=0,0
for _,id in ipairs({'nacre','thalas','rune','outlands'}) do
 local sys=A.systems[id];local world=W.new(id);local zones=world.zones.space
 local byId={};for _,z in ipairs(zones) do if z.id then byId[z.id]=z end end
 assert(byId.port and byId.port.r==(id=='rune' and 300 or 206))
 for _,row in ipairs(G[id]) do
   local z=assert(byId[row.dock and 'port' or row.id]); assert(z.kind=='station')
   local part;for _,p in ipairs(z.parts) do if (p.cf.Position-row.center).Magnitude<1e-5 and (p.half-row.size*.5).Magnitude<1e-5 then part=p;break end end
   assert(part,'no exact collider '..row.id)
   if row.cf then for _,axis in ipairs({Vector3.xAxis,Vector3.yAxis,Vector3.zAxis}) do assert((part.cf:VectorToWorldSpace(axis)-row.cf:VectorToWorldSpace(axis)).Magnitude<1e-5) end end
   if not row.dock then
     assert(#z.parts==1 and (z.pos-row.center).Magnitude<1e-5 and z.r+1e-6>=row.size.Magnitude*.5)
     local cf=row.cf or CFrame.new(row.center)
     local front=row.center+cf:VectorToWorldSpace(Vector3.new(row.size.X*.5+25,0,0))
     local b={pos=row.center+cf:VectorToWorldSpace(Vector3.new(row.size.X*.5+2,0,0)),vel=cf:VectorToWorldSpace(Vector3.new(-40,0,0)),mode='space',nav='port'}
     local hits=0;local result=O.resolve({zones={space={z}}},b,front,6,function(_,_,kind) assert(kind=='station');hits+=1 end)
     assert(not result and hits==1,'exterior impact must not become dock '..row.id)
   end
   boxCount+=1
 end
 local targets=id=='nacre' and {'lab','gate','settlementGate'} or id=='thalas' and {'gate','garden'} or id=='outlands' and {'gate','logistics','research','engineering'} or {'gate','echo'}
 for _,key in ipairs(targets) do for _,outbound in ipairs({true,false}) do for _,fast in ipairs({false,true}) do
   local p=P.new();p.system=id;p.sail=true;p.seen.lab=true;p.seen.jade=true;p.chapter2.done.C03=true
   if fast then p.ship=2;p.owned[2]=true;p.level.speed=4 end
   local w=W.new(id);local s=w:add(21,'qa',p,'test');w:command(s,'launch')
   local final=outbound and sys.byId[key] or sys.byId.port
   if not outbound then local start=sys.byId[key];s.pos=start.pos-start.pos.Unit*start.stop;s.vel=Vector3.zero end
   w:command(s,'nav',final.index);assert(s.nav==final.id,'failed nav '..id..' '..key)
   for tick=1,1300 do
       w:step(1/30)
       assert(not s.impactAt and s.mode~='down','impact '..id..' '..key..' '..tostring(outbound)..' '..tostring(fast)..' @ '..s.pos.X..','..s.pos.Y..','..s.pos.Z..' tick '..tick)
       if not s.nav then break end
   end
   assert(not s.nav and (final.id=='port' and s.mode=='dock' or A.near(s.pos,sys)==final),'route failed '..id..' '..key..' '..tostring(outbound)..' '..tostring(fast));routeCount+=1
 end end end
end
local out=modules.World.new("outlands");local function travel(a,b,nav)
 local body={pos=b,vel=(b-a).Unit*40,mode="space",nav=nav};local n=0
 local r=O.resolve(out,body,a,6,function()n+=1 end);return r,n end
local r,n=travel(Vector3.new(0,0,-115),Vector3.new(0,0,-155),nil);assert(not r and n==0)
local r,n=travel(Vector3.zero,Vector3.new(0,-8,0),"port");assert(r=="dock" and n==0)
local r,n=travel(Vector3.zero,Vector3.new(0,-8,0),nil);assert(not r and n==1)
-- A cylinder corner inside its bounding box must not produce an invisible collision.
local z=out.zones.space
local shell;for _,one in ipairs(z) do if one.parts and one.parts[1].cylinder then shell=one;break end end
assert(shell);local part=shell.parts[1];local cf,h=part.cf,part.half
local pos=cf.Position+cf:VectorToWorldSpace(Vector3.new(0,.96*h.Y,.96*h.Z))
local b={pos=pos,vel=Vector3.new(1,0,0),mode="space"}
local count=0;O.resolve({zones={space={shell}}},b,pos,1,function()count+=1 end);assert(count==0)
assert(boxCount==72+#G.outlands and #G.outlands>120 and routeCount==44)
print(('PASS exact shared exterior: %d collision boxes, %d clear focused legs, no early port dock, flag-off clean'):format(boxCount,routeCount))`;
const vm=await LuauState.createAsync();try{const result=(await vm.loadstring(shim.replace('--MODULES--',()=>modules+'do\n'+body+'\nend'),'grand-port-collision',true)()).join(' ');console.log(result);assert(result.startsWith('PASS '));}finally{vm.destroy()}

