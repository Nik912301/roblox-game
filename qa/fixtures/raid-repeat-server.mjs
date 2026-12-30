// Real profile/world/storage modules; synthetic datastore only. Feature toggled in memory.
import {createRequire} from 'node:module';import {readFileSync,existsSync} from 'node:fs';import {dirname,join,resolve} from 'node:path';import {fileURLToPath,pathToFileURL} from 'node:url';import {execFileSync} from 'node:child_process';
const here=dirname(fileURLToPath(import.meta.url)),draft=resolve(process.argv[3]||join(here,'../..')),base=resolve(process.argv[2]);const req=createRequire(join(base,'qa/run.mjs'));const {LuauState}=await import(pathToFileURL(req.resolve('luau-web')));
const read=n=>readFileSync(existsSync(join(draft,n))?join(draft,n):join(base,n),'utf8').replace(/\r\n/g,'\n');
const station=execFileSync('python',['-B',join(base,'qa/fixtures/station.py'),join(base,'source/fixtures/world.xml')],{encoding:'utf8',windowsHide:true});
const shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station);
let modules=`local wall=10000;local deferred={};local os={time=function()return wall end,clock=function()return wall end};local task={wait=function()end,spawn=function(fn)fn()end,defer=function(fn)table.insert(deferred,fn)end};local function flush()local jobs=deferred;deferred={};for _,fn in ipairs(jobs) do fn() end end;local function warn()end\n`;
const shared=['SettlementRules','PilotRaidRules','RaidRepeatPolicy']
if([draft,base].some(x=>existsSync(join(x,'src/Shared/StationPilotRules.lua')))) shared.push('StationPilotRules')
shared.push('Atlas','Chapter','DebrisField')
if([draft,base].some(x=>existsSync(join(x,'src/Shared/PortHubGeometry.lua')))) shared.push('PortHubGeometry')
if([draft,base].some(x=>existsSync(join(x,'src/Shared/TycoonDeliveryRules.lua')))) shared.push('TycoonDeliveryRules')
const server=['Profile','Obstacles','Collisions','Flight']
if([draft,base].some(x=>existsSync(join(x,'src/Server/StationProduction.lua')))) server.push('StationProduction')
if([draft,base].some(x=>existsSync(join(x,'src/Server/TycoonManual.lua')))) server.push('TycoonManual')
server.push('Raid','Combat','World')
for(const name of [...shared,...server]){const dir=shared.includes(name)?'Shared':'Server';let s=read('src/'+dir+'/'+name+'.lua');if(name==='Atlas')s=s.replace('repeatable=false','repeatable=true');modules+='modules.'+name+'=(function()\n'+s+'\nend)()\n'}
const body=String.raw`
local A,Profile,World,Combat,Raid,Rules,Policy=modules.Atlas,modules.Profile,modules.World,modules.Combat,modules.Raid,modules.PilotRaidRules,modules.RaidRepeatPolicy
local cfg=A.raid;assert(cfg.repeatable and cfg.enabled and cfg.arena.enabled)
local function eligible()
 local p=Profile.new();p.sail=true;p.seen.lab=true;p.seen.jade=true;p.seen.echo=true;p.beacons=#A.beacons;p.credits=5000;p.chapter2.choice="artel"
 for i=1,10 do p.chapter2.done[string.format("C%02d",i)]=true end return Profile.read(p)
end
local records={};local Http={n=0};function Http:GenerateGUID()self.n+=1;return "repeat-"..self.n end
local db={};local holdKey=nil;local heldOnce=false;local throwKey=nil;local stale=nil
function db:GetAsync(key)if throwKey==key and stale then return copy(stale) end return copy(records[key]) end
function db:UpdateAsync(key,fn)
 local value=fn(copy(records[key]));if not value then return nil end
 if holdKey==key and not heldOnce then heldOnce=true;coroutine.yield() end
 value=fn(copy(records[key]));if not value then return nil end
 records[key]=copy(value);if throwKey==key then return nil end;return copy(value)
end
local services={HttpService=Http,RunService={IsStudio=function()return false end},DataStoreService={GetDataStore=function()return db end}}
game.GetService=function(_,k)return services[k]end;game.GameId=1;game.JobId="mock"
local Storage=(function()
--STORAGE--
end)()
local net=World.network();local nacre,w=net.nacre,net.cinderReach
local function actor(id,legacy)
 local p=eligible();if legacy then p.version=1;p.completed['raid:old:1']=true end
 records['u'..id]={owner="",expires=0,data=p};local player={UserId=id};p=assert(Storage.load(player));local s=nacre:add(id,"pilot"..id,p,"cloud")
 s.raidTxn=function(op,r)return Storage.raidTransition(player,p,op,r,s.mode)end;s.claimPending=function()return Storage.claimPending(player)end
 return s,player
end
local function there(s,pos)s.mode="space";s.pos=pos;s.vel=Vector3.zero;s.nav=nil;s.input={};s.grace=0 end
local function enter(s)there(s,cfg.entry.pos);nacre:command(s,"raidEnter",1);assert(s.world==w);there(s,cfg.arena.staging);w:command(s,"raidArena",1);assert(s.raidOptIn)end
local a,pa=actor(31,false);local b,pb=actor(32,true);local money=a.p.credits;assert(b.p.version==3 and b.p.completed['raid:old:1'] and b.p.raidLedger.firstReceipt=='raid:old:1' and Profile.read(b.p).raidLedger.firstReceipt=='raid:old:1')
assert(Profile.raidRepeatSnapshot(b.p,wall).remaining==0);enter(a);enter(b)
local function issue()
 Raid.step(w,0);assert(w.raid.spawned and w.raid.issuedAt==wall);local e=w.raid.npc
 for _,s in pairs(w.players)do if s.mode=="space" then assert((s.pos-e.pos).Magnitude>=cfg.convoy.spawnDistance)end end
 there(a,e.pos+Vector3.new(0,0,-80));a.dir=(e.pos-a.pos).Unit;a.input={fire=true,time=w.time};a.fire=0;e.hp,e.shield,e.armor=1,0,0
 Combat.fire(w,a);assert(w.raid.state and Rules.snapshot(w.raid.state).available==4);return w.raid.id,e
end
local first,oldNPC=issue();local function receipt(i)return Policy.receipt(w.raid.issuedAt,w.raid.id,i)end
-- Held reserve write, other pilot cannot pick same token, stale ACK doesn't expose it.
local p1=receipt(1);there(a,w.raid.markers[1]);holdKey='u31';heldOnce=false;local prev=copy(records.u31)
local co=coroutine.create(function()w:command(a,"raidPick",1)end);local ok,why=coroutine.resume(co);assert(ok,why);assert(coroutine.status(co)=="suspended" and w.raid.pending[1] and not w.raid.markers[1])
there(b,w.raid.origin);w:command(b,"raidPick",1);assert(w.raid.state.containers[1].state=="available")
throwKey='u31';stale=prev;holdKey=nil;ok,why=coroutine.resume(co);assert(ok,why);assert(Storage.claimPending(pa) and w.raid.pending[1] and Policy.status(records.u31.data.raidLedger,p1)=="reserved")
throwKey=nil;stale=nil;assert(Storage.resolveClaim(pa,a.p));Raid.step(w,0);assert(w.raid.state.containers[1].holder==a.raidHolder and not w.raid.pending[1] and Profile.raidRepeatStatus(a.p,p1)=="reserved")
assert(a.p.credits==money and a.p.version==3 and not a.p.raidLedger.firstReceipt)
-- Sale commits exact held row and credit; stale read and competing other token can't overwrite it.
w:dock(a);holdKey='u31';heldOnce=false;prev=copy(records.u31);co=coroutine.create(function()w:command(a,"raidSell",1)end);ok,why=coroutine.resume(co);assert(ok,why);assert(coroutine.status(co)=="suspended" and w.raid.pending[1])
throwKey='u31';stale=prev;holdKey=nil;ok,why=coroutine.resume(co);assert(ok,why);assert(Storage.claimPending(pa) and w.raid.pending[1] and a.p.credits==money and records.u31.data.credits==money+150)
throwKey=nil;stale=nil;wall+=3;assert(Storage.resolveClaim(pa,a.p));Raid.step(w,0);assert(a.p.credits==money+150 and a.p.raidLedger.firstReceipt==p1 and w.raid.state.containers[1].state=="sold")
w:command(a,"raidSell",1);assert(a.p.credits==money+150)
for i=2,4 do there(a,w.raid.markers[i]);w:command(a,"raidPick",i);w:dock(a);w:command(a,"raidSell",i) end
assert(a.p.credits==money+600 and Profile.raidRepeatSnapshot(a.p,wall).remaining==0 and Rules.snapshot(w.raid.state).sold==4)
Raid.step(w,0);assert(w.raid.id==first and w:snapshot(a).raid.status=="cooldown")
wall=10150;there(a,cfg.arena.staging);Raid.step(w,0);assert(w.raid.id~=first and w.raid.npc~=oldNPC and oldNPC.hp==0);local second=issue();assert(second~=first)
-- Only the sale accepted at 10000 aged out; three at 10003 remain.
assert(Profile.raidRepeatSnapshot(a.p,wall).remaining==1)
there(a,w.raid.markers[1]);w:command(a,"raidPick",1);assert(w.raid.state.containers[1].holder==a.raidHolder and Profile.raidRepeatSnapshot(a.p,wall).remaining==0)
wall=10153
local p2=receipt(1);assert(Profile.raidRepeatStatus(a.p,p2)=="reserved")
-- Death/leave freezes synchronously; another pilot cannot pick before durable release.
Raid.pvpDefeat(w,a);assert(w.raid.pending[1] and w.raid.state.containers[1].state=="held" and not a.raidOptIn and not w.raid.markers[1]);there(b,w.raid.origin);w:command(b,"raidPick",1);assert(w.raid.state.containers[1].state=="held")
Raid.step(w,0);flush();assert(w.raid.state.containers[1].state=="available" and Profile.raidRepeatStatus(a.p,p2)=="released" and w.raid.markers[1]);there(b,w.raid.markers[1]);w:command(b,"raidPick",1);assert(w.raid.state.containers[1].holder==b.raidHolder)
-- Late banking after admission closure is allowed; others expire. Legacy blueprint intact.
wall=w.raid.issuedAt+601;Raid.step(w,0);assert(not w:snapshot(b).raid.admissionOpen and w.raid.state.containers[1].state=="held" and not w.raid.markers[2]);local lateMoney=b.p.credits;w:dock(b);w:command(b,"raidSell",1);assert(b.p.credits==lateMoney+150 and b.p.raidLedger.firstReceipt=='raid:old:1')
assert(Storage.save(pb,b.p,true));w.players[b.id]=nil;local rejoin={UserId=32};local restored=assert(Storage.load(rejoin));assert(restored.version==3 and restored.completed['raid:old:1'] and restored.raidLedger.firstReceipt=='raid:old:1' and restored.credits==lateMoney+150)
Raid.step(w,0);assert(w.raid.id~=second and not w.raid.spawned)
-- An old receipt cannot be reserved or sold after the admission interval/prune (even on same account).
assert(Storage.raidTransition(pa,a.p,"reserve",p1,"space")=="rejected")
-- Previously acquired lease disappears before a deferred release can run.
-- Keep old GUID/token frozen, then permanently retire it after admission, never re-expose.
there(a,cfg.arena.staging);w:command(a,"raidArena",1);local third=issue();there(a,w.raid.markers[1]);w:command(a,"raidPick",1);local orphan=receipt(1);assert(Profile.raidRepeatStatus(a.p,orphan)=="reserved")
Raid.pvpDefeat(w,a);w.players[a.id]=nil;assert(Storage.save(pa,a.p,true));Raid.step(w,0);flush();assert(w.raid.pending[1] and w.raid.pending[1].frozen and not w.raid.markers[1])
wall=w.raid.issuedAt+601;Raid.step(w,0);assert(w.raid.id~=third and not w.raid.state and not w.raid.spawned)
local rejoinA={UserId=31};local restoredA=assert(Storage.load(rejoinA));assert(Profile.raidRepeatStatus(restoredA,orphan)=="released" and restoredA.credits==money+600)
print("PASS V2 actual modules: legacy V1→V3, lost reserve/sale ACK, four banked, rolling quota, distinct repeat event, deferred drop, late sale, rejoin, old receipt denied, detached expired token retired")`;
const source=shim.replace('--MODULES--',()=>modules+'do\n'+body.replace('--STORAGE--',()=>read('src/Server/Storage.lua'))+'\nend\n');
const vm=await LuauState.createAsync();try{const out=await vm.loadstring(source,'raid-repeat',true)();console.log(out.join(' '))}catch(e){const line=Number(String(e).match(/\]:(\d+):/)?.[1]);if(line)console.error(source.split('\n').slice(line-2,line+1).join('\n'));throw e}finally{vm.destroy()}
