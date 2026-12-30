// Offline actual World/Combat/Flight/Collisions/Atlas. No Studio or saves.
// node qa/fixtures/pirate-encounters.mjs [candidate-root] [World.lua override] [place.rbxlx]
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync,readdirSync,existsSync} from 'node:fs'
import {join,dirname,resolve,isAbsolute} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url)),root=resolve(here,'../..')
const base=resolve(process.argv[2]||root), worldFile=resolve(process.argv[3]||join(base,'src/Server/World.lua'))
let place
if(process.argv[4]) place=isAbsolute(process.argv[4])?process.argv[4]:resolve(base,process.argv[4])
else {
    const matches=readdirSync(base,{withFileTypes:true}).filter(x=>x.isFile()&&x.name.toLowerCase().endsWith('.rbxlx'))
    assert.equal(matches.length,1,'Specify exact place when candidate has more/less than one rbxlx')
    place=join(base,matches[0].name)
}
const require=createRequire(import.meta.url)
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[here,base,join(base,'qa')]})))
const read=f=>readFileSync(join(base,f),'utf8').replace(/\r\n/g,'\n')
const station=execFileSync(process.env.PYTHON||'python',['-B',join(base,'qa/fixtures/station.py'),place],{encoding:'utf8',windowsHide:true})
const shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station)
let mods=String.raw`
local os=table.clone(os)
local clock=300
os.time=function()return clock end
local task={spawn=function(fn)fn()end,defer=function(fn)fn()end,wait=function()end}
`
const shared=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','UpgradeTree','Atlas','Chapter','DebrisField']
if(existsSync(join(base,'src/Shared/PortHubGeometry.lua'))) shared.push('PortHubGeometry')
if(existsSync(join(base,'src/Shared/TycoonDeliveryRules.lua'))) shared.push('TycoonDeliveryRules')
for(const n of [...shared,'Profile','Obstacles','Flight','Collisions','StationProduction',...(existsSync(join(base,'src/Server/TycoonManual.lua'))?['TycoonManual']:[]),'Raid','Combat','World']){
    mods+='modules.'+n+'=(function()\n'+(n==='World'?readFileSync(worldFile,'utf8'):read('src/'+(shared.includes(n)?'Shared':'Server')+'/'+n+'.lua'))+'\nend)()\n'
}
const body=String.raw`
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local V=Vector3.new
local function new(system)
    return World.network()[system]
end
local function pilot(w,id,ship,pos,travel)
    local p=Profile.new();p.system=w.system.id;p.sail=true;p.seen.lab=true;p.seen.jade=true
    p.ship=ship or 5;p.owned[tostring(p.ship)]=true
    local s=w:add(id,"test"..id,p,"session")
    s.mode="space";s.pos=pos;s.vel=travel and V(0,0,85) or Vector3.zero;s.input={};s.grace=0
    return s
end
local function cap(w)
    local active=0
    for _,e in ipairs(w.enemies) do if e.hp>0 and not e.spec.raid and A.patrols[e.spec.zone].optional then active+=1 end end
    return active
end
local function zoneByRisk(system,risk)
    for i,z in ipairs(A.patrols) do
        if z.system==system and z.risk==risk and not A.protected(A.systems[system],z.pos) then return i,z end
    end
    error("no eligible zone")
end
local function step(w,seconds)
    for _=1,math.floor(seconds*30+.5) do w:step(1/30) end
end
-- Story mission scan via actual existing World use command, not a forged
-- objective or automatic credit. Warning can be avoided by actual escape.
for _,index in ipairs({2,3}) do
    local row=A.rareEvents[index];clock=row.offset
    local w=new(row.system)
    local s=pilot(w,10,5,row.pos,false)
    assert(not A.protected(w.system,s.pos))
    w:command(s,"use",0)
    assert(s.rare and s.rare.index==index and s.rare.stage=="scan","existing mission scan failed")
    w:step(1/30)
    assert(w.extraEncounter and w.extraEncounter.kind=="mission" and w.extraEncounter.zone==row.zone)
    local e=w.extraEncounter
    local snap=w:snapshot(s)
    assert(snap.extraEncounter and snap.extraEncounter.warning==5 and not snap.extraEncounter.active)
    assert(not e.slot and not e.spawned)
    local before=s.p.credits
    s.pos=w.system.byId.port.pos;s.vel=Vector3.zero;s.input={}
    w:step(1/30)
    assert(not w.extraEncounter and s.p.credits==before and not s.p.completed["rare:"..row.id])
    -- New exact pilot cannot immediately retrigger the same mission window.
    w.players[s.id]=nil
    local again=pilot(w,10,5,row.pos,false)
    w:command(again,"use",0)
    w.time=180.5
    w:step(1/30)
    assert(not w.extraEncounter and w.extraMissionWindow[row.id]~=nil)
end
-- Remaining near each scripted optional scan allows an actual extra slot
-- to approach, then existing completion/retreat remains untouched.
for _,index in ipairs({2,3}) do
    local row=A.rareEvents[index];clock=row.offset
    local w=new(row.system)
    local s=pilot(w,11,5,row.pos,false);s.hp=100000
    w:command(s,"use",0);w:step(1/30)
    local event=w.extraEncounter
    assert(event and event.kind=="mission")
    for i=1,1300 do
        w:step(1/30)
        if event.spawned then break end
        assert(w.extraEncounter==event,"scripted reserve never arrived")
    end
    assert(event.spawned and w.enemies[event.slot].spec.bountyKey)
    assert((w.enemies[event.slot].pos-s.pos).Magnitude>=3050)
    assert(s.rare and s.rare.stage=="scan","extra altered original scan")
    w:command(s,"use",0)
    assert(s.rare and s.rare.stage=="return" and s.nav==row.retreat)
    local before=s.p.credits
    s.nav=nil;s.pos=w.system.byId[row.retreat].pos;s.vel=Vector3.zero
    w:command(s,"use",0)
    assert(s.p.completed["rare:"..row.id] and s.p.credits==before+row.reward)
    w:command(s,"use",0)
    assert(s.p.credits==before+row.reward,"extra duplicated existing mission reward")
end
-- Deterministic unsuccessful roll consumes one sampling interval; no
-- per-frame rerolls or reward. Starter alone and protected travel never roll.
do
    local id,z=zoneByRisk("rune",3);local w=new("rune")
    local s=pilot(w,20,1,z.pos,true);w.extraSeed=1
    w:step(1/30);assert(not w.extraEncounter and not w.extraNextRoll)
    w.players[s.id]=nil
    local p=pilot(w,21,5,w.system.byId.port.pos,true);w:step(1/30)
    assert(not w.extraEncounter and not w.extraNextRoll)
    p.pos=z.pos;p.vel=V(0,0,85);w.extraSeed=10000;w.time=1.1;w:step(1/30)
    assert(not w.extraEncounter and w.extraNextRoll>w.time+50)
    local seed=w.extraSeed
    step(w,2);assert(w.extraSeed==seed and not w.extraEncounter)
end
-- Genuine random success and actual existing reserve spawn out of view.
do
    local id,z=zoneByRisk("rune",3);local w=new("rune")
    local s=pilot(w,30,5,z.pos,true);w.extraSeed=1
    -- Health only is elevated in this fixture to avoid an incidental
    -- ordinary-wave defeat during the wait; real ship stats remain intact.
    s.hp=100000
    local peer=pilot(w,31,5,w.system.byId.port.pos,false)
    peer.mode="dock"
    local before=s.p.credits
    w:step(1/30)
    local event=w.extraEncounter
    assert(event and event.kind=="random" and event.zone==id and event.readyAt>w.time+4.9)
    assert(not w:snapshot(peer).extraEncounter)
    step(w,4)
    assert(w.extraEncounter==event and not event.spawned and not event.slot)
    for i=1,1300 do
        w:step(1/30)
        assert(cap(w)<=A.optionalCap(1),"extra exceeded ordinary global cap")
        if event.spawned then break end
        assert(w.extraEncounter==event,"extra expired without existing slot spawn")
    end
    assert(event.spawned and event.slot)
    local npc=w.enemies[event.slot]
    assert(npc.hp>0 and npc.spec.reserve and npc.spec.bountyKey and npc.inbound)
    assert((npc.pos-s.pos).Magnitude>=3050,"extra spawned inside view envelope")
    for _,site in ipairs(w.system.sites) do if site.id=="port" or site.to then
        assert((npc.pos-site.pos).Magnitude>=math.max(3000,site.radius+2500))
    end end
    assert(s.p.credits==before,"spawn minted credits")
    -- Starter arrives during the extra: no extra attack or target lock;
    -- the normal wave remains untouched.
    local weak=pilot(w,32,1,z.pos,false)
    w:step(1/30)
    assert(not w.extraEncounter and npc.leaving,"starter did not abort extra")
    assert(w.extraCooldownUntil>w.time)
    local cooldown=w.extraCooldownUntil
    -- Rejoin and movement cannot reset shared server cooldown.
    w.players[s.id]=nil;w.players[weak.id]=nil
    local fresh=pilot(w,30,5,z.pos,true);w.extraSeed=1;w:step(1/30)
    assert(not w.extraEncounter and w.extraCooldownUntil==cooldown and fresh.p.credits==before)
end
-- Two eligible pilots retain the ordinary first party reserve; the extra
-- chooses one distinct unused rank and never exceeds shared optional cap.
do
    local id,z=zoneByRisk("rune",3);local w=new("rune")
    local a=pilot(w,35,5,z.pos,true);a.hp=100000
    local b=pilot(w,36,5,z.pos+V(0,0,350),false);b.hp=100000
    w.extraSeed=1;w:step(1/30)
    local event=w.extraEncounter;assert(event)
    for _=1,1300 do
        w:step(1/30)
        assert(cap(w)<=A.optionalCap(2))
        if event.spawned then break end
    end
    assert(event.spawned)
    local e=w.enemies[event.slot]
    assert(e.spec.reserve>1,"extra displaced normal first party reserve")
    assert((e.pos-a.pos).Magnitude>=3050 and (e.pos-b.pos).Magnitude>=3050)
end
-- Shared existing bounty key is honored on actual Combat.fire defeat.
do
    local id,z=zoneByRisk("rune",3);local w=new("rune");local s=pilot(w,40,5,z.pos,true);s.hp=100000;w.extraSeed=1
    w:step(1/30);local event=w.extraEncounter
    for _=1,1300 do w:step(1/30);if event.spawned then break end end
    assert(event.spawned)
    local npc=w.enemies[event.slot]
    local key=tostring(npc.spec.bountyKey)
    s.p.bounties[key]=clock+900
    local credits,kills=s.p.credits,s.p.kills
    npc.pos=z.pos;npc.hp,npc.shield,npc.armor=1,0,0
    s.pos=z.pos+V(0,0,-80);s.dir=(npc.pos-s.pos).Unit;s.input={time=w.time,fire=true};s.fire=0;s.energy=100
    modules.Combat.fire(w,s)
    assert(npc.hp<=0 and s.p.credits==credits and s.p.kills==kills,"shared cooldown bypassed by extra slot")
    w:step(1/30);assert(not w.extraEncounter)
end
print("PASS optional pirate encounters: both legitimate mission warnings and actual reserve spawns/retreat/reward, safe abort and window dedupe, starter/safe exclusion, deterministic 60s sample, one distant existing reserve under cap, shared cooldown/rejoin, abort on weak player, no duplicate bounty")
`
const vm=await LuauState.createAsync()
try {
    const src=shim.replace('--MODULES--',()=>mods+body)
    const result=await vm.loadstring(src,'PirateEncounters',true)()
    console.log(result.join(' '));assert(result.join(' ').includes('PASS'))
} finally {vm.destroy()}
