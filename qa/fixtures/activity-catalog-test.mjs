// Runs actual R2 World:snapshot + read-only activity projection; no Studio or writes.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync} from 'node:fs'
import {join,dirname,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url)),base=resolve(process.argv[2]),catalog=resolve(process.argv[3]||join(base,'src/Client/ActivityCatalog.lua'));
const req=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(req.resolve('luau-web',{paths:[join(base,'qa'),join(base,'../../.local/qa')]})));
const read=p=>readFileSync(join(base,p),'utf8').replace(/\r\n/g,'\n');
let shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',execFileSync('python',['-B',join(base,'qa/fixtures/station.py'),(process.argv[4]||join(base,'Perigee-Activity-Board-B-Test.rbxlx'))],{encoding:'utf8',windowsHide:true}));
let modules='';for(const name of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','Profile','PortHubGeometry','Obstacles','Collisions','Flight','StationProduction','TycoonManual','FreightRoute','FreightEscort','Raid','Combat','World']){
 const dir=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry'].includes(name)?'Shared':'Server';modules+='modules.'+name+'=(function()\n'+read('src/'+dir+'/'+name+'.lua')+'\nend)()\n';}
modules+='local Catalog=(function()\n'+readFileSync(catalog,'utf8')+'\nend)()\n';
modules+=`local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local network=World.network()
local w=network.nacre
local p=Profile.new()
local pilot=w:add(11,"Pilot",p,"test")
local function get(s,id) local row=Catalog.next(s,id);assert(row,id);return row end
local function snap() return pilot.world:snapshot(pilot) end
local function verify(s)
    local ids={};for _,row in ipairs(Catalog.rows(s,true)) do
        assert(not ids[row.id],row.id);ids[row.id]=true
        for _,k in ipairs({"id","title","category","state","progress","detail","destination","risk","reward","nextAction","section"}) do assert(type(row[k])=="string",row.id.." "..k.." "..type(row[k])) end
        if row.state=="done" then assert(row.action==nil) end
    end
end
local s=snap();verify(s)
assert(get(s,"ore").state=="active" and get(s,"ore").action=="launch")
assert(get(s,"hunt").state=="busy" and get(s,"scan").state=="busy")
assert(get(s,"expedition").state=="active")
assert(get(s,"C03").state=="locked" and get(s,"chronicle").state=="locked")
assert(get(s,"settlement:level:1").state=="locked")
w:command(pilot,"launch");s=snap();assert(get(s,"ore").action=="oreCourse")
pilot.nav="belt";s=snap();assert(get(s,"ore").action=="section")
pilot.nav=nil;pilot.pos=A.systems.nacre.byId.belt.pos;pilot.vel=Vector3.new(0,0,20);s=snap();assert(get(s,"ore").action=="stop")
pilot.vel=Vector3.zero;s=snap();assert(get(s,"ore").action=="use")
p.collectAt=os.time()+8;s=snap();assert(get(s,"ore").action=="section")
p.collectAt=0;p.progress=6;s=snap();assert(get(s,"ore").state=="ready" and get(s,"ore").action=="home")
w:dock(pilot);s=snap();assert(get(s,"ore").action=="claim")
local credits=p.credits;get(s,"ore");assert(p.credits==credits and not p.completed.ore)
w:command(pilot,"job",A.jobIndex.ore);s=snap();assert(get(s,"ore").state=="done" and p.credits==credits+55)
for _,row in ipairs(Catalog.rows(s)) do assert(row.id~="ore") end
assert(get(s,"hunt").state=="available")
local rare=A.rareEvents[1];s.rareEvent=rare.index;s.rareSeconds=45;s.rareStage=nil
assert(get(s,"rare:"..rare.id).state=="available")
s.rareStage="scan";s.rareProgress=1;assert(get(s,"rare:"..rare.id).state=="active")
s.rareStage="return";assert(get(s,"rare:"..rare.id).state=="active")
p.completed["rare:"..rare.id]=true;assert(get(s,"rare:"..rare.id).state=="done")
p.sail=true;p.seen.lab=true;p.seen.jade=true;p.seen.echo=true;p.beacons=#A.beacons
for i=1,10 do p.chapter2.done[string.format("C%02d",i)]=true end
p.chapter2.choice="artel"
p.rep["Спектр"]=3;p.completed["archive:archiveEcho"]=true
p.completed[A.fieldStart]=true;s=snap();assert(get(s,"faction:fieldAtlas").state=="active")
for _,row in ipairs(A.fieldRoute) do p.completed[A.fieldKey(row)]=true end
s=snap();assert(get(s,"faction:fieldAtlas").state=="ready" and not p.completed["faction:fieldAtlas"])
p.completed["faction:fieldAtlas"]=true;assert(get(s,"faction:fieldAtlas").state=="done")
assert(get(s,"chronicle").state=="available")
p.completed[A.chronicle.accepted]=true;assert(get(s,"chronicle").state=="active")
p.completed[A.chronicle.verified]=true;p.completed[A.chronicle.amend]=true;assert(get(s,"chronicle").state=="done")
-- Actual station snapshot from an eligible paid pilot; Main adds walk grant separately.
p.system="outlands";p.completed["settlement:level:1"]=true;p.settlementDistrict="logistics"
local outWorld=network.outlands;pilot=outWorld:add(12,"Builder",p,"test");s=snap();verify(s)
assert(get(s,"settlement:level:1").state=="done")
assert(s.station.tycoon and not s.station.tycoon.rental.enabled)
-- q.walk is the separate authoritative Main/Controller projection; inject exact shape.
s.station.walk={canEnter=true,phase="none",active=false}
assert(get(s,"station:manual").action=="stationEnter")
s.mode="walk";s.station.walk={active=true,phase="active",nearFactory=true,free=12,amount=0,review=false}
assert(get(s,"station:manual").action=="stationOrder")
s.station.walk.remaining=3;assert(get(s,"station:manual").action=="section")
s.station.walk.remaining=nil;s.station.tycoon.stock=1;s.station.walk.nearFactory=false;s.station.walk.nearConsole=true;s.station.walk.amount=1
assert(get(s,"station:manual").action=="stationLoad")
s.stationPending=true;assert(get(s,"station:manual").state=="locked" and get(s,"station:manual").action=="section")
s.stationPending=false;p.settlementDistrict="research";assert(get(s,"station:manual").action=="section")
p.settlementDistrict="logistics";s.station.tycoon.manualPhase="reserved";s.station.walk.canExit=true;assert(get(s,"station:manual").action=="stationExit")
verify(s)
print("PASS ActivityCatalog actual R2 snapshots, exclusive ore, no mutation, claim receipts, late story, rare, field, station grants/pending/district")
`;
shim=shim.replace('--MODULES--',()=>modules);const vm=await LuauState.createAsync();try{const result=(await vm.loadstring(shim,'ActivityCatalog',true)()).join(' ');console.log(result);assert(result.includes('PASS'))}finally{vm.destroy()}
