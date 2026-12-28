-- Flight coordinates are local to one system. IDs are stable save keys.
local V = Vector3.new
local Atlas = {active="nacre", galaxies={
    veil={name="Вуаль", systems={"nacre","thalas"}},
    rim={name="Кромка", systems={"rune"}},
}}
Atlas.systems = {
    nacre = {
        galaxy="veil", name="Нейра", edge=6600, safe=530,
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
for key,system in pairs(Atlas.systems) do
    system.id=key
    system.byId={}
    for i,site in ipairs(system.sites) do
        site.index=i
        system.byId[site.id]=site
    end
    for _,place in ipairs(Atlas.guides[key].places) do
        system.byId[place.id].landmark=place
    end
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
    for _,s in ipairs((system or Atlas.system).sites) do
        if (pos-s.pos).Magnitude<=s.radius then return s end
    end
end
Atlas.ships={
    {name="Стриж",kind="Истребитель",price=0,speed=180,turn=2.1,hp=110,armor=55,shield=90,gun=18,hold=12},
    {name="Шило",kind="Перехватчик",price=1350,speed=264,turn=2.95,hp=85,armor=36,shield=85,gun=23,hold=8},
    {name="Лоцман",kind="Разведчик",price=2200,speed=225,turn=2.3,hp=135,armor=60,shield=148,gun=18,hold=18},
    {name="Баржа",kind="Транспорт",price=4200,speed=146,turn=1.45,hp=168,armor=132,shield=120,gun=20,hold=32},
    {name="Оплот",kind="Тяжёлый",price=4900,speed=138,turn=1.34,hp=234,armor=178,shield=162,gun=34,hold=18},
}
Atlas.modules={
    {key="gun",name="Лазеры",base=240,step=5,unit="урон"},
    {key="shield",name="Генератор щита",base=240,step=18,unit="щит"},
    {key="speed",name="Двигатели",base=260,step=18,unit="скорость"},
    {key="hp",name="Обшивка",base=220,step=24,unit="корпус"},
    {key="hold",name="Трюм",base=380,step=2,unit="мест"},
}
function Atlas.cost(m,level) return m.base*(level+1) end
function Atlas.stats(p)
    local stats=table.clone(Atlas.ships[p.ship])
    for _,m in ipairs(Atlas.modules) do stats[m.key]+=p.level[m.key]*m.step end
    stats.hold=Atlas.hold(p,p.ship)
    if p.relic then stats.gun+=3 end
    return stats
end
Atlas.jobs={
    {id="hunt",name="Зачистка разлома",faction="Дозор",goal=2,reward=95,site="rift",desc="Дозор ищет конвой. Найдите обеих Ос"},
    {id="ore",name="Сырьё для верфи",faction="Артель",goal=6,reward=55,site="belt",desc="Для анализа обломков добудьте 6 т руды"},
    {id="scan",name="Полярное сияние",faction="Спектр",goal=1,reward=65,site="ice",desc="Инея хранит голос. Возьмите образец"},
}
Atlas.enemies={
    {name="Оса 01",home=V(-46,12,-1190),speed=102,hp=72,shield=38,armor=16,dmg=8,reward=280},
    {name="Оса 02",home=V(155,62,-1490),speed=115,hp=90,shield=44,armor=18,dmg=9,reward=300},
    {name="Корсар",home=V(1010,-350,1660),speed=124,hp=185,shield=95,armor=40,dmg=15,reward=490},
}
Atlas.range=770
Atlas.rocketRange=1000
Atlas.rockets=6
Atlas.goods={{key="ore",name="Кобальт"},{key="cells",name="Батареи"},{key="silk",name="Биошёлк"}}
function Atlas.reserved(p)
    local q=p.postal
    return q and q.step==2 and q.mode=="own" and 2 or 0
end
function Atlas.cargo(p)
    return p.ore+p.cells+p.silk+Atlas.reserved(p)
end
function Atlas.prices(p,key,destination)
    local system=Atlas.systems[p.system]
    local prices=system.market[key]
    local discount=p.rep["Артель"]>=8 and .95 or 1
    local remote=Atlas.systems[destination or system.byId.gate.to]
    return math.ceil(prices[1]*discount),prices[2],remote.market[key][2]
end
Atlas.surface=V(0,12000,0)
Atlas.samples={V(0,0,-250),V(280,0,-460),V(-360,0,-375)}
Atlas.beacons={
    {name="Заря",pos=Atlas.surface+V(0,0,-319),stop=46},
    {name="Зенит",pos=Atlas.surface+V(418,0,-120),stop=46},
    {name="Закат",pos=Atlas.surface+V(-235,0,292),stop=46},
}
Atlas.scanSeconds=3
Atlas.expeditionReward=180
Atlas.discoveries={lab=30,jade=45,gas=40,wreck=85}
Atlas.jobIndex={}
for i,job in ipairs(Atlas.jobs) do
    assert(not Atlas.jobIndex[job.id],"duplicate job")
    Atlas.jobIndex[job.id]=i
end
function Atlas.maxLevel(m) return m.key=="gun" and 4 or 3 end
function Atlas.hold(p,ship)
    return math.max(Atlas.ships[ship].hold+p.level.hold*2,p.legacyHold or 0)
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
