import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
import {readFileSync as read,existsSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'
const [b,d,rulesPath]=process.argv.slice(2).map(x=>resolve(x))
const req=createRequire(join(b,'qa/run.mjs'))
const {LuauState}=await import(pathToFileURL(req.resolve('luau-web')))
const vm=await LuauState.createAsync()
const code=p=>read(p,'utf8').replace(/\r\n/g,'\n')
const source=p=>code(existsSync(join(d,p))?join(d,p):join(b,p))
try {
 const station=execFileSync('python',['-B',join(b,'qa/fixtures/station.py'),join(b,'source/fixtures/world.xml')],{encoding:'utf8',windowsHide:true})
 const shim=code(join(b,'qa/fixtures/flight-shim.lua')).replace('--STATION--',()=>station).replace('--MODULES--','local oldTypeof=typeof; local function typeof(x) if getmetatable(x)==mt then return "Vector3" end return oldTypeof(x) end\n--MODULES--')
 let modules=''
 const shared=['SettlementRules','StationPilotRules','PilotRaidRules','RaidRepeatPolicy','Atlas','Chapter','DebrisField']
 if([d,b].some(x=>existsSync(join(x,'src/Shared/PortHubGeometry.lua')))) shared.push('PortHubGeometry')
 if([d,b].some(x=>existsSync(join(x,'src/Shared/TycoonDeliveryRules.lua')))) shared.push('TycoonDeliveryRules')
 for(const name of [...shared,'Profile','Obstacles','Collisions','Flight','StationProduction',...([d,b].some(x=>existsSync(join(x,'src/Server/TycoonManual.lua')))?['TycoonManual']:[]),'Raid','Combat','World']){
   const dir=shared.includes(name)?'Shared':'Server'
   modules+='modules.'+name+'=(function()\n'+(name==='StationPilotRules'?code(rulesPath):source('src/'+dir+'/'+name+'.lua'))+'\nend)()\n'
 }
 const body=String.raw`
 local A,R,C,Profile,World=modules.Atlas,modules.SettlementRules,modules.StationPilotRules,modules.Profile,modules.World
 local cfg=A.settlement
 local survey,terminal=cfg.projects.survey.course,cfg.projects.terminal.course
 local passes,maxDist=0,0
 local function pilot(ship,district)
    local p=Profile.new()
    p.system=cfg.system;p.sail=true;p.seen.lab=true;p.seen.jade=true;p.seen.echo=true;p.beacons=#A.beacons
    p.chapter2.done={C01=true,C03=true};p.credits=50000;p.settlementDistrict=cfg.districts[district].id
    p.ship=ship;p.owned[tostring(ship)]=true
    for _,level in ipairs(R.levels) do p.completed[level.receipt]=true end
    for _,project in ipairs(R.projects) do p.completed[project.receipt]=true end
    assert(R.level(p)==3)
    return p
 end
 local function rejected(w,s,site)
    assert(not s.nav)
    w:command(s,"nav",site.index)
    assert(not s.nav,"unauthorized "..site.id)
 end
 local function fly(w,s,site)
    w:command(s,"nav",site.index);assert(s.nav==site.id,"route rejected "..site.id)
    local limit=math.ceil(30*(2*(s.pos-site.pos).Magnitude/A.cruise(s.stats.speed,s.p.sail)+25))
    for _=1,limit do
      w:step(1/30)
      assert(s.mode~="down" and not s.impactAt,"impact on "..site.id)
      if not s.nav then
        local d=(s.pos-site.pos).Magnitude
        assert(d<=site.radius and s.vel.Magnitude<=A.surveySpeed,"outside arrival radius")
        maxDist=math.max(maxDist,d);passes+=1;return
      end
    end
    error("route stalled "..site.id)
 end
 local function advance(p,s,action,site,mode)
    local before=C.snapshot(p,tostring(s.id))
    local next,why=C.propose(p,tostring(s.id),action,before.revision,{actor=tostring(s.id),system=p.system,site=site,mode=mode,present=true,alive=true})
    assert(next and why=="proposed")
    p.stationPilot=next
 end
 for district=1,#cfg.districts do
    for _,ship in ipairs({1,2}) do
      local p=pilot(ship,district);local w=World.new(cfg.system);local s=w:add(1,"pilot",p,"session")
      local money=p.credits
      cfg.production=false
      w:command(s,"launch");rejected(w,s,survey);rejected(w,s,terminal)
      cfg.production=true
      rejected(w,s,terminal)
      s.stationProductionUncertain={revision=C.snapshot(p,"1").revision,hasClaim=false};rejected(w,s,survey);s.stationProductionUncertain=nil
      s.claimPending=function() return true end;rejected(w,s,survey);s.claimPending=nil
      s.saving=true;rejected(w,s,survey);s.saving=nil
      fly(w,s,survey);assert(C.snapshot(p,"1").revision==0,"route cannot create receipt")
      -- Committed step represented by actual pure production rule, not navigation.
      w:command(s,"use");assert(C.snapshot(p,"1").revision==1,"collect interaction: "..tostring(s.message))
      rejected(w,s,survey);rejected(w,s,terminal)
      fly(w,s,w.system.byId.port);assert(s.mode=="dock")
      w:command(s,"stationCommission",2);assert(C.snapshot(p,"1").revision==2,"craft interaction: "..tostring(s.message))
      w:command(s,"launch");rejected(w,s,survey)
      -- Wrong owner and corrupt receipt state fail closed.
      local good=p.stationPilot
      p.stationPilot={schema=1,owner="2",district=p.settlementDistrict,receipts=good.receipts};rejected(w,s,terminal)
      p.stationPilot={schema=1,owner="1",district=p.settlementDistrict,receipts={[2]=C.steps[2].receipt}};rejected(w,s,terminal)
      p.stationPilot=good
      w:command(s,"nav",terminal.index);assert(s.nav==terminal.id)
      s.stationProductionUncertain={revision=C.snapshot(p,"1").revision,hasClaim=false};w:step(1/30);assert(not s.nav);s.stationProductionUncertain=nil
      fly(w,s,terminal);assert(C.snapshot(p,"1").revision==2,"route cannot deliver")
      w:command(s,"use");assert(C.snapshot(p,"1").revision==3,"deliver interaction: "..tostring(s.message));rejected(w,s,survey);rejected(w,s,terminal)
      assert(p.credits==money,"nav changed wallet")
    end
 end
 return "PASS authoritative L3 routes, feature flag, incorrect phases/owner/receipts, pending/cancel, ordinary port, no grants",passes,maxDist
 `
 console.log(...await vm.loadstring(shim.replace('--MODULES--',()=>modules+'do\n'+body+'\nend'),'Commissioning station routes',true)())
} finally {vm.destroy()}
