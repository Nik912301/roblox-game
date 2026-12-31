-- Flight coordinates are local to one system. IDs are stable save keys.
local V = Vector3.new
local Atlas = {active="nacre", galaxies={
    veil={name="Вуаль", systems={"nacre","thalas"}},
    rim={name="Кромка", systems={"rune"}},
}}
Atlas.systems = {
    nacre = {
        galaxy="veil", name="Нейра", edge=6600, safe=700,
        sites={
            {id="port", name="Гавань", tag="СТАНЦИЯ", pos=Vector3.zero, radius=175, stop=130, desc="Свободный порт  •  ремонт и перевооружение"},
            {id="rift", name="Разлом", tag="ПАТРУЛЬ", pos=V(0,20,-1330), radius=440, stop=290, desc="Синдикат Пепла  •  два перехватчика"},
            {id="belt", name="Россыпь", tag="ДОБЫЧА", pos=V(1450,270,-1080), radius=235, stop=110, desc="Кобальтовый пояс  •  сбор кристаллов"},
            {id="ice", name="Инея", tag="ПЛАНЕТА", pos=V(-1890,420,-2340), radius=975, stop=860, solid=720, desc="Ледяное море  •  спуск на поверхность"},
            {id="lab", name="Линза", tag="НАУКА", pos=V(-1300,-300,820), radius=230, stop=120, desc="Лаборатория  •  ключ к вратам Таласа"},
            {id="wreck", name="Остов", tag="УГРОЗА", pos=V(1020,-400,1770), radius=220, stop=136, desc="Потерянный конвой  •  охрана и реликвия"},
            {id="gas", name="Киноварь", tag="ГИГАНТ", pos=V(2650,-520,-3200), radius=1250, stop=1100, solid=965, desc="Газовый гигант  •  отбор проб атмосферы"},
            {id="gate", name="Врата", tag="ПЕРЕХОД", pos=V(-1740,140,-340), radius=230, stop=135, to="thalas", desc="Переход в Талас  •  нужен ключ Линзы"},
        },
        market={ore={0,12},cells={30,22},silk={45,37}},
        sun=V(2350,1400,9100),
    },
    thalas = {
        galaxy="veil", name="Талас", edge=5200, safe=5200, peaceful=true,
        sites={
            {id="port",name="Прилив",tag="СТАНЦИЯ",pos=Vector3.zero,radius=175,stop=130,desc="Свободный порт  •  закупает батареи"},
            {id="gate",name="Врата",tag="ПЕРЕХОД",pos=V(1650,120,630),radius=230,stop=135,to="nacre",desc="Обратный переход в Нейру"},
            {id="garden",name="Сады",tag="СБОР",pos=V(-1460,260,-910),radius=225,stop=145,desc="Орбитальные фермы  •  сбор биошёлка"},
            {id="jade",name="Нефрит",tag="ПЛАНЕТА",pos=V(1230,-320,-2440),solid=805,radius=1060,stop=960,desc="Анализ облаков  •  координаты Кромки"},
            {id="arch",name="Арка",tag="ГАЛАКТИКА",pos=V(-970,380,-2650),radius=240,stop=140,to="rune",key="jade",desc="Кромка  •  сначала изучите Нефрит"},
        },
        market={ore={0,17},cells={49,40},silk={27,19}},
        sun=V(-4500,1900,-7750),
    },
    rune = {
        galaxy="rim",name="Руна",edge=5600,safe=5600,peaceful=true,
        sites={
            {id="port",name="Ковчег",tag="СТАНЦИЯ",pos=Vector3.zero,radius=175,stop=130,desc="Станция Спектра  •  отчёт экспедиции"},
            {id="gate",name="Арка",tag="ГАЛАКТИКА",pos=V(-1910,160,770),radius=240,stop=140,to="thalas",arrival="arch",desc="Вуаль  •  обратный путь в Талас"},
            {id="amber",name="Янтарь",tag="ПЛАНЕТА",pos=V(490,120,-2250),solid=710,radius=982,stop=862,desc="Вулканическая равнина  •  спуск к маякам"},
            {id="echo",name="Эхо",tag="АРХИВ",pos=V(1860,520,510),radius=218,stop=126,desc="Расшифровка сигнала трёх маяков"},
        },
        market={ore={0,21},cells={54,44},silk={48,42}},
        sun=V(-5200,1400,-5900),
    }
}
-- Discovery uses existing orbital sites. Unlike seen, it never unlocks a gate.
Atlas.surveySpeed=12
Atlas.guideOrder={"nacre","thalas","rune"}
Atlas.guides={
    nacre={intro="Из Гавани видны два мира. Ключ к Вратам хранится в лаборатории «Линза».",places={
        {id="ice",title="Ледяное море",note="На поверхности Инеи кристаллы выступают из льда. Здесь можно собрать образец."},
        {id="gas",title="Облачный пояс",note="У Киновари нет посадочной площадки. Пробы атмосферы берут прямо с орбиты."},
    }},
    thalas={intro="Здесь выращивают биошёлк. Облака Нефрита скрывают координаты пути в Кромку.",places={
        {id="garden",title="Орбитальные теплицы",note="Под светом фитоламп растёт биошёлк. В Гавани за него платят больше, чем здесь."},
        {id="jade",title="Зелёные кольца",note="В кольцах видны просветы. Анализ облаков планеты открывает путь через Арку."},
    }},
    rune={intro="За Аркой начинается Кромка. Станция «Ковчег» принимает отчёты экспедиций.",places={
        {id="amber",title="Вулканическая равнина",note="В кальдере стоят три маяка. Их сигнал можно собрать после спуска на Янтарь."},
        {id="echo",title="Орбитальный архив",note="Архив ждёт сигналы со всех трёх маяков. Без них запись остаётся закрытой."},
    }},
}
-- Move orbital centres only. Shapes, landing skies, local formations and docking radii stay in metres.
Atlas.spacing=2.5
for key,system in pairs(Atlas.systems) do
    system.id=key
    system.edge*=Atlas.spacing
    if system.peaceful then system.safe=system.edge end
    system.sun*=Atlas.spacing
    system.byId={}
    for i,site in ipairs(system.sites) do
        site.pos*=Atlas.spacing
        site.index=i
        system.byId[site.id]=site
    end
    for _,place in ipairs(Atlas.guides[key].places) do
        system.byId[place.id].landmark=place
    end
end
-- Settlement expansion is intentionally excluded from the three live systems
-- until the authoritative entrance, ownership and UI contracts are integrated.
-- All provisional coordinates below are already in metres (not multiplied by spacing).
local settlement={
    enabled=true,id="outlands",production=true,system="outlands",tycoon=true,tycoonBulk=true,tycoonRental=false,rentalEscortsReady=false,walk=true,workshopSeconds=6,galaxy="frontier",returnGate="gate",
    entry={id="settlementGate",index=9,name="Дальний шлюз",tag="Верфи",pos=V(0,1100,12300),radius=240,stop=140,to="outlands",settlement=true,
        desc="Внешние Верфи  •  после экспедиции и поручения C03"},
    arena={enabled=true,id="outlandsArena",name="Испытательный полигон",pos=V(0,0,6500),r=1400,buffer=600,staging=V(0,0,4500),stagingR=170}
}
settlement.arena.stagingSite={id="arenaStaging",index=6,name="Вход на полигон",tag="PvP",pos=settlement.arena.staging,radius=settlement.arena.stagingR,stop=130,arena=true,
    desc="Добровольный вход  •  отдельная зона"}
settlement.districts={
    {id="logistics",name="Грузовой причал",tag="Район",pos=V(2600,0,450),radius=240,stop=180,collisionRadius=90,
        model="logistics",desc="Район снабжения  •  служебные комплекты"},
    {id="research",name="Архив наблюдений",tag="Район",pos=V(-2600,250,450),radius=240,stop=180,collisionRadius=90,
        model="research",desc="Район наблюдений  •  образцы и архив"},
    {id="engineering",name="Ремонтные доки",tag="Район",pos=V(0,500,2800),radius=240,stop=180,collisionRadius=90,
        model="engineering",desc="Инженерный район  •  чертежи и мастерские"},
}
local region={id="outlands",galaxy="frontier",name="Внешние Верфи",edge=10000,safe=10000,peaceful=true,marketClosed=true,
    sun=V(-17000,6000,22000),market={ore={0,0},cells={0,0},silk={0,0}},
    sites={
        {id="port",name="Сборочный узел",tag="Станция",pos=Vector3.zero,radius=175,stop=130,desc="Общественные доки  •  личная станция"},
        {id="gate",name="Обратный шлюз",tag="Шлюз",pos=V(0,0,-2500),radius=240,stop=140,to="nacre",arrival="settlementGate",
            desc="Возврат в Накре"},
    }
}
settlement.region=region
settlement.districtById={}
for _,row in ipairs(settlement.districts) do
    row.surveyPos=row.pos+V(0,0,330)
    row.terminalPos=row.pos+V(0,0,-330)
    row.previewPos=row.pos+V(0,390,0) -- local projection, never a site or property slot
    settlement.districtById[row.id]=row
    table.insert(region.sites,row)
end
settlement.projects={
    survey={site="research",pos=settlement.districtById.research.surveyPos,radius=170,seconds=0},
    terminal={site="engineering",pos=settlement.districtById.engineering.terminalPos,radius=170,seconds=8},
}
Atlas.settlement=settlement
function Atlas.settlementEligible(p)
    return p and p.sail==true and p.seen and p.seen.lab==true and p.seen.jade==true
        and p.chapter2 and p.chapter2.done and p.chapter2.done.C03==true or false
end
function Atlas.settlementAccess(p)
    return settlement.enabled and Atlas.settlementEligible(p)
end
if settlement.enabled then
    -- Registration is deliberately after the old scale loop: no old positions,
    -- indices, galaxy itineraries or survey totals are rewritten.
    Atlas.galaxies.frontier={name="Дальний рубеж",systems={settlement.system}}
    Atlas.guides[settlement.system]={intro="Гражданские районы восстановленных верфей.",places={}}
    region.byId={}
    if settlement.arena.enabled then table.insert(region.sites,settlement.arena.stagingSite) end
    for i,site in ipairs(region.sites) do site.index=i;region.byId[site.id]=site end
    Atlas.systems[settlement.system]=region
    local nacre=Atlas.systems.nacre
    assert(#nacre.sites+1==settlement.entry.index)
    table.insert(nacre.sites,settlement.entry)
    nacre.byId[settlement.entry.id]=settlement.entry
end
-- Future, separate raid galaxy. No event, NPC, loot or player opt-in logic
-- lives here. Both flags must remain off until the server/UI/scene contracts
-- and two-client containment tests have been integrated.
local raid={
    enabled=true,id="cinderReach",repeatable=true,system="cinderReach",galaxy="ashFrontier",returnGate="gate",
    entry={id="raidGate",index=10,name="Угольный шлюз",tag="Окраина",pos=V(-12600,0,-6100),radius=240,stop=140,to="cinderReach",raid=true,
        desc="Пепельная окраина  •  после поручения C10"},
    safe={portRadius=1800,gateRadius=1500,corridorRadius=800},
    arena={enabled=true,id="cinderContest",name="Полоса рассеивания",pos=V(7400,0,3100),r=3300,buffer=1000,staging=V(3500,0,1800),stagingR=170},
    convoy={id="kilwater",name="Кильватер",collisionRadius=120,groupEnvelope=500,maxActors=4,escortMax=3,spawnDistance=3050,
        route={V(5400,0,2100),V(8100,200,1300),V(9600,-200,3000),V(8300,150,5000),V(5700,0,4800)}},
    -- Geometry only. Token count, value and ownership are PilotRaidRules.
    loot={pickupRadius=110,speed=12,visualRadius=12,clampMargin=170,offsetMax=40,markerNear=850},
    scenery={
        {id="dustLedger",name="Пылевой реестр",pos=V(-3600,1100,4200),radius=600,count=9,span=280},
        {id="blackLens",name="Чёрная линза",pos=V(1500,1000,-6100),radius=1100,count=11,span=480},
        {id="cinderRings",name="Ломаные кольца",pos=V(11500,1200,-1300),radius=650,count=8,span=320,kind="scrap"},
    },
}
raid.arena.stagingSite={id="raidStage",index=3,name="Таможенный маяк",tag="Рейд",pos=raid.arena.staging,radius=raid.arena.stagingR,stop=130,raidStage=true,
    desc="Добровольный вход  •  рейд и PvP внутри поля"}
local cinder={id=raid.system,galaxy=raid.galaxy,name="Пепельный рубеж",edge=14500,safe=14500,peaceful=true,marketClosed=true,
    sun=V(22000,5300,-16500),market={ore={0,0},cells={0,0},silk={0,0}},
    sites={
        {id="port",name="Шкала",tag="Сбыт",pos=Vector3.zero,radius=175,stop=130,desc="Защищённые доки  •  сдача рейдовых контейнеров"},
        {id="gate",name="Обратный шлюз",tag="Шлюз",pos=V(-7500,0,-900),radius=240,stop=140,to="nacre",arrival="raidGate",
            desc="Свободный возврат в Накре"},
    }
}
raid.region=cinder
-- Fail closed if the preceding topology is absent: old ordinary course indices
-- are dense, and a released settlementGate index9 must never become raidGate.
-- This is a rollout fence only; station ownership is NOT a player prerequisite.
raid.enabled=raid.enabled and settlement.enabled
Atlas.raid=raid
function Atlas.raidEligible(p)
    return p and p.sail==true and p.seen and p.seen.lab==true and p.seen.jade==true
        and p.chapter2 and p.chapter2.done and p.chapter2.done.C10==true or false
end
function Atlas.raidAccess(p)
    return raid.enabled and Atlas.raidEligible(p)
end
if raid.enabled then
    Atlas.galaxies[raid.galaxy]={name="Пепельная окраина",systems={raid.system}}
    Atlas.guides[raid.system]={intro="Нейтральная станция и отдельная добровольная полоса рейда.",places={}}
    cinder.byId={}
    if raid.arena.enabled then table.insert(cinder.sites,raid.arena.stagingSite) end
    for i,site in ipairs(cinder.sites) do site.index=i;cinder.byId[site.id]=site end
    Atlas.systems[raid.system]=cinder
    local nacre=Atlas.systems.nacre
    assert(#nacre.sites+1==raid.entry.index)
    table.insert(nacre.sites,raid.entry)
    nacre.byId[raid.entry.id]=raid.entry
end
function Atlas.surveyProgress(p,region)
    local count,total=0,0
    for _,id in ipairs(Atlas.guideOrder) do
        if not region or id==region then
            for _,place in ipairs(Atlas.guides[id].places) do
                total+=1
                if p.visits and p.visits[place.id] then count+=1 end
            end
        end
    end
    return count,total
end

-- Only the next local stop is offered. Gate transitions still require F.
function Atlas.surveyLeg(p,region,placeId)
    local here=Atlas.systems[p.system].byId
    if p.system==region then return here[placeId] end
    if p.system=="nacre" and not p.seen.lab then return here.lab end
    if p.system=="thalas" and region=="rune" then
        return p.seen.jade and here.arch or here.jade
    end
    return here.gate
end
Atlas.system=Atlas.systems[Atlas.active]
Atlas.byId=Atlas.system.byId
function Atlas.near(pos,system)
    local sys=system or Atlas.system
    for _,s in ipairs(sys.sites) do
        if (pos-s.pos).Magnitude<=s.radius then return s end
    end
    local row=Atlas.surveyAt(sys,pos)
    return row and row.site
end

-- One arrival threshold for the autopilot and the distance shown to the pilot.
function Atlas.arrivalRadius(site)
    if site.id=="port" then return math.max(site.stop+4,site.radius) end
    return site.stop+4
end

-- Speed envelope shared by the actual flight controller and the local ETA projection.
function Atlas.cruise(speed,sail)
    return speed*(sail and 1.525 or 1.22)
end
-- Same response for scalar ETA simulation and vector flight. Four seconds
-- from rest to full open-space cruise. Navigation keeps its braking authority.
function Atlas.response(current,desired,base,boost,dt)
    local blend=1-math.exp(-dt*5)
    if desired<=current then return blend end
    local rate=base*2.35/4*(boost and 1.22 or 1)
    return math.min(blend,rate*dt/(desired-current))
end
function Atlas.driveLimit(base,clear,limit,boost)
    local f=math.clamp((clear-75)/655,0,1)
    local ramp=f*f*(3-2*f)
    local top=math.min(base*(1+1.35*ramp),950)
    if ramp>.55 and top<limit then
        if boost then return math.min(top*(1+.24*ramp),1130),"boost" end
        return top,"cruise"
    end
    return top,nil
end

-- Client-only estimate. Use actual closing speed, then project a clear approach
-- with the current charge. Never count future button presses or publish a stale ETA.
function Atlas.transit(s,stats)
    if s.mode~="space" or not s.nav then return end
    local sites=Atlas.systems[s.p.system].byId
    local dest=sites[s.nav]
    if not dest then return end
    local delta=dest.pos-s.pos
    local stop=Atlas.arrivalRadius(dest)
    local left=math.max(0,delta.Magnitude-stop)
    local phase=s.drive or (left<730 and "approach" or "maneuver")
    -- The dense belt can force several detours. Wait until the ship clears it
    -- instead of promising a straight-line time through the rocks.
    if sites.belt and (dest==sites.belt or (s.pos-sites.belt.pos).Magnitude<1500) then
        return left,phase,nil,"belt"
    end
    if left==0 or not s.vel or phase=="maneuver" then return left,phase end
    local closing=s.vel:Dot(delta.Unit)
    if closing<1 or closing<s.speed*.85 then return left,phase end
    local gap=delta.Magnitude-dest.stop
    local base=Atlas.cruise(stats.speed,s.p.sail)
    local charge=s.drive=="boost" and s.energy or 0
    local step=.1
    for i=1,750 do
        local top,drive=Atlas.driveLimit(base,gap,math.huge,charge>1)
        if drive=="boost" then charge-=28*step end
        local desired=math.min(top,gap*2.5)
        closing+=(desired-closing)*Atlas.response(closing,desired,base,drive=="boost",step)
        gap-=closing*step
        if gap<=stop-dest.stop then
            return left,phase,math.max(1,math.round(i*step))
        end
    end
    return left,phase
end

Atlas.ships={
    {name="Стриж",kind="Истребитель",price=0,speed=164,turn=2.7,hp=78,armor=0,shield=28,gun=10,hold=12,rockets=0,caps={gun=1,shield=1,speed=1,hp=1,hold=1}},
    {name="Шило",kind="Перехватчик",price=1350,speed=248,turn=3.2,hp=90,armor=0,shield=70,gun=20,hold=8,rockets=4,caps={gun=4,shield=2,speed=3,hp=2,hold=0}},
    {name="Лоцман",kind="Разведчик",price=2200,speed=208,turn=2.35,hp=125,armor=0,shield=115,gun=16,hold=18,rockets=2,caps={gun=2,shield=3,speed=2,hp=2,hold=2}},
    {name="Баржа",kind="Транспорт",price=4200,speed=78,turn=0.95,hp=185,armor=120,shield=105,gun=11,hold=40,rockets=0,caps={gun=1,shield=2,speed=1,hp=3,hold=3}},
    {name="Оплот",kind="Тяжёлый",price=4900,speed=128,turn=1.4,hp=228,armor=175,shield=155,gun=30,hold=14,rockets=6,caps={gun=4,shield=3,speed=1,hp=3,hold=1}},
}
Atlas.modules={
    {key="gun",name="Лазеры",base=240,step=5,unit="урон"},
    {key="shield",name="Генератор щита",base=240,step=18,unit="щит"},
    {key="speed",name="Двигатели",base=260,step=18,unit="скорость"},
    {key="hp",name="Обшивка",base=220,step=24,armor=16,unit="корпус"},
    {key="hold",name="Трюм",base=380,step=2,unit="мест"},
}
function Atlas.cost(m,level) return m.base*(level+1) end
function Atlas.stats(p)
    local stats=table.clone(Atlas.ships[p.ship])
    for _,m in ipairs(Atlas.modules) do
        local level=math.min(p.level[m.key],stats.caps[m.key])
        stats[m.key]+=level*m.step
        -- Plating is a distinct damage pool, not part of structural HP.
        -- It is unlocked by the paid hull upgrade on lightweight ships.
        stats.armor+=level*(m.armor or 0)
    end
    stats.hold=Atlas.hold(p,p.ship)
    if p.relic then stats.gun+=3 end
    if Atlas.specialized(p,p.ship) then
        local mod=Atlas.special[p.ship]
        stats.speed-=mod.penalty or 0
        stats.armor+=mod.armor or 0
        if Atlas.specialTier(p,p.ship)==2 then
            local rare=mod.rare
            stats.speed-=rare.penalty or 0
            stats.turn-=rare.turn or 0
            stats.shield+=rare.shield or 0
            stats.armor+=rare.armor or 0
        end
    end
    return stats
end
-- One credit per whole HP (a fractional final point rounds up). The server and
-- port card use this same quote; hull has priority when funds are limited.
function Atlas.repairQuote(stats,hp,armor,credits)
    local hull=math.max(0,math.ceil(stats.hp-hp))
    local plating=math.max(0,math.ceil(stats.armor-armor))
    local total=hull+plating
    local paid=math.min(total,math.max(0,math.floor(credits)))
    return {hull=hull,armor=plating,total=total,paid=paid,
        restoreHull=math.min(hull,paid),restoreArmor=math.max(0,paid-hull)}
end
-- A permanent, small board of optional faction commissions. Their progress
-- uses existing server-owned cargo origins, atlas visits and radio receipts.
-- No additional repeatable income or compulsory story flags.
Atlas.factionContracts={
    {id="artelSupply",faction="Артель",rep=1,port="thalas",title="Поставка каравану",objective="В Прилив: 2 т батарей из Нейры",hint="3 т межсистемно с прибылью",kind="cargo",goal=2,reward=90},
    {id="spectrumAtlas",faction="Спектр",rep=1,port="nacre",title="Карта двух миров",objective="В Гавань: атлас Инеи и Киновари",hint="исследуйте Линзу",kind="atlas",goal=2,reward=35},
    {id="watchRescue",faction="Дозор",rep=1,port="nacre",title="После сигнала SOS",objective="В Гавань: завершённая эвакуация",hint="победа над пиратом",kind="record",receipt="rareRescue",goal=1,reward=25},
    {id="ashCopy",faction="Пепел",rep=-2,port="thalas",title="Серая копия",objective="Прилив: журнал • Пепел +2, Дозор −2",hint="не атакуйте Пепел",kind="record",receipt="rareCourier",goal=1,reward=35,conflict="Дозор"},
    -- Medium-tier freight and exploration pay once, not as a repeatable loop.
    {id="artelDeepFreight",faction="Артель",rep=8,port="rune",title="Караван Кромки",objective="В Ковчег: 16 т биошёлка из Таласа",hint="после Поставки каравану",prior="faction:artelSupply",kind="cargo",goods="silk",origin="thalas",goal=16,reward=680,margin=true},
    {id="spectrumDeepAtlas",faction="Спектр",rep=3,port="rune",title="Атлас Кромки",objective="В Ковчег: четыре отметки Таласа и Руны",hint="после Карты двух миров",prior="faction:spectrumAtlas",kind="atlas",regions={"thalas","rune"},goal=4,reward=90},
    {id="eliteRune",faction="Дозор",rep=3,port="rune",title="Знак защитника",objective="В Ковчег: победа над элитой Логова",hint="после сигнала SOS",prior="faction:watchRescue",kind="boss",receipt="boss:runeDen",goal=1,reward=0,trophy="Знак защитника Кромки"},
    {id="fieldAtlas",faction="Спектр",rep=3,port="rune",title="Полевой атлас Перигея",objective="Остановитесь у трёх контрольных точек",hint="после Забытых маршрутов",prior="archive:archiveEcho",kind="route",goal=3,reward=80},
}
function Atlas.factionKey(row) return "faction:"..row.id end
-- This is a new post-archive route, not a count of the old atlas visits.
Atlas.fieldContract=Atlas.factionContracts[8]
Atlas.fieldRoute={
    {id="belt",system="nacre",note="Россыпь: кобальтовый пояс изменился."},
    {id="jade",system="thalas",note="Нефрит: шум облаков, частота сети устойчива."},
    {id="amber",system="rune",note="Янтарь: тепловые следы подтвердили маршрут."},
}
Atlas.fieldStart="field:started"
function Atlas.fieldKey(row) return "field:"..row.id end
function Atlas.fieldProgress(p)
    local n=0
    for _,row in ipairs(Atlas.fieldRoute) do
        if not p.completed[Atlas.fieldKey(row)] then break end
        n+=1
    end
    return n
end
function Atlas.fieldNext(p)
    if p.completed["faction:fieldAtlas"] or not p.completed[Atlas.fieldStart] or not p.completed["archive:archiveEcho"] then return end
    return Atlas.fieldRoute[Atlas.fieldProgress(p)+1]
end
function Atlas.fieldHint(p)
    local row=Atlas.fieldNext(p)
    if row then return Atlas.systems[row.system].name.." / "..Atlas.systems[row.system].byId[row.id].name end
    return p.completed[Atlas.fieldStart] and "Сдача: Ковчег" or "Начните в порту"
end
function Atlas.factionProgress(p,row)
    if row.kind=="cargo" then
        local key,origin=row.goods or "cells",row.origin or "nacre"
        local n=0
        for _,lot in ipairs(p.lots[key] or {}) do
            if lot.origin==origin then n+=lot.count end
        end
        return math.min(n,p[key] or 0,row.goal)
    elseif row.kind=="atlas" then
        local n=0
        for _,region in ipairs(row.regions or {"nacre"}) do n+=Atlas.surveyProgress(p,region) end
        return math.min(n,row.goal)
    elseif row.kind=="route" then
        return Atlas.fieldProgress(p)
    elseif row.kind=="boss" then
        return p.completed[row.receipt] and 1 or 0
    end
    return p.completed["rare:"..row.receipt] and 1 or 0
end
function Atlas.factionState(p,row)
    if p.completed[Atlas.factionKey(row)] then return "done" end
    if row.prior and not p.completed[row.prior] then return "prereq" end
    if p.rep[row.faction]<row.rep then return "rep" end
    if row.kind=="route" and not p.completed[Atlas.fieldStart] then return "start" end
    if Atlas.factionProgress(p,row)<row.goal then return "goal" end
    if p.system~=row.port then return "port" end
    return "ready"
end
Atlas.jobs={
    {id="hunt",name="Зачистка разлома",faction="Дозор",goal=2,reward=95,site="rift",desc="Дозор ищет конвой. Найдите обеих Ос"},
    {id="ore",name="Сырьё для верфи",faction="Артель",goal=6,reward=55,site="belt",desc="Для анализа обломков добудьте 6 т руды"},
    {id="scan",name="Полярное сияние",faction="Спектр",goal=1,reward=65,site="ice",desc="Инея хранит голос. Возьмите образец"},
}
-- Five story slots retain their IDs and encounter rules. Optional pirate
-- sectors are isolated from the protected trade lanes in all three systems.
Atlas.payCooldown=180
Atlas.warningTime=4
Atlas.patrols={
    {id="rift",name="Разлом",pos=Atlas.byId.rift.pos,r=440},
    {id="wreck",name="Остов",pos=Atlas.byId.wreck.pos,r=360},
    {id="beltOuter",name="Отвал",pos=V(2150,380,-940)*Atlas.spacing,r=240},
    {id="gasOuter",name="Бастион",pos=V(4100,-520,-3200)*Atlas.spacing,r=420},
    {id="ashPass",name="Тропа Пепла",system="nacre",pos=V(1400,0,550)*Atlas.spacing,r=1050,risk=2,optional=true},
    {id="ashPort",name="Тайная гавань",system="nacre",pos=V(-2200,0,1500)*Atlas.spacing,r=1250,risk=3,optional=true,base=true},
    {id="ashCitadel",name="Форт Пепла",system="nacre",pos=V(2600,0,1900)*Atlas.spacing,r=1450,risk=4,optional=true,base=true},
    {id="thalasRaid",name="Тихий рейд",system="thalas",pos=V(2250,0,1250)*Atlas.spacing,r=1000,risk=2,optional=true},
    {id="thalasCache",name="Тайник стаи",system="thalas",pos=V(-1800,0,1550)*Atlas.spacing,r=1300,risk=3,optional=true,base=true},
    {id="runeWatch",name="Дальний дозор",system="rune",pos=V(2700,0,-800)*Atlas.spacing,r=1250,risk=3,optional=true},
    {id="runeDen",name="Логово мародёров",system="rune",pos=V(-1700,0,-1600)*Atlas.spacing,r=1450,risk=4,optional=true,base=true},
}
for _,zone in ipairs(Atlas.patrols) do zone.system=zone.system or "nacre" end
Atlas.enemies={
    {name="Оса 01",zone=1,hull=2,offset=V(-46,-8,140),speed=102,hp=54,shield=16,armor=10,dmg=5,reward=30},
    {name="Оса 02",zone=1,hull=2,offset=V(155,42,-160),speed=115,hp=70,shield=25,armor=15,dmg=7,reward=40},
    {name="Корсар",zone=2,hull=5,offset=V(-10,50,-110),speed=124,hp=160,shield=80,armor=50,dmg=13,reward=95},
    {name="Сборщик",zone=3,hull=4,offset=V(0,0,0),speed=84,hp=98,shield=38,armor=24,dmg=9,reward=55},
    {name="Хранитель",zone=4,hull=3,offset=V(0,0,0),speed=98,hp=220,shield=110,armor=90,dmg=17,reward=125},
}
-- Distinct profiles are not scaled copies: interceptors close fast and orbit,
-- raiders maintain firing distance, wardens defend their anchor, scouts flank.
local roles={
    interceptor={variant=1,hull=2,speed=132,hp=56,shield=18,armor=5,dmg=5,rate=1.5,reach=465,orbit=155,detect=1050,reward=22},
    raider={variant=2,hull=5,speed=104,hp=96,shield=32,armor=22,dmg=9,rate=1.9,reach=600,orbit=380,detect=900,reward=32},
    warden={variant=3,hull=3,speed=82,hp=156,shield=56,armor=48,dmg=13,rate=2.5,reach=640,orbit=420,detect=760,reward=46},
    ambusher={variant=4,hull=2,speed=118,hp=78,shield=25,armor=12,dmg=7,rate=1.65,reach=500,orbit=230,detect=1100,reward=27},
}
-- Pure gameplay difficulty: P2 is a skirmish, P3 calls for upgrades and
-- P4 is a strong fleet. Story slots and protected lanes are unchanged.
local threats={
    [2]={speed=1.05,hp=1.04,shield=1.05,armor=1.05,dmg=1.25,rate=.91,reach=1.08,detect=1.2,hit=.78},
    [3]={speed=1.16,hp=1.16,shield=1.20,armor=1.16,dmg=1.65,rate=.78,reach=1.12,detect=1.45,hit=.88,specialDamage=24,specialCooldown=17},
    [4]={speed=1.30,hp=1.32,shield=1.38,armor=1.28,dmg=2.10,rate=.68,reach=1.18,detect=1.65,hit=.93,specialDamage=36,specialCooldown=14},
}
local crews={
    {zone=5,name="Пепел",roles={"interceptor","ambusher"}},
    {zone=6,name="Контрабандист",roles={"raider","interceptor","warden"}},
    {zone=7,name="Форт",roles={"warden","raider","ambusher"}},
    {zone=8,name="Налётчик",roles={"ambusher","interceptor"}},
    {zone=9,name="Стая",roles={"raider","interceptor","warden"}},
    {zone=10,name="Дозорный",roles={"warden","ambusher"}},
    {zone=11,name="Мародёр",roles={"raider","warden","interceptor"}},
}
for _,crew in ipairs(crews) do
    local leader=#Atlas.enemies+1
    for n,role in ipairs(crew.roles) do
        local spec=table.clone(roles[role])
        local tier=Atlas.patrols[crew.zone].risk
        local threat=threats[tier]
        for _,k in ipairs({"speed","hp","shield","armor","dmg","reach","detect"}) do spec[k]=math.floor(spec[k]*threat[k]+.5) end
        spec.rate=spec.rate*threat.rate
        spec.hitChance,spec.tier=threat.hit,tier
        -- One telegraphed game effect per high-risk crew, no new actors or
        -- simulated projectile. Escaping the sector breaks the charge.
        if n==1 and threat.specialDamage then
            spec.specialDamage,spec.specialCooldown,spec.specialWindup=threat.specialDamage,threat.specialCooldown,2.4
        end
        local phase=n*math.pi*2/#crew.roles
        spec.name=crew.name.." "..({"I","II","III"})[n]
        spec.zone,spec.role,spec.leader,spec.delay,spec.cooldown=crew.zone,role,leader,(n-1)*5,900
        spec.offset=V(math.cos(phase)*390,(n-2)*65,math.sin(phase)*390)
        table.insert(Atlas.enemies,spec)
    end
end
for i,spec in ipairs(Atlas.enemies) do
    spec.home=Atlas.patrols[spec.zone].pos+spec.offset
    spec.variant=spec.variant or ({1,1,2,3,3})[i]
end
Atlas.optionalEncounterCap=6
-- A voluntary, isolated P4 challenge. The boss occupies one ordinary NPC
-- capacity slot. Numbers below describe game phases and abstract area damage.
Atlas.bossChallenge={system="rune",zone=11,receipt="boss:runeDen",name="Арбитр Пепла",hp=1300,
    shieldTime=6,recoverTime=3,weakTime=4,pulseRadius=520,weakRadius=380,pulseDamage=120,minimumDefense=250}
local elite=Atlas.bossChallenge
elite.id=#Atlas.enemies+1
elite.pos=Atlas.patrols[elite.zone].pos+V(0,0,640)
elite.site={id="eliteRune",index=128,pos=elite.pos,radius=180,stop=120,tag="ЭЛИТА P4",name=elite.name,boss=true}
Atlas.enemies[elite.id]={name=elite.name,zone=elite.zone,hull=5,variant=5,boss=true,home=elite.pos,
    speed=90,hp=elite.hp,shield=0,armor=0,dmg=0,reward=0}
-- Stable extra slots: existing bounty and boss identities never move.
-- Reinforcements share their original crew member's reward cooldown.
Atlas.optionalReserveCap=6
function Atlas.optionalCap(pilots)
    return Atlas.optionalEncounterCap+2*math.clamp(pilots-1,0,4)
end
for zoneId,zone in ipairs(Atlas.patrols) do
    if not zone.optional then continue end
    local crew={}
    for id,spec in ipairs(Atlas.enemies) do
        if spec.zone==zoneId and not spec.boss and not spec.reserve then table.insert(crew,id) end
    end
    zone.crewSize=#crew
    for i=1,Atlas.optionalReserveCap do
        local id=crew[(i-1)%#crew+1]
        local spec=table.clone(Atlas.enemies[id])
        local a=(i-.5)*2*math.pi/Atlas.optionalReserveCap
        spec.reserve,spec.bountyKey=i,id
        spec.home=zone.pos+V(math.cos(a)*730,(i-(Atlas.optionalReserveCap+1)/2)*65,math.sin(a)*730)
        spec.name=spec.name.." + R"..i
        spec.delay=10+i*5
        spec.specialDamage,spec.specialCooldown,spec.specialWindup=nil,nil,nil
        table.insert(Atlas.enemies,spec)
    end
end
function Atlas.bossEligible(p)
    local stats=Atlas.stats(p)
    return p.ship~=1 and stats.hp+stats.armor+stats.shield>=elite.minimumDefense
end
function Atlas.bossAt(p,mode,pos)
    return p.system==elite.system and mode=="space" and (pos-elite.pos).Magnitude<=elite.site.radius
end
Atlas.special={
    [3]={name="Сканер",price=320,info="Быстрее исследует сигналы",
        rare={name="Спектральный контур",price=480,faction="Спектр",rep=3,unlock="faction:spectrumAtlas",
            requirement="Карта двух миров · Спектр 3",info="Радар 8 с · скан ×0.45 · −20 щита",shield=-20,scan=.45,warning=2}},
    [4]={name="Контейнеры",price=760,penalty=6,hold=10,info="+10 т, −6 м/с",
        rare={name="Караванный отсек",price=950,faction="Артель",rep=8,unlock="faction:artelSupply",
            requirement="Поставка каравану · Артель 8",info="+8 т · −4 м/с · −0.15 поворот",hold=8,penalty=4,turn=.15}},
    [5]={name="Бронеплиты",price=620,penalty=6,armor=55,info="+55 брони, −6 м/с",
        rare={name="Страж эвакуации",price=700,faction="Дозор",rep=3,unlock="faction:watchRescue",
            requirement="После сигнала SOS · Дозор 3",info="+45 брони · −5 м/с · −0.2 поворот",armor=45,penalty=5,turn=.2}},
}
-- Old saves use true for the ordinary module. Rare is the numeric tier 2.
-- No additional slot or profile field: the ordinary effects remain installed.
function Atlas.specialTier(p,id)
    if not Atlas.special[id] then return 0 end
    local value=p.special and p.special[tostring(id)]
    return value==2 and 2 or value==true and 1 or 0
end
function Atlas.specialized(p,id) return Atlas.specialTier(p,id)>0 end
function Atlas.specialState(p,id)
    local spec=Atlas.special[id]
    if not spec or not p.owned or not p.owned[tostring(id)] then return "no" end
    local tier=Atlas.specialTier(p,id)
    if tier==0 then return "base" end
    if tier==2 then return "done" end
    local rare=spec.rare
    if not p.completed or not p.completed[rare.unlock] then return "contract" end
    if p.rep[rare.faction]<rare.rep then return "rep" end
    return "ready"
end
Atlas.power={
    {name="Баланс",split="34/33/33",regen=1,accel=1,cost=4},
    {name="Щит",split="50/25/25",regen=1.25,accel=.9,cost=5},
    {name="Тяга",split="25/50/25",regen=.8,accel=1.2,cost=5},
    {name="Огонь",split="25/25/50",regen=.8,accel=.9,cost=3},
}
-- Survey targets reuse the two charted encounters. Other signals have
-- navigation indices outside the original 1..8 table of saved routes.
Atlas.signals={
    {id="rift",zone=1,label="Неизвестный сигнал",duration=3,credits=10,log="Открыт проход к Гавани"},
    {id="beltOuter",zone=3,label="Обломки каравана",duration=4,credits=20,log="Найдены ремонтные пластины"},
    {id="wreck",zone=2,label="Покинутая станция",duration=5,credits=30,log="Журнал экипажа • рейс 07"},
    {id="gasOuter",zone=4,label="Редкая аномалия",duration=6,credits=40,log="Спектр • световое эхо"},
}
Atlas.signalById={}
for _,sys in pairs(Atlas.systems) do
    sys.courses=table.clone(sys.sites)
end
-- Project courses use the actual interaction volume, not the district centre.
-- They are private navigation destinations, never extra survey/map sites.
if settlement.enabled then
    for _,row in ipairs({
        {project="survey",id="stationSurvey",index=105,name="Сверка маяка"},
        {project="terminal",id="stationTerminal",index=106,name="Ввод терминала"},
    }) do
        local point=settlement.projects[row.project]
        local site={id=row.id,index=row.index,pos=point.pos,radius=point.radius,stop=120,tag="ПРОЕКТ",name=row.name,stationProject=row.project}
        assert(not region.courses[site.index] and not region.byId[site.id],"duplicate station project course")
        region.courses[site.index],region.byId[site.id],point.course=site,site,site
    end
end
for n,row in ipairs(Atlas.signals) do
    local zone=Atlas.patrols[row.zone]
    zone.risk=n
    row.risk=n
    row.pos=zone.pos
    row.site=Atlas.byId[row.id] or {id=row.id,index=100+n,pos=row.pos,radius=190,stop=126,tag="СИГНАЛ",name=zone.name}
    Atlas.system.courses[row.site.index]=row.site
    Atlas.byId[row.id]=row.site
    Atlas.signalById[row.id]=row
end
-- Optional sites get stable course indices without becoming survey rewards or
-- commercial destinations. This avoids changing old saved quest indices.
for i,zone in ipairs(Atlas.patrols) do
    if zone.optional then
        local site={id=zone.id,index=110+i,pos=zone.pos,radius=zone.r,stop=zone.base and 400 or 290,tag="ПИРАТЫ",name=zone.name,pirate=true}
        local sys=Atlas.systems[zone.system]
        zone.site=site
        sys.courses[site.index]=site
        sys.byId[site.id]=site
    end
end
Atlas.systems[Atlas.bossChallenge.system].courses[Atlas.bossChallenge.site.index]=Atlas.bossChallenge.site
Atlas.systems[Atlas.bossChallenge.system].byId[Atlas.bossChallenge.site.id]=Atlas.bossChallenge.site
function Atlas.pirateAt(sys,pos)
    for _,zone in ipairs(Atlas.patrols) do
        if zone.optional and zone.system==sys.id and (pos-zone.pos).Magnitude<=zone.r then return zone end
    end
end
-- A four-minute radio opportunity per system, staggered across a 15-minute
-- window. No new NPC slots: these signals reuse the local pirate crews.
-- Only the completed rescue/report is a persistent, once-per-profile reward.
-- A one-time civic radio log from existing moving cargo traffic.
Atlas.civilRelay={system="thalas",receipt="civil:thalassRelay",minimum=120,maximum=520,
    transit={port=true,gate=true,garden=true,jade=true,arch=true},
    log="Артель: первый след сети «Перигей» над Линзой, следующий — над Садами."}
-- Optional speed certification along an existing protected course.
-- Optional post-Ward inquiry; no economy or navigational mutation.
Atlas.chronicle={accepted="chronicle:accepted",verified="chronicle:verified",amend="chronicle:amend",record="chronicle:record",
    title="Право на проход",steps={{system="rune",site="port"},{system="nacre",site="lab"},{system="thalas",site="port"}},
    finalAmend="В открытом журнале уточнено: предупреждения о погоде имеют срок. Гражданский проход нельзя считать запретным по старой записи.",
    finalRecord="В архиве оставлена заверенная выписка с датами. Источник ошибки предстоит проверить, имена экипажей не раскрыты."}
function Atlas.chronicleStage(p)
    local c=Atlas.chronicle
    if not p.chapter2.done.C10 then return 0 end
    if not p.completed[c.accepted] then return 1 end
    if not p.completed[c.verified] then return 2 end
    if p.completed[c.amend] or p.completed[c.record] then return 4 end
    return 3
end
function Atlas.chronicleHere(p,mode,pos,speed,nav)
    local row=Atlas.chronicle.steps[Atlas.chronicleStage(p)]
    if not row or p.system~=row.system then return false end
    if row.site=="port" then return mode=="dock" end
    local sys=Atlas.systems[row.system]
    local site=sys.byId[row.site]
    return mode=="space" and not nav and speed<=Atlas.surveySpeed and (pos-site.pos).Magnitude<=site.radius and Atlas.protected(sys,pos)
end
Atlas.speedRelay={system="thalas",site="arch",seconds=13.5,receipt="challenge:fastRelay",title="Быстрая связь"}
function Atlas.speedRelayReady(p)
    local row=Atlas.speedRelay
    return p.system==row.system and p.seen.jade==true and not p.completed[row.receipt]
end
Atlas.rareEvents={
    {id="rareRescue",system="nacre",zone=5,name="SOS: эвакуация",offset=0,seconds=4,radius=190,stop=125,reward=15,retreat="port",action="Забрать капсулу",delivered="Экипаж спасён"},
    {id="rareCourier",system="thalas",zone=8,name="Потерянный курьер",offset=300,seconds=7,radius=220,stop=150,reward=24,retreat="gate",action="Считать грузовой журнал",delivered="Журнал передан Дозору"},
    {id="rareBeacon",system="rune",zone=10,name="Молчащий маяк",offset=600,seconds=5,radius=350,stop=255,reward=28,retreat="echo",action="Принять эхо издалека",delivered="Сигнал доставлен в архив"},
}
Atlas.rareById={}
Atlas.rareBySystem={}
for i,row in ipairs(Atlas.rareEvents) do
    local sys=Atlas.systems[row.system]
    local zone=Atlas.patrols[row.zone]
    row.index=i
    -- Keep the signal on the retreat-facing side of the sector; a pilot can
    -- backtrack towards protection without crossing the entire hostile pocket.
    row.pos=zone.pos+(sys.byId[row.retreat].pos-zone.pos).Unit*520
    row.site={id=row.id,index=123+i,pos=row.pos,radius=row.radius,stop=row.stop,tag="СИГНАЛ",name=row.name,rare=true}
    sys.courses[row.site.index]=row.site
    sys.byId[row.id]=row.site
    Atlas.rareById[row.id]=row
    Atlas.rareBySystem[row.system]=row
end
-- Optional archival route, unrelated to C/D deliveries or timed radio events.
-- Three small signal points near protected landmarks, not new stations or gates.
Atlas.archiveTrail={
    {id="archiveLoom",system="nacre",anchor="lab",offset=V(0,480,0),name="Старый буфер Линзы",radius=175,stop=120,seconds=4,reward=5,
        clue="Найдите заброшенный навигационный буфер над Линзой.",lore="До нынешних Врат три узла сети «Перигей» предупреждали пилотов о погоде и безопасных коридорах. След указывает на Талас."},
    {id="archiveGarden",system="thalas",anchor="garden",offset=V(0,520,0),name="Забытый ретранслятор",radius=175,stop=120,seconds=5,reward=10,
        clue="Прочтите отключённое реле над Садами.",lore="Сеть питали гражданские станции. Когда иссяк кристаллический преобразователь, пилоты сохранили карту в архиве Кромки."},
    {id="archiveEcho",system="rune",anchor="echo",offset=V(0,500,0),name="Световая аномалия Эха",radius=175,stop=120,seconds=6,reward=15,
        clue="Примите отражение сигнала над архивом Эхо.",lore="Перигей был общим путеводителем, а не тайным маршрутом. Последняя запись просит никогда не скрывать безопасные пути от других пилотов."},
}
Atlas.archiveById={}
for i,row in ipairs(Atlas.archiveTrail) do
    local sys=Atlas.systems[row.system]
    row.index=i
    row.pos=sys.byId[row.anchor].pos+row.offset
    -- One reserved course index per system; the systems have separate tables.
    row.site={id=row.id,index=127,pos=row.pos,radius=row.radius,stop=row.stop,tag="АРХИВ",name=row.name,archive=true}
    sys.courses[row.site.index]=row.site
    sys.byId[row.id]=row.site
    Atlas.archiveById[row.id]=row
end
-- A voluntary, non-economic survey at two remote neutral debris formations.
-- Observation points are outside the physical rocks, not navigation sites.
Atlas.neutralNotes={
    {id="neutralRidge",system="thalas",cluster="thalasRidge",pos=V(4200,900,-2550),radius=170,seconds=4,receipt="neutral:ridge",
        name="Каменный веер",clue="В Таласе, в стороне от маршрута к Нефриту: ищите камни. Ориентир ведёт к безопасной точке наблюдения.",
        lore="Спектр камней совпадает с породой Нефрита. Трещины и россыпь говорят о естественном распаде; следов переработки нет. Это контрольный образец для архива."},
    {id="neutralShards",system="rune",cluster="runeShards",pos=V(-3700,950,3650),radius=170,seconds=5,receipt="neutral:shards",
        name="Тихий караван",clue="В Руне, в стороне от Арки: ищите цепочку металлических секций. Сверьте её с первым образцом на безопасной дистанции.",
        lore="У обломков одинаковые сплавы и следы стыковки, но нет природной трещиноватости. Сравнение с Таласом подтверждает: это рассеянные секции старого грузового каравана. Маршрут утрачен, запись сохранена."},
}
function Atlas.neutralNext(p)
    for i,row in ipairs(Atlas.neutralNotes) do
        if not p.completed[row.receipt] then return row,i-1 end
    end
    return nil,#Atlas.neutralNotes
end
function Atlas.neutralAt(p,mode,pos)
    local row=Atlas.neutralNext(p)
    if row and p.system==row.system and mode=="space" and (pos-row.pos).Magnitude<=row.radius
        and Atlas.protected(Atlas.systems[row.system],pos) then return row end
end
function Atlas.archiveKey(row) return "archive:"..row.id end
function Atlas.archiveNext(p)
    for i,row in ipairs(Atlas.archiveTrail) do
        if not p.completed[Atlas.archiveKey(row)] then return row,i-1 end
    end
    return nil,#Atlas.archiveTrail
end
function Atlas.archiveAt(p,mode,pos)
    local row=Atlas.archiveNext(p)
    if row and p.system==row.system and mode=="space" and (pos-row.pos).Magnitude<=row.radius then return row end
end
function Atlas.rareWindow(row,now)
    local elapsed=(now-row.offset)%900
    return elapsed<240,elapsed<240 and 240-elapsed or 900-elapsed
end
function Atlas.rareOpen(p,now)
    local row=Atlas.rareBySystem[p.system]
    if row and not p.completed["rare:"..row.id] then
        local open,left=Atlas.rareWindow(row,now)
        if open then return row,left end
    end
end
function Atlas.rareDelivery(row,p,mode,pos)
    if not row or p.system~=row.system then return false end
    if row.retreat=="port" then return mode=="dock" end
    local site=Atlas.systems[row.system].byId[row.retreat]
    return mode=="space" and (pos-site.pos).Magnitude<=site.radius
end
function Atlas.window(now) return math.floor(now/900) end
function Atlas.available(row,now)
    return row.risk~=4 or Atlas.window(now)%4==0
end
function Atlas.duration(p,row)
    -- Ordinary surveys and dangerous radio signals share the same scanner.
    local base=row.duration or row.seconds
    if p.ship~=3 or not Atlas.specialized(p,3) then return base end
    if Atlas.specialTier(p,3)==2 then return math.max(1,math.ceil(base*Atlas.special[3].rare.scan)) end
    return math.max(2,math.ceil(base*.65))
end
function Atlas.surveyAt(sys,pos)
    if sys.id~="nacre" then return end
    for _,row in ipairs(Atlas.signals) do
        if (row.pos-pos).Magnitude<=row.site.radius then return row end
    end
end
function Atlas.clearLane(pos,x,y)
    local axis=y-x
    local d=pos-x
    local t=math.clamp(d:Dot(axis)/axis:Dot(axis),0,1)
    return (pos-(x+axis*t)).Magnitude<220
end
function Atlas.portSafe(sys) return sys.peaceful and 700 or sys.safe end
function Atlas.safeLane(sys,pos)
    if raid.enabled then
        if sys.id==raid.system then
            return not raid.arena.enabled or (pos-raid.arena.pos).Magnitude>raid.arena.r
        elseif sys.id=="nacre" and Atlas.clearLane(pos,sys.byId.port.pos,raid.entry.pos) then
            return true
        end
    end
    if settlement.enabled then
        if sys.id==settlement.system then
            return not settlement.arena.enabled or (pos-settlement.arena.pos).Magnitude>settlement.arena.r
        elseif sys.id=="nacre" and Atlas.clearLane(pos,sys.byId.port.pos,settlement.entry.pos) then
            return true
        end
    end
    if pos.Magnitude<=Atlas.portSafe(sys) then return true end
    local h=sys.byId
    if sys.peaceful then
        -- All charted trade and story routes remain safe, even near a pirate
        -- pocket. The sector markers are intentionally not in sys.sites.
        for i,site in ipairs(sys.sites) do
            if (pos-site.pos).Magnitude<=700 then return true end
            for j=1,i-1 do
                if Atlas.clearLane(pos,site.pos,sys.sites[j].pos) then return true end
            end
        end
    else
        if Atlas.clearLane(pos,h.lab.pos,h.gate.pos) then return true end
        for _,site in ipairs(sys.sites) do
            if (site==h.lab or site==h.gate or site==h.ice or site==h.belt) and Atlas.clearLane(pos,h.port.pos,site.pos) then return true end
            if (site.to or site.id=="lab") and (pos-site.pos).Magnitude<=700 then return true end
        end
    end
    return false
end
function Atlas.protected(sys,pos)
    if raid.enabled and sys.id==raid.system then
        return not raid.arena.enabled or (pos-raid.arena.pos).Magnitude>raid.arena.r
    end
    if settlement.enabled and sys.id==settlement.system then
        return not settlement.arena.enabled or (pos-settlement.arena.pos).Magnitude>settlement.arena.r
    end
    if Atlas.safeLane(sys,pos) then return true end
    if not sys.peaceful then return false end
    -- Regions described as peaceful still have optional, well-marked pockets.
    for _,zone in ipairs(Atlas.patrols) do
        if zone.optional and zone.system==sys.id and (pos-zone.pos).Magnitude<=zone.r+1700 then return false end
    end
    return true
end

-- Player combat is deliberately limited to the two announced Rune pockets.
function Atlas.pvpSector(sys,pos)
    if raid.enabled and raid.arena.enabled and sys.id==raid.system then
        if (pos-raid.arena.pos).Magnitude<=raid.arena.r then return raid.arena end
        return nil
    end
    if settlement.enabled and settlement.arena.enabled and sys.id==settlement.system then
        if (pos-settlement.arena.pos).Magnitude<=settlement.arena.r then return settlement.arena end
        return nil
    end
    if sys.id~="rune" or Atlas.protected(sys,pos) then return nil end
    local zone=Atlas.pirateAt(sys,pos)
    if zone and (zone.id=="runeWatch" or zone.id=="runeDen") then return zone end
end
Atlas.pvpReach=520 -- abstract gameplay interaction distance, not projectile physics
-- Shared markers identify only ordinary sites each receiving pilot already
-- knows; they never disclose a dynamic objective or an actor's position.
function Atlas.sharedWaypoint(p,sys,site)
    if not site or p.system~=sys.id or not site.index or sys.sites[site.index]~=site
        or site.id=="rift" or site.id=="wreck" then return false end
    if (site.raid or site.raidStage) and not Atlas.raidAccess(p) then return false end
    if site.settlement and not Atlas.settlementAccess(p) then return false end
    if site.to and (not p.seen.lab or (site.key and not p.seen[site.key])) then return false end
    if site.landmark and not (p.visits and p.visits[site.id]) then return false end
    if Atlas.discoveries[site.id] and not p.seen[site.id] then return false end
    if site.id=="echo" and not p.seen.echo then return false end
    return true
end
-- Predict the closest point on the current velocity segment. Do not
-- warn pilots flying parallel to, or away from, the danger area.
function Atlas.warning(p,pos,velocity,now)
    local sys=Atlas.systems[p.system]
    if not sys or Atlas.safeLane(sys,pos) then return end
    local factor=p.ship==3 and (Atlas.specialTier(p,3)==2 and Atlas.special[3].rare.warning or 1.5) or 1
    local closest,when,risk,seconds
    for _,z in ipairs(Atlas.patrols) do
        if z.system~=sys.id or (not z.optional and not Atlas.available(Atlas.signals[z.risk],now)) then continue end
        local d=z.pos-pos
        if d.Magnitude<=z.r then return z.name,true,z.risk end
        local t=math.clamp(d:Dot(velocity)/math.max(1,velocity:Dot(velocity)),0,Atlas.warningTime*factor)
        if ((d-velocity*t).Magnitude<=z.r+90 or d.Magnitude<=z.r+320*factor) and (not when or t<when) then
            closest,when,risk=z.name,t,z.risk
            local speed=velocity.Magnitude
            local along=speed>0 and d:Dot(velocity)/speed or 0
            local gap=z.r*z.r-d:Dot(d)+along*along
            seconds=along>0 and gap>=0 and math.ceil((along-math.sqrt(gap))/speed) or nil
        end
    end
    return closest,false,risk,seconds
end
Atlas.range=770
Atlas.rocketRange=1000
-- A five-digit appearance key contains active levels only, in module order.
function Atlas.loadout(p)
    local key=0
    for _,m in ipairs(Atlas.modules) do
        key=key*10+math.min(p.level[m.key],Atlas.maxLevel(m,p.ship))
    end
    return key+Atlas.specialTier(p,p.ship)*100000
end
Atlas.goods={{key="ore",name="Кобальт"},{key="cells",name="Батареи"},{key="silk",name="Биошёлк"}}
function Atlas.reserved(p)
    local q=p.postal
    return q and q.step==2 and q.mode=="own" and 2 or 0
end
function Atlas.ordinaryCargo(p)
    return p.ore+p.cells+p.silk+Atlas.reserved(p)
end
-- Profile validates the complete ledger before runtime; Atlas stays dependency
-- free. Invalid V7 runtime state must not create free hold.
function Atlas.stationCargo(p)
    if p.version~=7 then return 0 end
    local ledger=p.tycoon
    if type(ledger)~="table" or ledger.schema~=2 or type(ledger.carriers)~="table" or type(ledger.carriers[1])~="table" then return math.huge end
    local m=ledger.carriers[1].manifest
    if not m then return 0 end
    if type(m.batches)~="table" or #m.batches<1 or #m.batches>64 then return math.huge end
    return #m.batches*4
end
function Atlas.cargo(p)
    return Atlas.ordinaryCargo(p)+Atlas.stationCargo(p)
end
-- Freight licensing is a reason to operate the slow cargo hull rather than
-- using a cheap interceptor as the optimal trader. Story invoices use a
-- quote without a hull and retain their original reputation-based rate.
function Atlas.freightDiscount(p)
    if p.ship==4 then return p.rep["Артель"]>=8 and 10 or 5 end
    if p.ship==nil then return p.rep["Артель"]>=8 and 5 or 0 end
    return 0
end
-- An hourly regional dispatch schedule: six ten-minute periods, with demand
-- pressure offset by region/resource. It is the same on every server. Stable
-- tutorial/quest quotes are intentionally excluded; no save fields are needed.
Atlas.marketPeriod=600
local marketPressure={-1,-1,0,1,1,0}
local marketOffsets={nacre={ore=0,cells=4,silk=2},thalas={ore=2,cells=1,silk=5},rune={ore=4,cells=3,silk=0}}
function Atlas.marketPhase(p,now)
    if not p.ship or not p.seen or not p.seen.jade or p.rep["Артель"]<8 then return -1 end
    return math.floor((now or os.time())/Atlas.marketPeriod)%#marketPressure
end
function Atlas.marketStatus(p,key,system,now)
    local phase=Atlas.marketPhase(p,now)
    if phase<0 then return "стабильно" end
    local pressure=marketPressure[(phase+marketOffsets[system or p.system][key])%#marketPressure+1]
    return ({[-1]="избыток",[0]="норма",[1]="дефицит"})[pressure]
end
local function marketPrices(system,key,phase,discount)
    local base=system.market[key]
    local buy,sell=base[1],base[2]
    if phase>=0 then
        local pressure=marketPressure[(phase+marketOffsets[system.id][key])%#marketPressure+1]
        if buy>0 then
            buy+=pressure<0 and -1 or pressure>0 and 3 or 0
        end
        sell+=2*pressure
        -- Even a discounted freighter cannot buy during surplus and later
        -- resell at this same station for a gain. This cap spans all phases.
        if base[1]>0 then sell=math.min(sell,math.ceil((base[1]-1)*.9)-1) end
    end
    return math.ceil(buy*(1-discount/100)),sell
end
function Atlas.prices(p,key,destination,now)
    local system=Atlas.systems[p.system]
    local phase=Atlas.marketPhase(p,now)
    local buy,sell=marketPrices(system,key,phase,p.ship==nil and Atlas.freightDiscount(p) or 0)
    local remote=Atlas.systems[destination or system.byId.gate.to]
    local _,abroad=marketPrices(remote,key,phase,0)
    return buy,sell,abroad
end
-- Only a whole discounted batch that exceeds every other hull's legal
-- capacity qualifies. Individual purchases never borrow a freight tariff.
function Atlas.purchase(p,key,fill,now)
    local buy=Atlas.prices(p,key,nil,now)
    local free=math.max(0,Atlas.hold(p,p.ship)-Atlas.cargo(p))
    if buy<=0 then return buy,0,0 end
    local discount=fill and Atlas.freightDiscount(p) or 0
    if discount>0 then
        local bulk=marketPrices(Atlas.systems[p.system],key,Atlas.marketPhase(p,now),discount)
        local n=math.min(free,math.floor(p.credits/bulk))
        if n>=Atlas.freightThreshold then return bulk,n,discount end
    end
    return buy,math.min(fill and free or math.min(free,1),math.floor(p.credits/buy)),0
end
-- Local buyer depth for established merchants, also before the Jade visit:
-- the first ordinary-hull-sized profitable foreign batch keeps the listed rate. Excess freight gets at most 3 less per ton,
-- while every originally profitable lot keeps at least one credit of margin.
function Atlas.saleQuote(p,key,now)
    now=now or os.time()
    local _,sell=Atlas.prices(p,key,nil,now)
    local total=p[key]*sell
    if p.ship~=4 or (key~="cells" and key~="silk") or p.rep["Артель"]<8 then return total,0 end
    -- Exact C05 eligibility (Chapter.active for C05); its story sale keeps
    -- the previous price, including the final part of a partial delivery.
    local done=p.chapter2 and p.chapter2.done
    if key=="silk" and p.system=="nacre" and p.sail and done and done.C03 and not done.C05 then return total,0 end
    local remaining,eligible,markdown=p[key],0,0
    local cutoff=Atlas.freightThreshold-1
    for _,lot in ipairs(p.lots and p.lots[key] or {}) do
        if remaining<=0 then break end
        local n=math.min(remaining,math.max(0,math.floor(lot.count)))
        remaining-=n
        if n>0 and Atlas.systems[lot.origin] and lot.origin~=p.system and sell>lot.cost then
            local excess=math.max(0,eligible+n-cutoff)-math.max(0,eligible-cutoff)
            markdown+=excess*math.min(3,math.max(0,sell-lot.cost-1))
            eligible+=n
        end
    end
    return total-markdown,markdown
end
-- Pack displayed phase and freight class into the existing bounded numeric
-- command argument. A returned phase has identical prices after an hour.
-- Raw 1..3 is kept for legacy internal commands; their price is server-only.
local marketRegion={nacre=0,thalas=1,rune=2}
Atlas.marketArgumentMax=384
-- Whole-sale totals are at most 74 grandfathered tons * 46 credits < 4096.
-- The extra high block is reserved for sellGoods, never buy/fill/other actions.
Atlas.saleArgumentMax=Atlas.marketArgumentMax*4097
function Atlas.marketQuote(p,index,now)
    local _,_,discount=Atlas.purchase(p,Atlas.goods[index].key,true,now)
    local freight=discount/5
    -- Regions occupy disjoint 128-number blocks. The old Nacre codes stay
    -- stable, and the same phase/discount in another port is never a quote
    -- for a different local market.
    return index+4*(Atlas.marketPhase(p,now)+2)+32*freight+128*marketRegion[p.system]
end
function Atlas.saleArgument(p,index,now)
    now=now or os.time()
    local total=Atlas.saleQuote(p,Atlas.goods[index].key,now)
    return Atlas.marketQuote(p,index,now)+Atlas.marketArgumentMax*(total+1)
end
function Atlas.marketIndex(p,arg,now,sale)
    now=now or os.time()
    local limit=sale and Atlas.saleArgumentMax or Atlas.marketArgumentMax
    if type(arg)~="number" or arg%1~=0 or arg<1 or arg>limit then return end
    if arg<=#Atlas.goods then return arg end -- legacy: current authoritative price only
    local index=arg%4
    if index<1 or index>#Atlas.goods then return end
    if arg>Atlas.marketArgumentMax then
        if sale and arg==Atlas.saleArgument(p,index,now) then return index end
        return
    end
    if arg~=Atlas.marketQuote(p,index,now) then return end
    if sale then
        local _,markdown=Atlas.saleQuote(p,Atlas.goods[index].key,now)
        if markdown>0 then return end -- older displayed tariff lacks the actual total
    end
    return index
end
Atlas.surface=V(0,24000,0)
Atlas.samples={V(0,0,-250),V(280,0,-460),V(-360,0,-375)}
Atlas.beacons={
    {name="Заря",pos=Atlas.surface+V(0,0,-319),stop=46},
    {name="Зенит",pos=Atlas.surface+V(418,0,-120),stop=46},
    {name="Закат",pos=Atlas.surface+V(-235,0,292),stop=46},
}
Atlas.scanSeconds=3
Atlas.expeditionReward=180
Atlas.discoveries={lab=30,jade=45,gas=40}
Atlas.jobIndex={}
for i,job in ipairs(Atlas.jobs) do
    assert(not Atlas.jobIndex[job.id],"duplicate job")
    Atlas.jobIndex[job.id]=i
end
function Atlas.maxLevel(m,ship)
    return Atlas.ships[ship].caps[m.key] or 0
end
function Atlas.capacity(p,ship)
    local spec=Atlas.ships[ship]
    local extra=0
    if ship==4 then
        local tier=Atlas.specialTier(p,ship)
        if tier>0 then extra=Atlas.special[4].hold end
        if tier==2 then extra+=Atlas.special[4].rare.hold end
    end
    return spec.hold+math.min(spec.caps.hold,p.level.hold)*2+extra
end
Atlas.freightThreshold=1
for id in ipairs(Atlas.ships) do
    if id~=4 then Atlas.freightThreshold=math.max(Atlas.freightThreshold,Atlas.capacity({level={hold=math.huge}},id)+1) end
end
function Atlas.hold(p,ship)
    -- V7 grandfathered goods survive reads, but never give new room.
    if p.version==7 then return Atlas.capacity(p,ship) end
    return math.max(Atlas.capacity(p,ship),p.legacyHold or 0)
end
-- Read-only shipyard projection. Switching hulls discards grandfathered
-- cargo space; shared purchased levels and the candidate's actual special
-- modules follow exactly the same rules as authoritative flight stats.
Atlas.scoutGrantDiscount=770
Atlas.scoutGrantStages=5
function Atlas.scoutGrantMissing(p)
    local done=p.completed or {}
    local missing={}
    if not (done["faction:spectrumAtlas"]==true and done["faction:spectrumDeepAtlas"]==true) then table.insert(missing,"Атлас Кромки") end
    for _,row in ipairs(Atlas.archiveTrail) do
        if done[Atlas.archiveKey(row)]~=true then table.insert(missing,"3 архива") break end
    end
    if not (done["faction:fieldAtlas"]==true and done[Atlas.fieldStart]==true and Atlas.fieldProgress(p)==#Atlas.fieldRoute) then
        table.insert(missing,"Полевой атлас")
    end
    if p.sail~=true then table.insert(missing,"Экспедиция") end
    if done["rare:rareBeacon"]~=true then table.insert(missing,"Маяк P3") end
    return missing
end
-- The completed research receipts are already server-owned and persistent.
-- Ownership spends the entitlement once; no cash, coupon or additional field.
function Atlas.shipPrice(p,id)
    local base=Atlas.ships[id]
    if not base then return end
    if id==3 and p.owned and not p.owned["3"] then
        local missing=Atlas.scoutGrantMissing(p)
        return #missing==0 and base.price-Atlas.scoutGrantDiscount or base.price,missing
    end
    return base.price,nil
end

function Atlas.shipPreview(p,id)
    local base=Atlas.ships[id]
    if not base then return end
    local candidate=table.clone(p)
    candidate.ship,candidate.legacyHold=id,nil
    local stats=Atlas.stats(candidate)
    local capacity=Atlas.capacity(candidate,id)
    local cargo=Atlas.cargo(p)
    local cargoGoal
    for _,row in ipairs(Atlas.factionContracts) do
        if row.id=="artelDeepFreight" then cargoGoal=row.goal break end
    end
    local price,grantMissing=Atlas.shipPrice(p,id)
    return {base=table.clone(base),stats=stats,capacity=capacity,cargo=cargo,price=price,grantMissing=grantMissing,
        excess=math.max(0,cargo-capacity),owned=p.owned[tostring(id)]==true,
        boss=Atlas.bossEligible(candidate),defense=stats.hp+stats.armor+stats.shield,
        freight=cargoGoal~=nil and capacity-Atlas.reserved(p)>=cargoGoal,cargoGoal=cargoGoal}
end

-- A pilot can leave the expedition and resume from any system.
function Atlas.destination(p,mode)
    if p.sail then
        if p.ending then return nil end
        if mode=="surface" then return "ascent" end
        return p.system=="nacre" and "port" or "gate"
    end
    if p.system=="nacre" then return p.seen.lab and "gate" or "lab" end
    if p.system=="thalas" then return p.seen.jade and "arch" or "jade" end
    if mode=="surface" then return p.beacons<#Atlas.beacons and "beacon" or "ascent" end
    if p.beacons<#Atlas.beacons then return "amber" end
    if not p.seen.echo then return "echo" end
    return "port"
end
return Atlas
