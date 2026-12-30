import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
import {readFileSync as read,existsSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'
const [b,d]=process.argv.slice(2).map(x=>resolve(x))
const req=createRequire(join(b,'qa/run.mjs'))
const {LuauState}=await import(pathToFileURL(req.resolve('luau-web')))
const vm=await LuauState.createAsync()
const code=p=>read(p,'utf8').replace(/\r\n/g,'\n')
const source=p=>code(existsSync(join(d,p))?join(d,p):join(b,p))
try {
 const station=execFileSync('python',['-B',join(b,'qa/fixtures/station.py'),join(b,'source/fixtures/world.xml')],{encoding:'utf8',windowsHide:true})
 const shim=code(join(b,'qa/fixtures/flight-shim.lua')).replace('--STATION--',()=>station)
 let modules=''
 const shared=['SettlementRules','StationPilotRules','PilotRaidRules','RaidRepeatPolicy','Atlas','Chapter','DebrisField']
 if([d,b].some(x=>existsSync(join(x,'src/Shared/PortHubGeometry.lua')))) shared.push('PortHubGeometry')
 if([d,b].some(x=>existsSync(join(x,'src/Shared/TycoonDeliveryRules.lua')))) shared.push('TycoonDeliveryRules')
 for(const name of [...shared,'Profile','Obstacles','Collisions','Flight','StationProduction',...([d,b].some(x=>existsSync(join(x,'src/Server/TycoonManual.lua')))?['TycoonManual']:[]),'Raid','Combat','World']){
   const dir=shared.includes(name)?'Shared':'Server'
   modules+='modules.'+name+'=(function()\n'+source('src/'+dir+'/'+name+'.lua')+'\nend)()\n'
 }
 const body=String.raw`
 local A,R,Profile,World=modules.Atlas,modules.SettlementRules,modules.Profile,modules.World
 local cfg=A.settlement
 local sys=A.systems[cfg.system]
 local survey,terminal=cfg.projects.survey.course,cfg.projects.terminal.course
 assert(survey.id=="stationSurvey" and survey.index==105 and terminal.id=="stationTerminal" and terminal.index==106)
 assert(survey.pos==cfg.projects.survey.pos and terminal.pos==cfg.projects.terminal.pos)
 for _,site in ipairs({survey,terminal}) do
    assert(sys.courses[site.index]==site and sys.byId[site.id]==site)
    assert(A.arrivalRadius(site)<=site.radius)
    assert(not table.find(sys.sites,site),"project must not clutter ordinary map")
    for id,other in pairs(A.systems) do if id~=cfg.system then assert(other.courses[site.index]==nil) end end
 end
 assert(#sys.sites==6)
 for i,id in ipairs({"port","gate","logistics","research","engineering","arenaStaging"}) do
    assert(sys.sites[i].id==id and sys.courses[i]==sys.sites[i])
 end
 local maxDistance,maxTime,passed=0,0,0
 local function pilot(ship)
    local p=Profile.new()
    p.system=cfg.system;p.sail=true;p.seen.lab=true;p.seen.jade=true;p.seen.echo=true;p.beacons=#A.beacons
    p.chapter2.done={C01=true,C03=true};p.credits=50000
    p.ship=ship;p.owned[tostring(ship)]=true
    if ship==2 then p.level.speed=A.maxLevel(A.modules[3],ship) end
    return p
 end
 local function fly(w,s,site)
    w:command(s,"nav",site.index);assert(s.nav==site.id,"route rejected "..site.id)
    local limit=math.ceil(30*(2*(s.pos-site.pos).Magnitude/A.cruise(s.stats.speed,s.p.sail)+25))
    for i=1,limit do
      w:step(1/30)
      assert(s.mode~="down" and not s.impactAt,"impact on "..site.id)
      if not s.nav then
        local d=(s.pos-site.pos).Magnitude
        assert(d<=site.radius and s.vel.Magnitude<=A.surveySpeed,"outside project radius or moving")
        maxDistance=math.max(maxDistance,d);maxTime=math.max(maxTime,i/30)
        passed+=1;return
      end
    end
    error("route stalled "..site.id)
 end
 for district=1,#cfg.districts do
    for _,ship in ipairs({1,2}) do
      local p=pilot(ship)
      local w=World.new(cfg.system)
      local s=w:add(1,"pilot",p,"session")
      local cash=p.credits
      w:command(s,"launch");w:command(s,"nav",survey.index);assert(not s.nav,"unowned project course")
      w:command(s,"nav",terminal.index);assert(not s.nav)
      fly(w,s,sys.byId.port);assert(s.mode=="dock")
      w:command(s,"settlementBuy",district);assert(R.level(p)==1 and p.credits==cash-R.levels[1].price)
      w:command(s,"launch")
      w:command(s,"nav",terminal.index);assert(not s.nav,"future project course")
      w:command(s,"settlementProject",1);assert(not p.completed[R.projects[1].receipt],"direct remote receipt")
      -- Current district marker alone was the original bug: F there does not count.
      if district==1 then s.pos=cfg.districtById.research.pos+Vector3.new(0,0,-180);s.vel=Vector3.zero;w:command(s,"use");assert(not p.completed[R.projects[1].receipt]) end
      -- Flight approaches the exact project from the old marker.
      fly(w,s,survey)
      assert(not p.completed[R.projects[1].receipt],"navigation must not auto-grant")
      w:command(s,"use");assert(p.completed[R.projects[1].receipt]==true)
      w:command(s,"nav",survey.index);assert(not s.nav,"completed project course")
      fly(w,s,sys.byId.port);assert(s.mode=="dock")
      w:command(s,"settlementStage",2);assert(R.level(p)==2)
      w:command(s,"launch")
      fly(w,s,terminal)
      w:command(s,"use");assert(s.stationScan and not p.completed[R.projects[2].receipt])
      w:command(s,"use");assert(not p.completed[R.projects[2].receipt],"timer bypass")
      w:command(s,"nav",terminal.index);w:step(1/30);assert(not s.stationScan and not s.nav,"navigation interrupts scan");w:command(s,"use");assert(s.stationScan)
      for _=1,math.ceil(R.projects[2].seconds*30)-1 do w:step(1/30) end
      w:command(s,"use");assert(not p.completed[R.projects[2].receipt],"early completion")
      for _=1,3 do w:step(1/30) end
      w:command(s,"use");assert(p.completed[R.projects[2].receipt]==true and not s.stationScan)
      fly(w,s,sys.byId.port);assert(s.mode=="dock")
      w:command(s,"settlementStage",3);assert(R.level(p)==3)
      assert(p.credits==cash-R.levels[1].price-R.levels[2].price-R.levels[3].price,"price changed")
    end
 end
 -- Revoke profile eligibility while en route: no stale course remains.
 local p=pilot(1);local w=World.new(cfg.system);local s=w:add(2,"pilot",p,"session")
 w:command(s,"settlementBuy",1);w:command(s,"launch");w:command(s,"nav",survey.index);assert(s.nav==survey.id)
 p.chapter2.done.C03=nil;w:step(1/30);assert(not s.nav)
 return "PASS project courses, 3 districts x 2 hulls, F and timer, legacy route IDs, authorization, cash",passed,maxDistance,maxTime
 `
 console.log(...await vm.loadstring(shim.replace('--MODULES--',()=>modules+'do\n'+body+'\nend'),'Station project routes',true)())
} finally {vm.destroy()}
