import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync as read,existsSync} from 'node:fs';import {join,resolve} from 'node:path';import {execFileSync} from 'node:child_process'
const [b,d]=process.argv.slice(2).map(x=>resolve(x));const req=createRequire(join(b,'qa/run.mjs'));const {LuauState}=await import(pathToFileURL(req.resolve('luau-web')));const vm=await LuauState.createAsync()
const code=p=>read(p,'utf8').replace(/\r\n/g,'\n');const source=p=>code(existsSync(join(d,p))?join(d,p):join(b,p))
try{
 const shim=code(join(b,'qa/fixtures/flight-shim.lua')).replace('--STATION--',()=>execFileSync('python',['-B',join(b,'qa/fixtures/station.py'),join(b,'source/fixtures/world.xml')],{encoding:'utf8',windowsHide:true}))
 let m='local oldTypeof=typeof; local function typeof(x) if getmetatable(x)==mt then return "Vector3" end return oldTypeof(x) end\nlocal task={defer=function(fn)fn()end,spawn=function(fn)fn()end,wait=function()end}\n'
 for(const n of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry','Profile','Obstacles','Collisions','Flight','StationProduction','FreightRoute','FreightEscort','TycoonManual','Raid','Combat','World','StationWalkRules','StationWalkController']){
 const dir=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry'].includes(n)?'Shared':'Server'; m+='modules.'+n+'=(function()\n'+source('src/'+dir+'/'+n+'.lua')+'\nend)()\n'}
 vm.loadstring(source('src/Server/Main.server.lua'),'Main compile',true)
 const body=String.raw`
 local A,R,P,W,Rules,C=modules.Atlas,modules.SettlementRules,modules.Profile,modules.World,modules.StationWalkRules,modules.StationWalkController
 local cfg=A.settlement;assert(cfg.walk==false)
 local w=W.new(cfg.system)
 local time,queue=0,{}
 local rooms,avatars=0,0
 local adapter={now=function()return time end,run=function(fn)table.insert(queue,fn)end}
 function adapter.connected(p)return p.connected end
 function adapter.createRoom(t) rooms+=1;return {ticket=t} end
 function adapter.destroyRoom(room) assert(not room.destroyed);room.destroyed=true;rooms-=1 end
 function adapter.spawnAvatar(p,room,t)
  if p.failSpawn then return nil end
  avatars+=1;local a={pos=t.center+Rules.spawn,alive=true};p.Character=a;return a
 end
 function adapter.destroyAvatar(p,a) if a then assert(not a.destroyed);a.destroyed=true;avatars-=1;if p.Character==a then p.Character=nil end end end
 function adapter.position(p,a) if a and a.alive and p.Character==a and not a.destroyed then return a.pos end end
 function adapter.teleport(p,a,pos) if not adapter.position(p,a) then return false end;a.pos=pos;return true end
 function adapter.move(p,a,dir) if not adapter.position(p,a) then return false end;a.direction=dir;return true end
 local c=C.new(adapter)
 local function flush() local fn=table.remove(queue,1);assert(fn);fn() end
 local function pilot(id,district)
  local p=P.new();p.system=cfg.system;p.sail=true;p.seen.lab=true;p.seen.jade=true;p.seen.echo=true;p.beacons=#A.beacons
  p.chapter2.done={C01=true,C03=true};p.credits=50000;p.ore=6;p.settlementDistrict=cfg.districts[district].id;p.completed[R.levels[1].receipt]=true
  local s=w:add(id,"pilot",p,"session")
  w:command(s,"tycoonFactory",1);assert(p.version==6 and p.tycoonFactoryEnabled and p.tycoon)
  s.tycoonWork=modules.TycoonManual.workNeeded();w:step(1/30);assert(#p.tycoon.stock==1 and p.tycoon.cycle==1)
  w:command(s,"launch");local plot=cfg.districts[district]
  s.pos=plot.pos+Vector3.new(0,0,-plot.stop);s.vel=Vector3.zero
  return {connected=true},s
 end
 local player,s=pilot(1,1)
 local other,t=pilot(2,2)
 local stock=s.p.tycoon.stock[1];local tycoon=s.p.tycoon;local parked=s.pos;local hp=s.hp;local armor=s.armor;local shield=s.shield;local energy=s.energy;local ore=s.p.ore;local cash=s.p.credits
 assert(not c:enter(player,s) and rooms==0)
 cfg.walk=true
 assert(c:snapshot(player,s).canEnter)
 s.tycoonQueued={};assert(not c:enter(player,s));s.tycoonQueued=nil;s.tycoonUncertain={};assert(not c:enter(player,s));s.tycoonUncertain=nil
 assert(c:handle(player,s,"stationWalkEnter",1));assert(s.mode=="walk" and rooms==1 and #queue==1)
 assert(c:snapshot(player,s).phase=="loading" and c:snapshot(player,s).canExit)
 assert(not c:enter(player,s))
 -- Walk mode is ignored by direct World input and all actual world steps.
 w:input(s,{1,0,0,0,false,true,true});w:command(s,"home")
 assert(not s.nav and not s.input.fire and c:handle(player,s,"repair",1))
 w:command(s,"tycoonLoad",1);w:command(s,"tycoonFactory",2);assert(c:handle(player,s,"tycoonLoad",1));assert(s.p.version==6 and s.p.tycoon==tycoon and s.p.tycoonFactoryEnabled)
 local otherPos=t.pos;w:command(t,"nav",w.system.byId.port.index)
 for _=1,20 do w:step(1/30) end
 assert((t.pos-otherPos).Magnitude>0 and s.pos==parked)
 assert(s.mode=="walk" and s.hp==hp and s.armor==armor and s.shield==shield and s.energy==energy)
 for _,obj in ipairs(w:contacts()) do assert(obj.id~="p"..s.id) end
 flush();assert(c:snapshot(player,s).active and avatars==1);local views=c:snapshot(player,s).views;assert(#views==1 and views[1].id=="hangar" and Rules.inside(s.stationWalkTicket.center,views[1].eye) and Rules.inside(s.stationWalkTicket.center,views[1].target));assert(#c:snapshot(other,t).views==0)
 local a=player.Character;local ticket=s.stationWalkTicket
 assert(c:handle(player,s,"stationWalkInput",{1,1}));c:tick(player,s,.033)
 assert(a.direction.Magnitude<=1.00001 and a.direction.Magnitude>.99)
 time+=.6;c:tick(player,s,.033);assert(a.direction.Magnitude==0)
 c:handle(player,s,"stationWalkInput",{0/0,1});c:tick(player,s,.033);assert(a.direction.Magnitude==0)
 -- Server displacement guard rejects within-room teleport, outside reset and wrong-room.
 a.pos=ticket.center+Vector3.new(30,3,20);c:tick(player,s,.033);assert((a.pos-(ticket.center+Rules.spawn)).Magnitude<.01)
 a.pos=ticket.center+Vector3.new(80,3,0);c:tick(player,s,.033);assert((a.pos-(ticket.center+Rules.spawn)).Magnitude<.01)
 a.pos=ticket.center+Rules.loadingConsole
 assert(not c:snapshot(player,s).canExit and c:snapshot(player,s).nearConsole and not c:snapshot(player,s).nearFactory)
 a.pos=ticket.center+Rules.factoryConsole;assert(c:snapshot(player,s).nearFactory and not c:snapshot(player,s).nearConsole and not c:snapshot(player,s).canExit);a.pos=ticket.center+Rules.loadingConsole
 c:handle(player,s,"stationWalkExit",1);assert(s.mode=="walk")
 a.pos=ticket.center+Rules.door
 assert(c:snapshot(player,s).canExit)
 c:handle(player,s,"stationWalkExit",1)
 assert(s.mode=="space" and s.pos==parked and rooms==0 and avatars==0 and not player.Character)
 assert(s.hp==hp and s.armor==armor and s.shield==shield and s.energy==energy and s.p.ore==ore and s.p.credits==cash and s.p.version==6 and s.p.tycoon==tycoon and s.p.tycoonFactoryEnabled and #s.p.tycoon.stock==1 and s.p.tycoon.stock[1]==stock)
 -- Cancel while LoadCharacterAsync-style operation is still pending.
 assert(c:enter(player,s));c:handle(player,s,"stationWalkExit",1)
 assert(s.mode=="space" and rooms==1 and not c:enter(player,s))
 flush();assert(not c:exists(player) and rooms==0 and avatars==0)
 -- Failed spawn and 20s timeout cleanly restore parked ship, then late load disposes.
 player.failSpawn=true;assert(c:enter(player,s));flush();assert(s.mode=="space" and rooms==0);player.failSpawn=nil
 assert(c:enter(player,s));time+=21;c:tick(player,s,.1);assert(s.mode=="space" and rooms==1);flush();assert(rooms==0 and avatars==0)
 -- Death/reset removes avatar, restores exact ship; disconnect during loading also cleans.
 assert(c:enter(player,s));flush();player.Character.alive=false;c:tick(player,s,.033);assert(s.mode=="space" and not c:exists(player) and rooms==0)
 assert(c:enter(player,s));c:remove(player);player.connected=false;flush()
 assert(s.mode=="space" and rooms==0 and avatars==0 and not c:exists(player))
 return "PASS staged flag off, true mock lifecycle, World freeze/contact exclusion, other pilot movement, input clamp/timeout, containment, door, no wallet/cargo/repair, async cancel/late spawn, failed spawn, timeout, death, disconnect"
 `
 console.log(...await vm.loadstring(shim.replace('--MODULES--',()=>m+'do\n'+body+'\nend'),'Station walk lifecycle',true)())
}finally{vm.destroy()}
