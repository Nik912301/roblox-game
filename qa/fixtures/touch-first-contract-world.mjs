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
code+=String.raw`
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local p=Profile.new();local net=World.network();local w=net.nacre;local s=w:add(1,"Touch",p,"session")
assert(s.mode=="dock" and p.job==A.jobIndex.ore)
local function step() clock+=1/30;for _,world in pairs(net) do world:step(1/30);world.effects={} end end
local function waitTo(stop)
    for _=1,3000 do if stop() then return end step();assert(s.mode~="down") end
    error("first contract route timed out")
end
w:command(s,"launch");assert(s.mode=="space")
w:command(s,"nav",A.systems.nacre.byId.belt.index)
waitTo(function() return not s.nav end)
assert(A.near(s.pos,w.system)==w.system.byId.belt and s.mode=="space")
w:command(s,"use");assert(p.ore==3 and p.progress==3)
w:command(s,"use");assert(p.ore==3,"cooldown bypass")
for _=1,370 do step() end
w:command(s,"use");assert(p.ore==6 and p.progress==6)
w:command(s,"home");waitTo(function() return s.mode=="dock" end)
w:command(s,"job",A.jobIndex.ore);assert(p.completed.ore and p.job==0 and p.credits==155 and p.ore==6)
print("PASS actual World touch command path: launch, autopilot belt, 3+3 ore, cooldown, home/dock, one reward 100→155; no coordinate injection")
`;
const vm=await LuauState.createAsync();const out=(await vm.loadstring(shim.replace('--MODULES--',()=>code),'touch-first-contract-world',true)()).join(' ');vm.destroy();assert(out.startsWith('PASS'));console.log(out);
