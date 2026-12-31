// Actual current server route and commands issued by the touch UI fixture.
// Local Flight/World only, no Main/production store/no Studio.
import {createRequire} from 'node:module';import {readFileSync,readdirSync} from 'node:fs';import {execFileSync} from 'node:child_process';
import {join,resolve,dirname} from 'node:path';import {pathToFileURL,fileURLToPath} from 'node:url';import {strict as assert} from 'node:assert';
const base=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..'));
const places=readdirSync(base).filter(x=>x.endsWith('.rbxlx'));const place=process.argv[3]||join(base,places[0]);assert(process.argv[3]||places.length===1);
const require=createRequire(join(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));
const read=f=>readFileSync(join(base,f),'utf8').replace(/\r\n/g,'\n');
const station=execFileSync('python',['-B',join(base,'qa/fixtures/station.py'),place],{encoding:'utf8'});
let shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station);
const shared=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry'];
let code='local os=table.clone(os)\nlocal clock=3600\nos.time=function() return math.floor(clock) end\n';
for(const name of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','Profile','PortHubGeometry','Obstacles','Collisions','Flight','StationProduction','TycoonManual','Raid','Combat','World'])code+='modules.'+name+'=(function()\n'+read('src/'+(shared.includes(name)?'Shared':'Server')+'/'+name+'.lua')+'\nend)()\n';
code+="modules.ActivityCatalog=(function()\n"+readFileSync(process.argv[4]||join(base,"src/Client/ActivityCatalog.lua"),"utf8")+"\nend)()\n";
code+=String.raw`
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local p=Profile.new();local net=World.network();local w=net.nacre;local s=w:add(1,"Touch",p,"session")
assert(s.mode=="dock" and p.job==A.jobIndex.ore)
local C=modules.ActivityCatalog
local function row(id,expected,action)
    local snapshot=w:snapshot(s)
    local r=assert(C.next(snapshot,id),id)
    assert(r.state==expected,id..": expected "..expected.." got "..tostring(r.state))
    if action then assert(r.action==action,id..": expected action "..action.." got "..tostring(r.action)) end
    return r
end
local before=p.credits
row("ore","active","launch");row("hunt","busy");row("scan","busy");row("chronicle","locked");row("settlement:level:1","locked")
assert(p.credits==before and p.progress==0 and p.job==A.jobIndex.ore and not s.nav,"catalog side effects")
local function step() clock+=1/30;for _,world in pairs(net) do world:step(1/30);world.effects={} end end
local function waitTo(stop)
    for _=1,3000 do if stop() then return end step();assert(s.mode~="down") end
    error("first contract route timed out")
end
w:command(s,"launch");assert(s.mode=="space")
w:command(s,"nav",A.systems.nacre.byId.belt.index)
waitTo(function() return not s.nav end)
row("ore","active","use")
assert(A.near(s.pos,w.system)==w.system.byId.belt and s.mode=="space")
w:command(s,"use");assert(p.ore==3 and p.progress==3)
w:command(s,"use");assert(p.ore==3,"cooldown bypass");assert(row("ore","active").action~="use","catalog repeats during cooldown")
for _=1,370 do step() end
w:command(s,"use");assert(p.ore==6 and p.progress==6);row("ore","ready","home");assert(p.credits==100 and not p.completed.ore)
w:command(s,"home");waitTo(function() return s.mode=="dock" end);row("ore","ready","claim");assert(p.credits==100)
w:command(s,"job",A.jobIndex.ore);assert(p.completed.ore and p.job==0 and p.credits==155 and p.ore==6)
assert(row("ore","done").action==nil);row("hunt","available");row("scan","available");for _,r in ipairs(C.rows(w:snapshot(s),false)) do assert(r.id~="ore","completed row not archived") end
assert(p.credits==155 and not s.nav)
-- Optional activity snapshots cloned from actual World output. Simulated
-- receipts are isolated fixtures, not a live claim or actual reward.
local q=w:snapshot(s)
q.p=table.clone(p);q.p.completed=table.clone(p.completed);q.p.chapter2=table.clone(p.chapter2);q.p.chapter2.done=table.clone(p.chapter2.done)
local function state(id,expected)
    local r=assert(C.next(q,id),id);assert(r.state==expected,id..": got "..r.state);return r
end
q.rareEvent=A.rareEvents[1].index;q.rareSeconds=120;q.rareStage=nil
state("rare:rareRescue","available")
q.rareStage="scan";q.rareProgress=1;state("rare:rareRescue","active")
q.rareStage="return";state("rare:rareRescue","active")
q.rareEvent=nil;q.rareStage=nil;q.rareSeconds=nil;state("rare:rareRescue","locked")
q.p.completed["rare:rareRescue"]=true;assert(state("rare:rareRescue","done").action==nil)
state("archive:archiveLoom","available");state("archive:archiveGarden","locked")
q.archiveProgress=1;state("archive:archiveLoom","active")
q.p.completed["archive:archiveLoom"]=true;state("archive:archiveLoom","done")
q.archiveProgress=nil;state("archive:archiveGarden","available")
state("chronicle","locked")
q.p.chapter2.done.C10=true;state("chronicle","available")
q.p.completed[A.chronicle.accepted]=true;state("chronicle","active")
q.p.completed[A.chronicle.verified]=true;state("chronicle","active")
q.p.completed[A.chronicle.amend]=true;assert(state("chronicle","done").action==nil)
q.p.rep=table.clone(p.rep)
local field=A.fieldContract;local fieldId=A.factionKey(field)
state(fieldId,"locked")
q.p.completed[field.prior]=true;q.p.rep[field.faction]=field.rep
state(fieldId,"available")
q.p.completed[A.fieldStart]=true;state(fieldId,"active")
-- Out-of-order field marker may not complete the contiguous route.
q.p.completed[A.fieldKey(A.fieldRoute[3])]=true;state(fieldId,"active")
q.p.completed[A.fieldKey(A.fieldRoute[1])]=true;q.p.completed[A.fieldKey(A.fieldRoute[2])]=true
state(fieldId,"ready") -- must use actual destination claim
q.p.completed[fieldId]=true;assert(state(fieldId,"done").action==nil)
local seen={}
for _,r in ipairs(C.rows(q,true)) do assert(not seen[r.id],"duplicate catalog id "..r.id);seen[r.id]=true end
assert(p.credits==155 and not p.completed["rare:rareRescue"] and not p.completed[A.chronicle.amend])
print("PASS optional rare availability/scan/return/receipt precedence, archive prefix, chronicle staged receipt and unique IDs")
print("PASS catalog real World snapshot lifecycle and read-only reward state; actual World touch command path: launch, autopilot belt, 3+3 ore, cooldown, home/dock, one reward 100→155; no coordinate injection")
`;
const vm=await LuauState.createAsync();const out=(await vm.loadstring(shim.replace('--MODULES--',()=>code),'touch-first-contract-world',true)()).join(' ');vm.destroy();assert(out.startsWith('PASS'));console.log(out);



