-- Pure UI projection of existing progression. Never issues commands or mutates a profile.
local Tree={}
local function whole(n,max)
    return type(n)=="number" and n>=0 and n%1==0 and n<=max
end
local function available(complete,ready)
    return complete and "completed" or ready and "available" or "locked"
end
local function invalid() return {valid=false,branches={},reason="Данные профиля недоступны"} end
local function build(A,R,s)
    if type(s)~="table" then return invalid() end
    local p=s.p
    if type(p)~="table" or not whole(p.ship,#A.ships) or not A.ships[p.ship] or type(p.owned)~="table" or p.owned[tostring(p.ship)]~=true then return invalid() end
    if not whole(p.credits,1e9) or type(p.level)~="table" or type(p.completed)~="table" or type(p.seen)~="table" or type(p.chapter2)~="table" or type(p.chapter2.done)~="table" then return invalid() end
    if type(p.rep)~="table" or type(p.survey)~="table" or not A.systems[p.system] or (s.mode~="dock" and s.mode~="space" and s.mode~="surface" and s.mode~="down" and s.mode~="walk") then return invalid() end
    if not whole(p.ore,1e9) or not whole(p.cells,1e9) or not whole(p.silk,1e9) then return invalid() end
    for _,m in ipairs(A.modules) do
        local max=0; for id in ipairs(A.ships) do max=math.max(max,A.maxLevel(m,id)) end
        if not whole(p.level[m.key],max) then return invalid() end
    end
    for _,spec in pairs(A.special) do if type(p.rep[spec.rare.faction])~="number" then return invalid() end end
    local normalPort=s.mode=="dock" and p.system~=A.settlement.system and p.system~=A.raid.system
    local settlementPort=s.mode=="dock" and p.system==A.settlement.system and not s.stationPending
    local tree={valid=true,branches={}}
    local function branch(id,title)
        local b={id=id,title=title,nodes={}}
        table.insert(tree.branches,b)
        return b.nodes
    end
    local function node(list,o)
        o.requires=o.requires or {}
        table.insert(list,o)
        return o
    end
    -- All five existing hulls are independent purchases, not a linear prerequisite chain.
    local hulls=branch("hulls","Корабли")
    for id,ship in ipairs(A.ships) do
        local q=A.shipPreview(p,id)
        local owned=q.owned
        local ready=q.excess==0 and (owned or p.credits>=q.price)
        local reason=q.excess>0 and ("Разгрузите "..q.excess.." т") or not owned and p.credits<q.price and "Недостаточно кредитов" or nil
        local n=node(hulls,{id="hull:"..id,title=ship.name,kind="hull",state=available(owned,ready),price=q.price,
            detail=ship.kind.." · трюм "..q.capacity.." т",reason=reason,active=p.ship==id,equippable=ready,actionReady=normalPort and ready and p.ship~=id})
        if q.grantMissing then
            n.grantMissing=q.grantMissing
            n.grantDiscount=A.scoutGrantDiscount
        end
    end
    -- Purchased levels are shared; a selected hull can equip only its compatible cap.
    for index,m in ipairs(A.modules) do
        local rows=branch("module:"..m.key,m.name)
        local max=0
        for id in ipairs(A.ships) do max=math.max(max,A.maxLevel(m,id)) end
        local level=p.level[m.key]

        local cap=A.maxLevel(m,p.ship)
        for tier=1,max do
            local prior=tier>1 and {"module:"..m.key..":"..(tier-1)} or {}
            local price=A.cost(m,tier-1)
            local compatible={}
            for id,ship in ipairs(A.ships) do if A.maxLevel(m,id)>=tier then table.insert(compatible,ship.name) end end
            local done=tier<=level
            local ready=tier==level+1 and tier<=cap and p.credits>=price
            local reason=done and tier>cap and "Куплено; несовместимо с текущим корпусом"
                or tier>cap and ("Подходящие корпуса: "..table.concat(compatible,", "))
                or tier>level+1 and ("Сначала уровень "..(tier-1))
                or not done and p.credits<price and "Недостаточно кредитов" or nil
            if done and tier<=cap then reason=nil end
            local detail="+"..m.step.." "..m.unit..(m.armor and (" · +"..m.armor.." брони") or "")
            node(rows,{id="module:"..m.key..":"..tier,title=m.name.." "..tier,kind="module",state=available(done,ready),
                price=price,requires=prior,detail=detail,reason=reason,equipped=done and tier<=cap,
                compatible=compatible,actionReady=normalPort and ready})
        end
    end
    local special=branch("special","Профильные модули")
    for id,ship in ipairs(A.ships) do
        local spec=A.special[id]
        if spec then
            local tier=A.specialTier(p,id)
            local state=A.specialState(p,id)
            local price=spec.price-(p.survey.coupon and 60 or 0) -- same coupon rule as Profile.port
            local canBase=state=="base" and p.credits>=price
            local canRare=state=="ready" and p.credits>=spec.rare.price
            local function reason(done,ready,why)
                if done or ready then return nil end
                return why
            end
            node(special,{id="special:"..id..":1",title=ship.name.." · "..spec.name,kind="special",state=available(tier>=1,canBase),
                requires={"hull:"..id},price=price,detail=spec.info,reason=reason(tier>=1,canBase,state=="no" and "Сначала купите корабль" or "Недостаточно кредитов"),
                actionReady=normalPort and p.ship==id and canBase})
            local rare=spec.rare
            node(special,{id="special:"..id..":2",title=ship.name.." · "..rare.name,kind="special",state=available(tier==2,canRare),
                requires={"special:"..id..":1"},price=rare.price,detail=rare.info,requirement=rare.requirement,receipt=rare.unlock,
                reputation={faction=rare.faction,minimum=rare.rep},reason=reason(tier==2,canRare,
                    (state=="no" or state=="base") and "Сначала обычный модуль" or (state=="contract" or state=="rep") and rare.requirement or "Недостаточно кредитов"),
                actionReady=normalPort and p.ship==id and canRare})
        end
    end
    local unlocks=branch("access","Открытие новых систем")
    local function ref(id,title,done)
        return node(unlocks,{id=id,title=title,kind="reference",state=done and "completed" or "locked"})
    end
    ref("access:lab","Ключ Линзы",p.seen.lab==true)
    ref("access:jade","Нефрит",p.seen.jade==true)
    ref("access:sail","Экспедиция «Три огня»",p.sail==true)
    ref("access:C03","Поручение C03",p.chapter2.done.C03==true)
    ref("access:C10","Поручение C10",p.chapter2.done.C10==true)
    local stationAccess=A.settlementAccess(p)==true
    local raidAccess=A.raidAccess(p)==true
    node(unlocks,{id="access:station",title=A.systems[A.settlement.system] and A.systems[A.settlement.system].name or "Внешние Верфи",
        state=available(stationAccess,false),kind="access",requires={"access:lab","access:jade","access:sail","access:C03"},
        reason=not stationAccess and "Нужны ключи, экспедиция и C03" or nil})
    node(unlocks,{id="access:raid",title=A.systems[A.raid.system] and A.systems[A.raid.system].name or "Пепельная окраина",
        state=available(raidAccess,false),kind="access",requires={"access:lab","access:jade","access:sail","access:C10"},
        reason=not raidAccess and "Нужны ключи, экспедиция и C10" or nil})
    local levels=branch("station","Личная станция")
    local n=R.level(p)
    local district=p.settlementDistrict and A.settlement.districtById[p.settlementDistrict]
    local stationValid=n~=nil and (n==0 and not p.settlementDistrict or n>0 and district~=nil)
    local reasonText={invalid_progress="Некорректный прогресс станции",not_next_level="Предыдущий этап",missing_lab="Нужен ключ Линзы",
        missing_jade="Нужен Нефрит",missing_expedition="Нужна экспедиция",missing_c03="Нужен C03",project_required="Завершите проект",
        insufficient_credits="Недостаточно кредитов",invalid_credits="Некорректные кредиты",not_current_project="Предыдущий этап",already_complete="Выполнено"}
    for i,row in ipairs(R.levels) do
        local done=stationValid and n>=i
        local ready,why=R.canPurchase(p,i)
        ready=stationValid and stationAccess and ready
        local prev=i==1 and {"access:station"} or {row.requiresProject}
        node(levels,{id=row.receipt,title=row.title,kind="station",state=available(done,ready),requires=prev,price=row.price,
            detail=row.benefit,reason=not done and not ready and (not stationValid and reasonText.invalid_progress or reasonText[why] or "Недоступно") or nil,
            actionReady=settlementPort and ready,needsDistrict=i==1 and not done})
        local project=R.projects[i]
        if project then
            local doneProject=stationValid and p.completed[project.receipt]==true
            local can,whyProject=R.canProject(p,project.id)
            can=stationValid and stationAccess and can
            node(levels,{id=project.receipt,title=project.title,kind="project",state=available(doneProject,can),requires={row.receipt},
                detail=project.objective,seconds=project.seconds,reason=not doneProject and not can and
                (not stationValid and reasonText.invalid_progress or reasonText[whyProject] or "Недоступно") or nil,
                actionReady=can and p.system==A.settlement.system and s.mode=="space" and not s.stationPending})
        end
    end
    if A.settlement.tycoonBulk then
        local allowed=stationValid and n>=1 and stationAccess and district and district.id=="logistics"
        local built=allowed and s.station and s.station.tycoon and s.station.tycoon.active
        local factory=branch("workshop","Производство")
        node(factory,{id="workshop:logistics",title="Грузовой причал",kind="site",state=available(allowed,false),
            requires={"settlement:level:1"},detail="Внешние Верфи • нужен собственный участок в районе «Грузовой причал»."})
        node(factory,{id="workshop:line",title="Цех I",kind="factory",state=available(built,allowed and p.credits>=25),
            requires={"workshop:logistics"},price=25,detail="Подойдите к станку на Грузовом причале. Первые 25 кр. оплачивают монтаж с выпуском партии. Склад на 2 партии.",
            reason=not allowed and "Требуется Грузовой причал, уровень 1" or not built and p.credits<25 and "Не хватает кредитов" or nil})
    end
    return tree
end
function Tree.build(A,Rules,snapshot)
    local ok,result=pcall(build,A,Rules,snapshot)
    if not ok then return invalid() end
    return result
end
return Tree
