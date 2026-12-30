// Exact Grand-Frontier source + isolated service-traffic hunks. No live Studio.
import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {join,resolve,dirname} from 'node:path';import {fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';import {execFileSync} from 'node:child_process';import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..')),draft=resolve(process.argv[3]||root);const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'../../.local/qa')]})));
let shim=read(join(root,'qa/fixtures/flight-shim.lua')).replace('--STATION--',()=>execFileSync('python',['-B',join(root,'qa/fixtures/station.py'),join(root,'Perigee-Freight-Works.rbxlx')],{encoding:'utf8',windowsHide:true}));
let modules='';for(const name of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','Profile','PortHubGeometry','Obstacles','Collisions','Flight','StationProduction','TycoonManual','Raid','Combat','World']){
 const dir=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry'].includes(name)?'Shared':'Server';const value=read(join(name==='Collisions'||name==='World'?draft:root,'src/'+dir+'/'+name+'.lua'));modules+='modules.'+name+'=(function()\n'+value+'\nend)()\n';}
const body=`local A,W,P,C=modules.Atlas,modules.World,modules.Profile,modules.Collisions
local routeCount=0;local minStatic,minChart,minOld,minContact=math.huge,math.huge,math.huge,math.huge
local function segment(pos,a,b)
 local axis=b-a;local t=math.clamp((pos-a):Dot(axis)/axis:Dot(axis),0,1);return (pos-(a+axis*t)).Magnitude
end
for _,id in ipairs({'nacre','thalas','rune'}) do
 local sys=A.systems[id];local w=W.new(id);local offset=id=='nacre' and 0 or 2
 assert(#w.haulers==offset+2)
 for tick=0,720 do
  w.time=tick*(2*math.pi/(25/480))/720; C.traffic(w)
  for i=offset+1,offset+2 do
   local b=w.haulers[i];assert(b.service and b.cargo and b.id=='service'..(i-offset) and A.protected(sys,b.pos));assert(math.abs(b.vel.Magnitude-25)<1e-5)
   for _,z in ipairs(w.zones.space) do
    if z.parts then for _,part in ipairs(z.parts) do local p=part.cf:PointToObjectSpace(b.pos);minStatic=math.min(minStatic,(p-p:Max(-part.half):Min(part.half)).Magnitude-9) end
    else minStatic=math.min(minStatic,(b.pos-z.pos).Magnitude-z.r-9) end
   end
   for j,a in ipairs(sys.sites) do for k=j+1,#sys.sites do minChart=math.min(minChart,segment(b.pos,a.pos,sys.sites[k].pos)-16) end end
   for j=1,offset do minOld=math.min(minOld,(b.pos-w.haulers[j].pos).Magnitude-18) end
  end
 end
 local n=0; for _,b in ipairs(w:contacts()) do if b.service then assert(b.courier and b.ship==4 and not b.hp and not b.raid);n+=1 end end;assert(n==2)
 local targets=id=='nacre' and {'lab','gate','settlementGate'} or id=='thalas' and {'gate','garden'} or {'gate','echo'}
 for _,key in ipairs(targets) do for _,outbound in ipairs({true,false}) do for _,fast in ipairs({false,true}) do for _,phase in ipairs({0,57}) do
   local p=P.new();p.system=id;p.sail=true;p.seen.lab=true;p.seen.jade=true;p.chapter2.done.C03=true
   if fast then p.ship=2;p.owned[2]=true;p.level.speed=4 end
   local w=W.new(id);w.time=phase;C.traffic(w);local s=w:add(21,'qa',p,'test');w:command(s,'launch')
   local final=outbound and sys.byId[key] or sys.byId.port
   if not outbound then local start=sys.byId[key];s.pos=start.pos-start.pos.Unit*start.stop;s.vel=Vector3.zero end
   w:command(s,'nav',final.index);assert(s.nav==final.id,'failed nav')
   for i=1,1300 do
     local prev=s.pos;w:step(1/30)
     for _,b in ipairs(w.haulers) do if b.service then local start=prev-b.previous;local change=s.pos-b.pos-start;local t=math.clamp(-start:Dot(change)/math.max(.0001,change:Dot(change)),0,1);minContact=math.min(minContact,(start+change*t).Magnitude-16) end end
     assert(not s.impactAt and s.mode~='down','impact '..id..' '..key..' '..tostring(outbound)..' '..tostring(fast)..' '..phase)
     if not s.nav then break end
   end
   assert(not s.nav and (final.id=='port' and s.mode=='dock' or A.near(s.pos,sys)==final),'route failed '..id..' '..key);routeCount+=1
 end end end end
 -- Real physical collision pair in otherwise empty deliberate manual pass.
 local p=P.new();p.system=id;local manual=W.new(id);local s=manual:add(22,'qa',p,'test');manual:command(s,'launch');local b=manual.haulers[offset+1]
 s.previous=b.pos+Vector3.new(0,0,30);s.pos=b.pos+Vector3.new(0,0,10);s.vel=Vector3.new(0,0,-80);b.previous=b.pos
 local hp,shield=s.hp,s.shield;C.ships(manual);assert(s.hp<hp or s.shield<shield or s.impactAt,'service ship is not physical')
end
assert(routeCount==56 and minStatic>100 and minChart>100 and minOld>100 and minContact>100)
-- Thalas radio must remain strictly on legacy trade loops only.
local p=P.new();p.system='thalas';local w=W.new('thalas');local s=w:add(23,'qa',p,'test');w:command(s,'launch');local service=w.haulers[3];w.haulers={service};s.pos=service.pos+Vector3.new(0,0,200);s.vel=Vector3.zero;s.nav=nil
assert(not w:snapshot(s).civilRelay,'service traffic inherited radio');w:command(s,'use');assert(not p.completed[A.civilRelay.receipt])
for _,id in ipairs({'outlands','cinderReach'}) do local w=W.new(id);for _,b in ipairs(w.haulers) do assert(not b.service) end end
print(('PASS service traffic 6 loops, %d focused legs; min static %.1f, chart %.1f, existing traffic %.1f, swept route %.1f m; actual pair contact, no radio/extra worlds'):format(routeCount,minStatic,minChart,minOld,minContact))`;
const vm=await LuauState.createAsync();try{const result=(await vm.loadstring(shim.replace('--MODULES--',()=>modules+'do\n'+body+'\nend'),'service traffic',true)()).join(' ');console.log(result);assert(result.startsWith('PASS '));}finally{vm.destroy()}
