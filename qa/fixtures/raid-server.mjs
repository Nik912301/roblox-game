import {ashFlags} from './ash-flags.mjs'
// Synthetic actual server modules, no Roblox services, no real data, no production flags.
// node qa/fixtures/raid-server.mjs [base] [server-draft] [geo-draft]
import {createRequire} from 'node:module'; import {readFileSync,existsSync} from 'node:fs'; import {dirname,join,resolve} from 'node:path'; import {fileURLToPath,pathToFileURL} from 'node:url'; import {execFileSync} from 'node:child_process'; import {strict as assert} from 'node:assert';
const here=dirname(fileURLToPath(import.meta.url)), base=resolve(process.argv[2]||join(here,'../..')), draft=process.argv[3]&&resolve(process.argv[3]), geo=process.argv[4]&&resolve(process.argv[4]);
const req=createRequire(join(base,'qa/run.mjs')); const {LuauState}=await import(pathToFileURL(req.resolve('luau-web',{paths:[join(base,'qa'),join(base,'.local/qa')]})));
function read(n){for(const dir of [draft,geo,base])if(dir&&existsSync(join(dir,n)))return readFileSync(join(dir,n),'utf8').replace(/\r\n/g,'\n');throw Error('Missing '+n)}
const station=execFileSync('python',['-B',join(base,'qa/fixtures/station.py'),join(base,'source/fixtures/world.xml')],{encoding:'utf8',windowsHide:true});
const shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station);
const storage=read('src/Server/Storage.lua');
function sources(enabled){let code=''; for(const name of ['SettlementRules','PilotRaidRules','Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','Raid','Combat','World']){const dir=['SettlementRules','PilotRaidRules','Atlas','Chapter','DebrisField'].includes(name)?'Shared':'Server';let s=read('src/'+dir+'/'+name+'.lua'); if(name==='Atlas'){
    if(enabled) s=s.replace('enabled=false,id="outlands"','enabled=true,id="outlands"')
    if(enabled) assert(s.includes('enabled=true,id="outlands"'))
    s=ashFlags(s,enabled)
} code+='modules.'+name+'=(function()\n'+s+'\nend)()\n'}return code;}
const disabled=String.raw`
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
assert(not A.raid.enabled and not A.systems.cinderReach and not A.systems.nacre.byId.raidGate)
local p=Profile.new(); p.completed["raid:old-event:1"]=true; p.system="cinderReach"; p.sail=true
p=Profile.read(p);assert(p.system=="nacre" and p.completed["raid:old-event:1"] and Profile.raidCount(p)==1)
local world=World.network().nacre;local s=world:add(1,"pilot",p,"session");local cash=p.credits
world:command(s,"raidEnter",1);world:command(s,"raidArena",1);world:command(s,"raidSell",1);assert(not world:snapshot(s).raid and p.credits==cash)
assert(A.pvpSector(A.systems.rune,A.patrols[10].pos)~=nil,"old Rune PvP changed")
print("PASS disabled raid and saved receipt restoration; old Rune PvP remains")`;
const enabled=String.raw`
local A,Profile,World,Combat,Raid,Rules=modules.Atlas,modules.Profile,modules.World,modules.Combat,modules.Raid,modules.PilotRaidRules
local cfg=A.raid;assert(cfg.enabled and cfg.arena.enabled)
local function eligible()
 local p=Profile.new();p.sail=true;p.seen.lab=true;p.seen.jade=true;p.seen.echo=true;p.beacons=#A.beacons
 p.credits=5000;p.chapter2.choice="artel";for i=1,10 do p.chapter2.done[string.format("C%02d",i)]=true end
 p=Profile.read(p);assert(A.raidAccess(p));return p
end
local records={};local Http={n=0};function Http:GenerateGUID() self.n+=1;return "raidguid-"..self.n end
local db={};local staleRead=nil;local lost=false;local throwLost=false;local hold=false;local heldOnce=false;local readBlocked=false
function db:GetAsync(key) if readBlocked then return nil end return copy(staleRead or records[key]) end
function db:UpdateAsync(key,fn)
 local value=fn(copy(records[key]));if not value then return nil end
 value=fn(copy(records[key]));if not value then return nil end
 if hold and not heldOnce then heldOnce=true; coroutine.yield() end
 records[key]=copy(value)
 if throwLost then error("synthetic lost acknowledgement") end
 if lost then return nil end
 return copy(value)
end
local services={HttpService=Http,RunService={IsStudio=function() return false end},DataStoreService={GetDataStore=function() return db end}}
game.GetService=function(_,k)return services[k] end;game.GameId=1;game.JobId="mock"
local task={wait=function() end,spawn=function(fn)fn()end};local function warn()end
local Storage=(function()
--STORAGE--
end)()
local network=World.network();local nacre,w=network.nacre,network.cinderReach;assert(w.raid and w.raid.id and not w.raid.spawned)
local function cloud(id)
 records["u"..id]={owner="",expires=0,data=eligible()}
 local player={UserId=id};local p=assert(Storage.load(player));local s=nacre:add(id,"pilot"..id,p,"cloud")
 s.raidPort=function(receipt)return Storage.raidSale(player,p,receipt,s.mode)end;s.claimPending=function()return Storage.claimPending(player)end
 return s,player
end
local function there(s,pos) s.mode="space";s.pos=pos;s.vel=Vector3.zero;s.nav=nil;s.input={};s.grace=0 end
local function enter(s)
 there(s,cfg.entry.pos);nacre:command(s,"use");assert(s.world==nacre and nacre:snapshot(s).raidEnterReady)
 s.vel=Vector3.new(0,0,20);nacre:command(s,"raidEnter",1);assert(s.world==nacre);s.vel=Vector3.zero
 nacre:command(s,"raidEnter",1);assert(s.world==w and not nacre.players[s.id] and A.protected(w.system,s.pos))
end
local a,pa=cloud(31);local b,pb=cloud(32);local acash,bcash=a.p.credits,b.p.credits
local locked=nacre:add(33,"locked",Profile.new(),"session");there(locked,cfg.entry.pos);nacre:command(locked,"raidEnter",1);assert(locked.world==nacre)
enter(a);enter(b);assert(not a.raidOptIn and not b.raidOptIn)
w:command(a,"raidArena",1);assert(not a.raidOptIn,"not staging")
there(a,cfg.arena.staging);w:command(a,"raidArena",1);assert(a.raidOptIn and a.raidHolder)
Raid.step(w,0);assert(w.raid.spawned and w.raid.npc.hp>0)
local e=w.raid.npc;for _,s in pairs(w.players)do if s.mode=="space" then assert((s.pos-e.pos).Magnitude>=cfg.convoy.spawnDistance)end end
local origin=e.pos;Raid.step(w,.05);assert((e.pos-origin).Magnitude>0 and A.pvpSector(w.system,e.pos)==cfg.arena)
w:step(.03);assert(e.hp>0 and w.raid.npc==e)
-- One bounded, announced abstract defense. No harm without active consent; no new actors.
local originalTime=w.time;local count=#w.enemies;local savedA={hp=a.hp,shield=a.shield,armor=a.armor,ore=a.p.ore,credits=a.p.credits};local savedB=b.hp+b.shield+b.armor
there(b,e.pos+Vector3.new(0,0,20));there(a,cfg.arena.staging);Combat.raidDefense(w);assert(not e.raidAlert and b.hp+b.shield+b.armor==savedB)
there(a,e.pos+Vector3.new(0,0,80));a.grace=w.time+1;Combat.raidDefense(w);assert(not e.raidAlert);a.grace=0
Combat.raidDefense(w);assert(e.raidAlert and e.raidAlert.pilot==a and a.hp+a.shield+a.armor==savedA.hp+savedA.shield+savedA.armor)
w.time=e.raidAlert.untilAt-.01;Combat.raidDefense(w);assert(e.raidAlert and a.hp==savedA.hp and a.shield==savedA.shield)
there(a,cfg.arena.staging);w.time+=.02;Combat.raidDefense(w);assert(not e.raidAlert and a.hp==savedA.hp and a.shield==savedA.shield,"safe exit cancels defense")
there(a,e.pos+Vector3.new(0,0,80));w.time=e.raidReady-.01;Combat.raidDefense(w);assert(not e.raidAlert);w.time+=.02;Combat.raidDefense(w);assert(e.raidAlert)
-- Even if the same account reconnects, old actor reference cannot hit the new actor.
local oldActor=a;w.players[a.id]=nil;w.time=e.raidAlert.untilAt;Combat.raidDefense(w);assert(not e.raidAlert and a.hp==savedA.hp and a.shield==savedA.shield);w.players[a.id]=oldActor
w.time=e.raidReady;Combat.raidDefense(w);assert(e.raidAlert and e.raidAlert.pilot==a);w.time=e.raidAlert.untilAt;Combat.raidDefense(w);assert(not e.raidAlert and a.hp+a.shield+a.armor==savedA.hp+savedA.shield+savedA.armor-24 and b.hp+b.shield+b.armor==savedB)
Combat.raidDefense(w);assert(a.hp+a.shield+a.armor==savedA.hp+savedA.shield+savedA.armor-24,"no duplicate effect")
a.hp,a.shield,a.armor=1,0,0;a.p.ore=13;w.time=e.raidReady;Combat.raidDefense(w);w.time=e.raidAlert.untilAt;Combat.raidDefense(w);assert(a.mode=="down" and a.p.ore==13 and a.p.credits==savedA.credits and not a.raidOptIn and not w.raid.state and #w.enemies==count)
a.hp,a.shield,a.armor=savedA.hp,savedA.shield,savedA.armor;a.p.ore=savedA.ore;a.rescuedOre=nil;there(a,cfg.arena.staging);w:command(a,"raidArena",1);assert(a.raidOptIn)
w.time=originalTime;e.raidReady,e.raidAlert=nil,nil
local Collision=modules.Collisions
local ep,ev=e.pos,e.vel
-- Even a swept fatal contact from an unauthorized pilot cannot touch the raid convoy.
local function cross(s,position)
    there(s,position+Vector3.new(0,0,20));s.previous=position-Vector3.new(0,0,20);s.vel=Vector3.new(0,0,500);e.previous=e.pos;e.vel=Vector3.zero
end
local eh,es,ea=e.hp,e.shield,e.armor
cross(b,ep);local bp=b.pos;local bv=b.vel;Collision.ships(w);assert(e.pos==ep and e.hp==eh and e.shield==es and e.armor==ea and b.pos==bp and b.vel==bv,"non-consenting raid contact")
-- A consented pilot outside the contest (safe staging) is also ghosted.
local safep=cfg.arena.staging; e.pos=safep; cross(a,safep); local ap=a.pos;Collision.ships(w);assert(e.pos==safep and a.pos==ap and e.hp==eh and e.shield==es and e.armor==ea,"safe staging must remain protected")
-- Real contest contact may hurt/displace both participants, but cannot retire the event or mint cargo.
e.pos=ep;cross(a,ep);local ah,ash,aa=a.hp,a.shield,a.armor;Collision.ships(w);assert(e.hp==1 and e.shield==0 and e.armor==0 and a.mode=="down" and not w.raid.state,"consented collision cannot open or deny raid cargo")
Raid.step(w,0);assert(not w.raid.retired and not w.raid.state)
a.hp,a.shield,a.armor=ah,ash,aa;a.mode="space";a.impactAt=nil;e.pos,e.previous,e.vel,e.hp,e.shield,e.armor=ep,ep,ev,eh,es,ea;e.impactAt=nil
there(b,e.pos+Vector3.new(0,0,-80));b.dir=(e.pos-b.pos).Unit;b.input={fire=true,time=w.time};b.fire=0;local hp=e.hp+e.shield+e.armor
Combat.fire(w,b);assert(e.hp+e.shield+e.armor==hp,"no non-consensual raid damage")
there(a,e.pos+Vector3.new(0,0,-80));a.dir=(e.pos-a.pos).Unit;a.input={fire=true,time=w.time};a.fire=0;e.hp,e.shield,e.armor=1,0,0
Combat.fire(w,a);assert(w.raid.state and Rules.snapshot(w.raid.state).available==4 and a.p.credits==acash and a.p.kills==0)
local rev=w.raid.state.revision; Raid.finish(w,e);assert(w.raid.state.revision==rev and Rules.snapshot(w.raid.state).available==4)
there(a,w.raid.markers[1]);w:command(a,"raidPick",1);assert(w.raid.state.containers[1].holder==a.raidHolder and #w:snapshot(a).raid.held==1)
there(a,w.raid.markers[2]);w:command(a,"raidPick",2);assert(w.raid.state.containers[2].state=="available","one slot")
there(b,cfg.arena.staging);w:command(b,"raidArena",1);assert(b.raidOptIn)
there(b,w.raid.origin+Vector3.new(0,0,20));there(a,w.raid.origin);assert(Combat.pvpPair(w,a,b));w:command(a,"raidArena",2);assert(a.raidOptIn)
w:command(b,"raidPick",1);assert(w.raid.state.containers[1].holder==a.raidHolder)
-- Actual fictional PvP defeat releases only the cargo token, not property/credits.
a.hp,a.shield,a.armor=1,0,0;b.pvpTarget=a;b.input={fire=true,time=w.time};b.fire=0
Combat.pvpFire(w,b);assert(a.mode=="down" and w.raid.state.containers[1].state=="available" and not a.raidOptIn and A.pvpSector(w.system,w.raid.markers[1])==cfg.arena)
assert(a.p.credits==acash and b.p.credits==bcash and a.p.owned["1"] and b.p.owned["1"])
rev=w.raid.state.revision;Raid.pvpDefeat(w,a);assert(w.raid.state.revision==rev)
there(b,w.raid.markers[1]);w:command(b,"use");assert(w.raid.state.containers[1].holder==b.raidHolder)
w:command(b,"raidSell",1);assert(b.p.credits==bcash and w.raid.state.containers[1].state=="held","not a safe dock")
w:dock(b);local receipt=Rules.receipt(w.raid.id,1);local previous=copy(records.u32)
-- Pause the live sale while the immutable token is reserved, simulate a disconnect, then lose the ACK.
hold=true;local co=coroutine.create(function()w:command(b,"raidSell",1)end);local ok,why=coroutine.resume(co);assert(ok,why);assert(coroutine.status(co)=="suspended" and w.raid.pending[1] and not w.raid.markers[1])
w:raidDisconnect(b);assert(w.raid.pending[1].releaseAt and w.raid.state.containers[1].state=="held")
-- A different actor cannot pick the frozen token; another token can progress.
there(a,cfg.arena.staging);a.hp=78;w:command(a,"raidArena",1);there(a,w.raid.origin);w:command(a,"raidPick",1);assert(w.raid.state.containers[1].state=="held")
there(a,w.raid.markers[2]);w:command(a,"raidPick",2);assert(w.raid.state.containers[2].holder==a.raidHolder)
staleRead=previous;lost=true;hold=false;ok,why=coroutine.resume(co);assert(ok,why);assert(coroutine.status(co)=="dead")
lost=false;staleRead=nil;assert(Storage.claimPending(pb) and w.raid.pending[1] and records.u32.data.completed[receipt] and not b.p.completed[receipt] and b.p.credits==bcash)
assert(Storage.resolveClaim(pb,b.p));Raid.step(w,0);assert(not w.raid.pending[1] and w.raid.state.containers[1].state=="sold" and not w.raid.markers[1] and b.p.credits==bcash+150)
assert(w.raid.state.containers[2].holder==a.raidHolder,"stale sale overwrote another token")
assert(Storage.save(pb,b.p,true));w.players[b.id]=nil;local rejoin={UserId=32};local restored=assert(Storage.load(rejoin));assert(restored.completed[receipt] and restored.credits==bcash+150 and Profile.raidCount(restored)==1)
local br=w:add(32,"rejoin",restored,"cloud");br.raidPort=function(r)return Storage.raidSale(rejoin,restored,r,br.mode)end
assert(not br.raidOptIn and #w:snapshot(br).raid.held==0)
-- Sell remaining three tokens with different pilots while preserving all four unique receipts.
w:dock(a);local savedPort=a.raidPort;a.raidPort=function()return "rejected" end;w:command(a,"raidSell",2);assert(not w.raid.pending[2] and w.raid.state.containers[2].holder==a.raidHolder and a.p.credits==acash);a.raidPort=savedPort;w:command(a,"raidSell",2);assert(a.p.credits==acash+150 and w.raid.state.containers[2].state=="sold")
w:command(a,"raidSell",2);assert(a.p.credits==acash+150)
there(a,w.raid.markers[3]);w:command(a,"raidPick",3);w:dock(a);w:command(a,"raidSell",3);assert(a.p.credits==acash+300)
there(a,w.raid.markers[4]);w:command(a,"raidPick",4);w:dock(a);w:command(a,"raidSell",4);assert(a.p.credits==acash+450 and Rules.snapshot(w.raid.state).soldValue==600 and w:snapshot(a).raid.status=="closed")
Raid.finish(w,e);assert(Rules.snapshot(w.raid.state).sold==4)
-- Fourth lifetime receipt can be banked on another unique event; fifth is rejected, even after load.
local otherNetwork=World.network();assert(otherNetwork.cinderReach.raid.id~=w.raid.id)
local fourth=Rules.receipt(otherNetwork.cinderReach.raid.id,1);assert(Storage.raidSale(pa,a.p,fourth,"dock")=="committed" and Profile.raidCount(a.p)==4 and a.p.credits==acash+600)
local fifth=Rules.receipt(otherNetwork.cinderReach.raid.id,2);assert(Storage.raidSale(pa,a.p,fifth,"dock")=="rejected" and a.p.credits==acash+600)
assert(Profile.raidCount(Profile.read(a.p))==4)
-- Old ordinary market, bought assets and remote receipt forgery never enter this path.
w:command(a,"raidSale",1);w:command(a,"sellGoods",1);assert(a.p.credits==acash+600 and a.p.owned["1"])
there(a,w.system.byId.gate.pos);w.time=math.max(w.time,a.nextJump);w:command(a,"use");assert(a.world==nacre and a.p.system=="nacre" and A.protected(nacre.system,a.pos) and not a.raidOptIn)
print("PASS first raid: bounded announced defense / opt-in / distant moving NPC / exact 4 tokens / no kill payout / safe pickup / PvP drop / concurrent sale reserve / stale ACK / rejoin / 600 purse and lifetime cap / safe exit")`;
const cases=process.argv[5]==='enabled'?[[true,enabled]]:process.argv[5]==='disabled'?[[false,disabled]]:[[false,disabled],[true,enabled]];
const vm=await LuauState.createAsync();try{for(const [flag,body] of cases){const source=shim.replace('--MODULES--',()=>sources(flag)+'do\n'+body.replace('--STORAGE--',()=>storage)+'\nend\n');try{const out=(await vm.loadstring(source,'raid-'+flag,true)()).join(' ');console.log(out);assert(out.includes('PASS'))}catch(e){const line=Number(String(e).match(/\]:(\d+):/)?.[1]);if(line)console.error('Luau fixture context:',source.split('\n').slice(line-2,line+1).join('\n'));throw e}}}finally{vm.destroy()}
