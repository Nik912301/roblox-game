import {settlementFlags} from './settlement-flags.mjs'
// Offline actual Atlas/Profile/Storage/World/Combat code; all cloud writes are in-memory.
// Usage: node qa/fixtures/settlement-server.mjs [base-with-Atlas-and-Rules] [server-draft]
import {createRequire} from 'node:module'; import {readFileSync,existsSync} from 'node:fs'; import {dirname,join,resolve} from 'node:path'; import {fileURLToPath,pathToFileURL} from 'node:url'; import {execFileSync} from 'node:child_process'; import {strict as assert} from 'node:assert';
const here=dirname(fileURLToPath(import.meta.url)), base=resolve(process.argv[2]||join(here,'../..')), draft=process.argv[3]&&resolve(process.argv[3]);
const req=createRequire(join(base,'qa/run.mjs')); const {LuauState}=await import(pathToFileURL(req.resolve('luau-web',{paths:[join(base,'qa'),join(base,'.local/qa')]})));
function read(n){const p=draft&&join(draft,n); return readFileSync(p&&existsSync(p)?p:join(base,n),'utf8').replace(/\r\n/g,'\n')}
const station=execFileSync('python',['-B',join(base,'qa/fixtures/station.py'),join(base,'source/fixtures/world.xml')],{encoding:'utf8',windowsHide:true});
const shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station);
const storage=read('src/Server/Storage.lua');
function sources(enabled){let code=''; for(const name of ['SettlementRules','PilotRaidRules','Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','Raid','Combat','World']){const dir=['SettlementRules','PilotRaidRules','Atlas','Chapter','DebrisField'].includes(name)?'Shared':'Server';let s=read('src/'+dir+'/'+name+'.lua'); if(name==='Atlas') s=settlementFlags(s,false); if(name==='Atlas'&&enabled){assert.equal(s.split('enabled=false,id="outlands"').length,2);assert.equal(s.split('arena={enabled=false,id="outlandsArena"').length,2);s=s.replace('enabled=false,id="outlands"','enabled=true,id="outlands"').replace('arena={enabled=false,id="outlandsArena"','arena={enabled=true,id="outlandsArena"')} if(name==='Atlas')assert.equal(s,settlementFlags(read('src/Shared/Atlas.lua'),enabled)); code+='modules.'+name+'=(function()\n'+s+'\nend)()\n'}return code;}
const disabled=String.raw`
local A,Rules,Profile,World=modules.Atlas,modules.SettlementRules,modules.Profile,modules.World
assert(not A.settlement.enabled and not A.systems.outlands and not A.systems.nacre.byId.settlementGate)
local p=Profile.new(); p.completed["settlement:level:1"]=true; p.settlementDistrict="research"; p.system="outlands"; p.sail=true
p=Profile.read(p); assert(p.system=="nacre" and p.settlementDistrict=="research" and Rules.level(p)==1)
local w=World.network(); local s=w.nacre:add(1,"pilot",p,"session"); local cash=p.credits
w.nacre:command(s,"settlementBuy",1); assert(p.credits==cash and Rules.level(p)==1 and not w.nacre:snapshot(s).station)
print("PASS disabled flags preserve owned receipt, return to old port, old surface hidden")`;
const enabled=String.raw`
local A,Rules,Profile,World,Combat=modules.Atlas,modules.SettlementRules,modules.Profile,modules.World,modules.Combat
local cfg=A.settlement; assert(cfg.enabled and cfg.arena.enabled)
local function eligible()
 local p=Profile.new(); p.sail=true; p.seen.lab=true; p.seen.jade=true; p.seen.echo=true; p.beacons=#A.beacons
 p.chapter2.done={C01=true,C02=true,C03=true}; p.credits=30000; return Profile.read(p)
end
assert(Rules.eligible(eligible()),"fixture must satisfy actual progression")
local records={}; local Http={n=0}; function Http:GenerateGUID() self.n+=1; return "guid"..self.n end
local db={}; local lost,blocked,locked=false,false,false; local staleRead=nil; local writes=0
function db:GetAsync(key) if blocked then return nil end return copy(staleRead or records[key]) end
function db:UpdateAsync(key,fn)
 writes+=1; local value=fn(copy(records[key])); if not value then return nil end
 value=fn(copy(records[key])); if locked or not value then return nil end
 records[key]=copy(value); if lost then return nil end; return copy(value)
end
local services={HttpService=Http,RunService={IsStudio=function() return false end},DataStoreService={GetDataStore=function() return db end}}
game.GetService=function(_,k) return services[k] end; game.GameId=1; game.JobId="mock"
local task={wait=function() end,spawn=function(fn) fn() end}; local function warn() end
local Storage=(function()
--STORAGE--
end)()
local p0=eligible(); records.u21={owner="",expires=0,data=p0}
local player={UserId=21}; local p=assert(Storage.load(player)); local network=World.network(); local nacre,out=network.nacre,network.outlands
local s=nacre:add(21,"pilot",p,"cloud"); s.port=function(cmd,arg) return Storage.port(player,p,cmd,arg,s.mode,s.pos) end; s.claimPending=function() return Storage.claimPending(player) end
local function there(at) s.mode="space"; s.pos=at; s.vel=Vector3.zero; s.nav=nil; s.input={} end
local cash=p.credits
assert(not nacre:snapshot(s).stationEnterReady); nacre:command(s,"settlementBuy",1); assert(p.credits==cash and Rules.level(p)==0)
there(cfg.entry.pos); nacre:command(s,"use"); assert(s.world==nacre and nacre:snapshot(s).stationEnterReady,"F must never auto-enter")
s.vel=Vector3.new(0,0,20); nacre:command(s,"settlementEnter",1); assert(s.world==nacre); s.vel=Vector3.zero
nacre:command(s,"settlementEnter",2); assert(s.world==nacre); nacre:command(s,"settlementEnter",1)
assert(s.world==out and p.system==cfg.system and out.players[21]==s and not nacre.players[21] and A.protected(out.system,s.pos))
assert(not s.stationArenaOptIn and not out:snapshot(s).stationArenaCanJoin,"portal isn't arena enrollment")
out:command(s,"settlementBuy",1); assert(p.credits==cash and Rules.level(p)==0,"space purchase")
out:dock(s); assert(out:snapshot(s).station.canPurchase); out:command(s,"settlementStage",1); out:command(s,"settlementStage",3); assert(Rules.level(p)==0)
p.credits=100; out:command(s,"settlementBuy",1); assert(Rules.level(p)==0 and p.credits==100); p.credits=cash
out:command(s,"settlementBuy",0); out:command(s,"settlementBuy",4); assert(Rules.level(p)==0 and p.credits==cash)
staleRead=copy(records.u21); lost=true; out:command(s,"settlementBuy",2); lost=false; staleRead=nil
assert(Storage.claimPending(player) and Rules.level(p)==0 and p.credits==cash and Rules.level(records.u21.data)==1 and records.u21.data.credits==cash-6800,"unconfirmed purchase must not leak")
assert(out:snapshot(s).stationPending and not out:snapshot(s).station.canPurchase,"pending UI offered stale confirmation")
assert(not Storage.load({UserId=21}),"second lease")
assert(Storage.resolveClaim(player,p)); assert(Rules.level(p)==1 and p.settlementDistrict=="research" and p.credits==cash-6800 and not Storage.claimPending(player))
out:command(s,"settlementBuy",1); out:command(s,"settlementStage",2); assert(p.credits==cash-6800 and Rules.level(p)==1 and p.settlementDistrict=="research")
assert(Storage.save(player,p,false)); assert(records.u21.data.settlementDistrict=="research")
-- Forged project command isn't a public claim; F proves location and stage.
there(cfg.projects.survey.pos); out:command(s,"settlementProject",1); assert(not p.completed[Rules.projects[1].receipt])
s.vel=Vector3.new(10,10,0); out:command(s,"use"); assert(not p.completed[Rules.projects[1].receipt]); s.vel=Vector3.zero
out:command(s,"use"); assert(p.completed[Rules.projects[1].receipt] and p.credits==cash-6800)
out:command(s,"use"); assert(p.credits==cash-6800)
out:dock(s); out:command(s,"settlementStage",3); assert(Rules.level(p)==1)
out:command(s,"settlementStage",2); assert(Rules.level(p)==2 and p.credits==cash-6800-4800)
out:command(s,"settlementStage",2); assert(p.credits==cash-11600)
there(cfg.projects.terminal.pos); out:command(s,"use"); assert(s.stationScan and not p.completed[Rules.projects[2].receipt]); out.time+=4
assert(math.abs(out:snapshot(s).stationProgress-.5)<.001); s.pos=cfg.projects.terminal.pos+Vector3.new(0,0,500); out:step(0); assert(not s.stationScan)
there(cfg.projects.terminal.pos); out:command(s,"use"); out.time+=7.9; out:command(s,"use"); assert(not p.completed[Rules.projects[2].receipt]); out.time+=.1
out:command(s,"use"); assert(p.completed[Rules.projects[2].receipt] and p.credits==cash-11600)
out:dock(s); out:command(s,"settlementStage",3); assert(Rules.level(p)==3 and p.credits==cash-18800 and out:snapshot(s).station.supplierBlueprint and #A.ships==5 and not p.owned["6"])
local rev=p.rev; out:command(s,"settlementStage",3); out:command(s,"settlementStage",2); out:command(s,"sellGoods",1); assert(p.rev==rev and p.credits==cash-18800)
assert(Storage.save(player,p,true)); local rejoin={UserId=21}; local again=assert(Storage.load(rejoin)); assert(Rules.level(again)==3 and again.settlementDistrict=="research" and again.credits==cash-18800 and again.system==cfg.system)
local prior=again.settlementDistrict; again.settlementDistrict="engineering"; assert(not Storage.save(rejoin,again,false) and records.u21.data.settlementDistrict==prior); again.settlementDistrict=prior
local damaged=Profile.read(again); damaged.completed["settlement:level:1"]=nil; damaged=Profile.read(damaged); assert(Rules.level(damaged)==nil and not Rules.canPurchase(damaged,1))
-- Runtime arena participation belongs to live pilots only; safe hub and exit remain immune.
local other=out:add(22,"other",eligible(),"session"); other.p.system=cfg.system
there(cfg.arena.staging); out:command(s,"settlementArena",1); assert(s.stationArenaOptIn)
other.mode="space"; other.pos=cfg.arena.pos; other.vel=Vector3.zero; s.pos=cfg.arena.pos+Vector3.new(100,0,0); out.time+=10
assert(not Combat.pvpPair(out,s,other)); other.pos=cfg.arena.staging; out:command(other,"settlementArena",1); assert(other.stationArenaOptIn)
other.pos=cfg.arena.pos; assert(Combat.pvpPair(out,s,other)); out:command(s,"settlementArena",2); assert(s.stationArenaOptIn,"cannot opt out during fight")
s.pos=cfg.arena.staging; assert(not Combat.pvpPair(out,s,other)); out:command(s,"settlementArena",2); assert(not s.stationArenaOptIn)
there(out.system.byId.gate.pos); out.time=math.max(out.time,s.nextJump); out:command(s,"use"); assert(s.world==nacre and p.system=="nacre" and A.protected(nacre.system,s.pos) and not s.stationArenaOptIn)
print("PASS gate opt-in, atomic costs 6800+4800+7200, project 0/8s spatial/timer, ACK recovery, replay and rejoin, district immutability, blueprint only and consent PvP")`;
const cases=process.argv[4]==='enabled'?[[true,enabled]]:process.argv[4]==='disabled'?[[false,disabled]]:[[false,disabled],[true,enabled]];
const vm=await LuauState.createAsync(); try{for(const [flag,body] of cases){const source=shim.replace('--MODULES--',()=>sources(flag)+'do\n'+body.replace('--STORAGE--',()=>storage)+'\nend\n'); try{const out=(await vm.loadstring(source,'settlement-'+flag,true)()).join(' ');console.log(out);assert(out.includes('PASS'))}catch(e){const line=Number(String(e).match(/\]:(\d+):/)?.[1]);if(line)console.error('Luau fixture context:',source.split('\n').slice(line-2,line+1).join('\n'));throw e}}}finally{vm.destroy()}
