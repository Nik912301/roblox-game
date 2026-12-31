-- Read-only activity projection from the latest authoritative snapshot.
-- No command, pin, saved progress, economy or fabricated quest state lives here.
local root=game.ReplicatedStorage.Perigee
local A=require(root.Atlas)
local Chapter=require(root.Chapter)
local Settlement=require(root.SettlementRules)
local Catalog={}
local function money(n) return n and n>0 and (tostring(n).." кр.") or "Без выплаты" end
local function place(region,id)
    local sys=A.systems[region]
    local site=sys and sys.byId[id]
    return sys and (sys.name.." / "..(site and site.name or "орбита")) or "Недоступная система"
end
local function objective(row,section,action)
    row.section=section
    row.action=action or "section"
    if row.state=="done" then row.action=nil end
    return row
end
local function add(out,row,includeDone)
    if includeDone or row.state~="done" then table.insert(out,row) end
end
local function blocked(s)
    return s.mode=="down" or s.danger or s.pvp or s.zone or s.stationPending==true
end
local function ordinary(s,row,i)
    local p=s.p
    local done=p.completed[row.id]==true
    local current=p.job==i and not done
    local n=current and math.min(p.progress or 0,row.goal) or done and row.goal or 0
    local state=done and "done" or current and (n>=row.goal and "ready" or "active") or p.job~=0 and "busy" or "available"
    local nextAction=done and "Запись сохранена" or state=="busy" and "Сначала завершите текущий контракт" or state=="available" and "Принять в порту" or "К цели"
    local action
    if current and row.id=="ore" then
        local sys=A.systems[p.system]
        if n>=row.goal then
            nextAction="Сдать в обычном порту"
            if s.mode=="dock" and not sys.marketClosed and not blocked(s) then nextAction="Сдать контракт";action="claim"
            elseif s.mode=="space" and not s.nav and not sys.marketClosed and not blocked(s) then nextAction="H • вернуться в порт";action="home" end
        elseif p.system~="nacre" then nextAction="Вернитесь в Нейру"
        elseif s.mode=="dock" and not blocked(s) then nextAction="Вылететь";action="launch"
        elseif s.mode=="space" and not blocked(s) then
            local belt=sys.byId.belt
            local near=s.pos and A.near(s.pos,sys)==belt
            if s.nav then nextAction=s.nav==belt.id and "Летим к Россыпи" or "Текущий курс • X отмена"
            elseif near and (s.speed or 0)>A.surveySpeed then nextAction="X • остановиться";action="stop"
            elseif near and (s.mine or 0)>0 then nextAction="Бур остывает • "..math.ceil(s.mine).." с"
            elseif near and A.cargo(p)>=A.stats(p).hold then nextAction="Трюм полон • H в порт";action="home"
            elseif near and s.safe and not s.rareStage and s.archiveProgress==nil and s.neutralProgress==nil and s.research==nil then nextAction="F • добыть кобальт";action="use"
            elseif not near then nextAction="G • курс к Россыпи";action="oreCourse"
            else nextAction="Остановитесь у Россыпи" end
        end
    elseif current and n>=row.goal then nextAction="Сдать в обычном порту" end
    return objective({id=row.id,title=row.name,category="contract",role=row.id=="ore" and "trade" or row.id=="hunt" and "combat" or "exploration",state=state,
        progress=n.."/"..row.goal,detail=row.desc,destination=place("nacre",row.site).." → обычный порт",
        risk=row.id=="hunt" and "P1 • бой" or "Защищённый маршрут",reward=money(row.reward),nextAction=nextAction},"contracts",action)
end
local function rowStory(out,s,includeDone)
    local p=s.p
    local done=p.sail==true
    local goal=not done and A.destination(p,s.mode)
    local dest=done and place("rune","port") or goal=="ascent" and "Взлёт на орбиту" or goal=="beacon" and "Руна / маяк "..math.min((p.beacons or 0)+1,#A.beacons) or place(p.system,goal)
    add(out,objective({id="expedition",title="Три огня",category="story",state=done and "done" or "active",progress=math.min(p.beacons or 0,#A.beacons).."/"..#A.beacons.." маяка",
        detail="Линза → Нефрит → Янтарь → Эхо → Ковчег",destination=dest,risk="Защищённые пути",reward=money(A.expeditionReward).." + Гелиопарус",nextAction=done and "Отчёт принят" or "J • маршрут экспедиции"},"guide"),includeDone)
    local returned=p.completed.return_log==true
    if p.sail or returned then
        add(out,objective({id="return_log",title="Возвращение записи",category="story",state=returned and "done" or "active",progress=returned and "1/1" or "0/1",detail="Выберите способ передачи записи",destination=place("nacre","port"),risk="Защищённые пути",reward=money(90),nextAction=returned and "Запись сохранена" or "J • вернуть запись"},"guide"),includeDone)
    end
    for _,row in ipairs(Chapter.list) do
        local finished=p.chapter2.done[row.id]==true
        local unlocked=Chapter.active(p,row)
        local state=finished and "done" or unlocked and "available" or "locked"
        local progress=finished and "1/1" or unlocked and Chapter.progress(p,row) or ""
        if progress=="" then progress="0/1" end
        local requires=table.concat(row.requires," + ")
        add(out,objective({id=row.id,title=row.title,category="story",state=state,progress=progress,detail=row.objective,destination=place(row.system,row.site),risk="Защищённые пути",reward=money(row.reward),nextAction=finished and "Архив Палаты 7" or unlocked and "K • Палата 7" or ("Сначала "..(requires=="sail" and "Три огня" or requires))},"ward"),includeDone)
    end
    for i,row in ipairs(Chapter.post) do
        local finished=p.chapter2.done.C10 and p.postal.step>=i
        local open=Chapter.delivery(p)==row
        add(out,objective({id=row.id,title=row.title,category="story",state=finished and "done" or open and "available" or "locked",progress=finished and "1/1" or "0/1",detail=row.unique,destination=place(row.system,row.site),risk="Защищённые пути",reward=row.id=="D2" and "Выбор способа доставки" or row.id=="D3" and "10 кр. + расчёт своей партии" or money(row.reward),nextAction=finished and "Архив почты" or open and "K • Почта облаков" or ("Сначала "..(i==1 and "C10" or "D"..(i-1)))},"postal"),includeDone)
    end
    local stage=A.chronicleStage(p)
    local c=A.chronicle
    local step=c.steps[stage]
    add(out,objective({id="chronicle",title=c.title,category="story",state=stage==0 and "locked" or stage==1 and "available" or stage==4 and "done" or "active",progress=math.max(0,stage-1).."/3",detail="Сверка записей и выбор итогового решения",destination=step and place(step.system,step.site) or place("rune","port"),risk="Защищённые пути",reward="Без выплаты",nextAction=stage==0 and "Сначала C10" or stage==4 and "Прочесть итог" or "K • Право на проход"},"ward"),includeDone)
end
local function optional(out,s,includeDone)
    local p=s.p
    for _,row in ipairs(A.factionContracts) do
        local kind=row.kind
        local status=A.factionState(p,row)
        local n=A.factionProgress(p,row)
        local state=status=="done" and "done" or (status=="prereq" or status=="rep") and "locked" or (status=="ready" or status=="port") and "ready" or kind=="route" and p.completed[A.fieldStart] and "active" or "available"
        local nextAction=status=="done" and "Архив" or status=="prereq" and row.hint or status=="rep" and (row.faction.." ≥ "..row.rep.." • "..row.hint) or status=="start" and "Начать в порту" or status=="ready" and "Сдать в нужном порту" or status=="port" and "Лететь к месту сдачи" or kind=="route" and A.fieldHint(p) or row.hint
        add(out,objective({id=A.factionKey(row),title=row.title,category=kind=="cargo" and "trade" or kind=="boss" and "combat" or "exploration",state=state,
            progress=n.."/"..row.goal,detail=row.objective,destination=kind=="route" and state=="active" and A.fieldHint(p) or place(row.port,"port"),risk=kind=="boss" and "P4 • элита" or kind=="record" and (row.receipt=="rareRescue" and "P2 • SOS" or "P2 • курьер") or "Защищённые пути",reward=row.trophy or money(row.reward),nextAction=nextAction},"jobs"),includeDone)
    end
    local nextArchive=A.archiveNext(p)
    for i,row in ipairs(A.archiveTrail) do
        local id=A.archiveKey(row)
        local finished=p.completed[id]==true
        local open=nextArchive==row
        local scanning=open and s.archiveProgress~=nil and p.system==row.system
        add(out,objective({id=id,title=row.name,category="exploration",state=finished and "done" or scanning and "active" or open and "available" or "locked",progress=finished and "1/1" or scanning and math.floor(s.archiveProgress*100).."%" or "0/1",detail=finished and row.lore or open and row.clue or "Сначала предыдущая запись",destination=place(row.system,row.id),risk="Защищённое наблюдение",reward=money(row.reward),nextAction=finished and "Прочесть запись" or open and "L • Архив маршрутов" or "Закончить предыдущую запись"},"archive"),includeDone)
    end
    local nextNeutral=A.neutralNext(p)
    for _,row in ipairs(A.neutralNotes) do
        local finished=p.completed[row.receipt]==true
        local scanning=nextNeutral==row and s.neutralProgress~=nil and p.system==row.system
        add(out,objective({id=row.receipt,title=row.name,category="exploration",state=finished and "done" or scanning and "active" or nextNeutral==row and "available" or "locked",progress=finished and "1/1" or scanning and math.floor(s.neutralProgress*100).."%" or "0/1",detail=finished and row.lore or nextNeutral==row and row.clue or "Сначала первый образец",destination=A.systems[row.system].name.." / "..row.name,risk="Защищённое наблюдение",reward="Без выплаты",nextAction="L • Пыль и следы"},"archive"),includeDone)
    end
    for _,row in ipairs(A.rareEvents) do
        local id="rare:"..row.id
        local finished=p.completed[id]==true
        local same=s.rareEvent==row.index and p.system==row.system
        local active=same and (s.rareStage=="scan" or s.rareStage=="return")
        local available=same and (s.rareSeconds or 0)>0
        local state=finished and "done" or active and "active" or available and "available" or "locked"
        local zone=A.patrols[row.zone]
        add(out,objective({id=id,title=row.name,category="exploration",state=state,progress=finished and "1/1" or active and (s.rareStage=="return" and "К сдаче" or math.floor((s.rareProgress or 0)*100).."%") or "0/1",detail=finished and row.delivered or row.action,destination=active and s.rareStage=="return" and place(row.system,row.retreat) or place(row.system,row.id),risk="P"..zone.risk.." • добровольно",reward=money(row.reward),nextAction=finished and "Запись сохранена" or active and s.rareStage=="return" and "Передать сигнал" or active and "Завершить связь" or available and "M • радиосигнал" or p.system~=row.system and "Перейти в указанную систему" or "Окно сигнала закрыто"},"map"),includeDone)
    end
    local relay=A.speedRelay
    local finished=p.completed[relay.receipt]==true
    local active=s.speedRelayLeft~=nil
    add(out,objective({id=relay.receipt,title=relay.title,category="exploration",state=finished and "done" or active and "active" or A.speedRelayReady(p) and "available" or "locked",progress=finished and "1/1" or active and (string.format("%.1f с",s.speedRelayLeft)) or "0/1",detail="Добровольный скоростной рейс",destination=place(relay.system,relay.site),risk="Защищённый путь",reward="Титул • без выплаты",nextAction=finished and "Титул получен" or active and "X • отмена" or "J • Прилив, после Нефрита"},"guide"),includeDone)
end
local function station(out,s,includeDone)
    local p=s.p
    if not A.settlement.enabled then return end
    local q=s.station
    local allowed=s.stationAvailable==true
    local pending=s.stationPending==true
    for _,row in ipairs(Settlement.levels) do
        local finished=q and q.valid and q.level>=row.level and p.completed[row.receipt]==true
        local nextTier=q and q.nextLevel==row.level and q.valid
        local ready=nextTier and allowed and q.canPurchase==true and not pending
        local state=finished and "done" or ready and "available" or "locked"
        local reason=finished and "Улучшение выдано" or pending and "Подтверждение сохранения" or not allowed and "Допуск: Три огня и C03" or not nextTier and "Сначала предыдущий этап" or ready and "В порту • открыть станцию" or q.purchaseReason=="insufficient_credits" and "Недостаточно кредитов" or row.requiresProject and "Сначала проект предыдущего уровня" or "Уточните допуск в разделе станции"
        add(out,objective({id=row.receipt,title=row.title,category="station",state=state,progress=finished and "1/1" or "0/1",detail=row.benefit,destination=place(A.settlement.system,"port"),risk="Защищённый порт",reward="Стоимость "..row.price.." кр.",nextAction=reason},"station"),includeDone)
    end
    if not q or not allowed or q.valid~=true then return end
    for _,row in ipairs(Settlement.projects) do
        local finished=p.completed[row.receipt]==true
        local current=q.projectId==row.id
        local scanning=current and s.stationProject==row.id and s.stationProgress~=nil
        add(out,objective({id=row.receipt,title=row.title,category="station",state=finished and "done" or pending and "locked" or scanning and "active" or current and q.canProject and "available" or "locked",progress=finished and "1/1" or scanning and math.floor(s.stationProgress*100).."%" or "0/1",detail=row.objective,destination=A.systems[A.settlement.system].name.." / "..(q.district and A.settlement.districtById[q.district] and A.settlement.districtById[q.district].name or "район"),risk="Защищённый район",reward="Без выплаты",nextAction=finished and "Проект подтверждён" or pending and "Подтверждение сохранения" or current and q.canProject and "L • Проект" or "Сначала уровень станции"},"station"),includeDone)
    end
    local prod=q.production
    if prod then
        local step=prod.nextStep
        local finished=prod.installed==true
        local task=prod.activeTask
        add(out,objective({id="station:commission",title="Ввод модуля",category="station",state=finished and "done" or (pending or prod.pending) and "locked" or prod.revision>0 and "active" or "available",progress=prod.revision.."/3",detail=finished and "Модуль установлен" or task and task.title or "Подтвердите этап",destination=step and place(A.settlement.system,step.site) or place(A.settlement.system,"port"),risk="Защищённый район",reward="Без выплаты",nextAction=finished and "Ввод подтверждён" or (pending or prod.pending) and "Подтверждение сохранения" or "Откройте проект станции"},"station"),includeDone)
    end
    local t,w=q.tycoon,q.walk
    local paid=w and w.entitlements
    local prices=w and w.prices or {}
    if paid then
        local owned=paid.crew1==true and type(w.crew)=="table"
        local price=prices.crew1
        local wait=pending or t and t.pending==true
        local dwell=w.pad=="crew1" and type(w.padRemaining)=="number"
        local state=owned and "done" or wait and "locked" or dwell and "active" or type(price)=="number" and p.credits>=price and "available" or "locked"
        local hint=owned and "Пилот нанят • корабль не назначен" or wait and "Подтверждение сохранения" or dwell and ("Оставайтесь на плите • %.1f с"):format(w.padRemaining)
            or type(price)=="number" and (p.credits<price and ("Не хватает %d кр."):format(price-p.credits) or ("Плита у каюты • %d кр."):format(price)) or "Найм недоступен"
        add(out,objective({id="station:crew1",title=owned and (w.crew.name or "Пилот 01") or "Нанять пилота 01",category="station",state=state,
            progress=owned and "1/1" or "0/1",detail=owned and "Каюта открыта. Пилот не назначен на корабль." or "Найм на физической плите у каюты, без автоматического полёта.",
            destination=place(A.settlement.system,"port").." / жилой сектор",risk="Защищённый порт",reward=owned and "Каюта открыта" or price and ("Стоимость %d кр."):format(price) or "Цена недоступна",nextAction=hint},"station"),includeDone)
    end
    if not t or not A.settlement.tycoon or not A.settlement.walk then return end
    local waiting=pending or t.pending==true
    local phase=t.manualPhase
    local inWalk=s.mode=="walk" and w and w.active and w.phase=="active"
    local logistics=p.settlementDistrict=="logistics"
    local clear=inWalk and logistics and not w.review and not w.remaining and not waiting
    local nextAction,action="Откройте фабрику на базе",nil
    if waiting then nextAction="Подтверждение сохранения"
    elseif inWalk then
        if w.review then nextAction="Tab • выйти из управления"
        elseif w.remaining then nextAction=("Сборка • %.1f с"):format(w.remaining)
        elseif not logistics then
            nextAction="Производство только в логистическом районе"
            if w.canExit then nextAction="F • на корабль";action="stationExit" end
        elseif phase~="empty" then
            nextAction="Синяя линия • к кораблю"
            if clear and w.canExit then nextAction="F • на корабль";action="stationExit" end
        elseif paid and not paid.factory then
            local price=prices.factory
            nextAction=type(price)~="number" and "Открытие цеха недоступно" or p.credits<price and ("Не хватает %d кр."):format(price-p.credits)
                or w.pad=="factory" and type(w.padRemaining)=="number" and ("Оставайтесь на плите • %.1f с"):format(w.padRemaining)
                or w.pad=="factory" and "Сойдите с плиты и встаньте снова" or ("Янтарная плита • открыть цех за %d кр."):format(price)
        elseif clear and w.nearFactory and t.stock<t.capacity and p.credits>=t.fabricationCost then
            nextAction="F • заказать партию";action="stationOrder"
        elseif (t.stock or 0)>0 then
            nextAction=(w.free or 0)<4 and "Освободите 4 т трюма" or "Бирюзовая линия • погрузка"
            if clear and w.nearConsole and (w.amount or 0)>0 then nextAction="F • загрузить "..(w.amount*4).." т";action="stationLoad" end
        else
            nextAction="Янтарная линия • к станку"
            if p.credits<t.fabricationCost then nextAction="Не хватает "..(t.fabricationCost-p.credits).." кр."
            elseif clear and w.nearFactory and t.stock<t.capacity then nextAction="F • заказать партию";action="stationOrder" end
        end
    elseif w and w.phase=="loading" then nextAction="Загрузка интерьера"
    elseif phase=="arrived" then nextAction=t.canSell and "Продать груз в Гавани" or "Стыковка в Гавани"
    elseif t.redoRoute then nextAction="Повторить вылет из порта станции"
    elseif phase~="empty" then nextAction=phase=="reserved" and "Вылет → шлюз → Гавань" or "Шлюз → Гавань → стыковка"
    elseif w and w.canEnter==true and (s.mode=="space" or (s.mode=="dock" and p.system==A.settlement.system)) then nextAction="F • войти на базу";action="stationEnter"
    elseif p.system~=A.settlement.system then nextAction="Вернитесь в Сборочный узел" end
    add(out,objective({id="station:manual",title="Фабрика и доставка",category="station",state=waiting and "locked" or t.canSell and phase=="arrived" and "ready" or (phase~="empty" or inWalk and (w.remaining~=nil or (w.pad=="factory" and w.padRemaining~=nil) or (t.stock or 0)>0)) and "active" or not logistics and "locked" or "available",progress=(t.stock or 0).."/"..t.capacity.." партий",detail="Ручная доставка • деньги после продажи",destination=(phase=="arrived" or phase=="outbound") and place("nacre","port") or place(A.settlement.system,"port"),risk="Защищённые пути",reward="Продажа "..t.salePrice.." кр./партия • затраты "..t.fabricationCost, nextAction=nextAction},"station",action),includeDone)
end
function Catalog.rows(s,includeDone)
    local out={}
    if type(s)~="table" or type(s.p)~="table" or not A.systems[s.p.system] or type(s.p.completed)~="table" or not s.p.chapter2 or not s.p.postal then return out end
    for i,row in ipairs(A.jobs) do add(out,ordinary(s,row,i),includeDone) end
    rowStory(out,s,includeDone)
    optional(out,s,includeDone)
    station(out,s,includeDone)
    return out
end
function Catalog.next(s,id)
    if type(id)=="table" then id=id.id end
    for _,row in ipairs(Catalog.rows(s,true)) do if row.id==id then return row end end
end
return table.freeze(Catalog)
