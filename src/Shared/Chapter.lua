local A=require(script.Parent.Atlas)
local Chapter={}
Chapter.list={
    {id="C01",requires={"sail"},system="rune",site="port",title="Лишняя койка",objective="Сверить список Ковчега с записью наставницы после отчёта",reward=0,unique="Журнал палаты 7"},
    {id="C02",requires={"C01"},system="rune",site="echo",title="Два голоса",objective="Повторно прочесть Эхо и отделить голоса детей от хора маяков",reward=10,unique="Аудиозапись «Считалка»"},
    {id="C03",requires={"C01"},system="thalas",site="port",title="Невручённое",objective="Передайте копию списка диспетчеру Прилива. Это нужно для допуска к Внешним Верфям.",reward=10,unique="Штамп Прилива"},
    {id="C04",requires={"C03"},system="thalas",site="garden",title="Дышащий сад",objective="Подтвердить восстановление гражданской оранжереи по трём секциям в любом порядке",reward=15,unique="Зелёный узор каюты"},
    {id="C05",requires={"C03"},system="nacre",site="port",title="Цена нити",objective="Продать в Гавани суммарно 3 т шёлка из Таласа для палат",reward=10,unique="Знак ткача"},
    {id="C06",requires={"C04","C05"},system="nacre",site="lab",title="Поручители",objective="После восстановления Садов и продажи шёлка выберите в Линзе хранителя списка: Артель или Дозор.",reward=0,unique="Печать хранителя"},
    {id="C07",requires={"C02","C06"},system="thalas",site="jade",title="Не пассажиры",objective="Сопоставить считалку с памятью Нефрита и определить пропавший класс",reward=10,unique="Карта созвездий класса"},
    {id="C08",requires={"C07"},system="thalas",site="port",title="Свет в окнах",objective="Передать бесплатный пакет Линзы в гражданский приют и подтвердить восстановление двух палат",reward=20,unique="Рисунок спасённого класса"},
    {id="C09",requires={"C08"},system="rune",site="port",title="Ответная почта",objective="Доставить ответ приюта в Ковчег и прочесть письмо выбранного хранителя",reward=10,unique="Письмо хранителя"},
    {id="C10",requires={"C09"},system="nacre",site="port",title="Место у окна",objective="Передайте в Гавани подтверждение воссоединения семей. Откроется почта; это также условие входа в Пепельную окраину.",reward=15,unique="Титул «Хранитель имён»"},
}
Chapter.byId={}
for i,row in ipairs(Chapter.list) do
    row.index=i
    Chapter.byId[row.id]=row
end
function Chapter.active(p,row)
    if not p.sail or not row or p.chapter2.done[row.id] then return false end
    for _,id in ipairs(row.requires) do
        if id~="sail" and not p.chapter2.done[id] then return false end
    end
    return true
end
local function number(n,max)
    return type(n)=="number" and n==n and math.clamp(math.floor(n),0,max) or 0
end
function Chapter.restore(p,old)
    local c={done={},sections={C04={},C08={}},silkSold=0,rev=0}
    p.chapter2=c
    p.postal={step=0}
    if not p.sail or type(old)~="table" then return end
    c.rev=number(old.rev,1e9)
    for _,row in ipairs(Chapter.list) do
        local id=row.id
        if not Chapter.active(p,row) then continue end
        local done=type(old.done)=="table" and old.done[id]==true
        if id=="C06" then
            if done and (old.choice=="artel" or old.choice=="watch") then c.choice=old.choice else done=false end
        elseif id=="C05" then
            c.silkSold=done and 3 or number(old.silkSold,2)
        elseif c.sections[id] then
            local flags=type(old.sections)=="table" and old.sections[id]
            for i=1,(id=="C04" and 3 or 2) do
                local key=tostring(i)
                if done or (type(flags)=="table" and flags[key]==true) then c.sections[id][key]=true end
            end
        end
        if done then c.done[id]=true end
    end
    if Chapter.active(p,Chapter.byId[old.tracked]) then c.tracked=old.tracked end
end
-- Only restored C10 makes these deliveries available. Cargo is a reservation, never a market lot.
Chapter.post={
    {id="D1",system="nacre",site="lab",title="Одиннадцатый голос",reward=5,unique="Запись колокольчика"},
    {id="D2",system="nacre",site="port",title="Счёт без имени",reward=0,unique="Копия накладной"},
    {id="D3",system="thalas",site="port",title="Павильон открыт",reward=10,unique="Первая открытка"},
    {id="D4",system="thalas",site="jade",title="Почта облаков",reward=10,unique="Облачный штемпель"},
    {id="D5",system="rune",site="echo",title="Право на ответ",reward=0,unique="Печать договора"},
    {id="D6",system="rune",site="port",title="Письмо до востребования",reward=20,unique="Титул Почтмейстер"},
}
function Chapter.restorePost(p,old)
    if not p.chapter2.done.C10 or type(old)~="table" then return end
    local n=old.step
    if type(n)~="number" or n%1~=0 or n<1 or n>#Chapter.post then return end
    local q={step=n}
    if n>=2 then
        if old.mode~="own" and old.mode~="sealed" then return end
        q.mode=old.mode
    end
    if n>=5 then
        if old.branch~="relay" and old.branch~="mailbox" then return end
        q.branch=old.branch
    end
    p.postal=q
end
function Chapter.delivery(p)
    if p.chapter2.done.C10 then return Chapter.post[p.postal.step+1] end
end
function Chapter.invoice(p)
    local buy,_,sell=A.prices({system="nacre",rep=p.rep},"cells","thalas")
    return 2*buy,2*sell
end
function Chapter.letter(p)
    if p.postal.branch=="mailbox" then return "В ящике семь уже три рисунка" end
    return "Мама узнала мой почерк"
end
function Chapter.postStop(p)
    if p.postal.step==6 and p.chapter2.done.C10 then
        return Chapter.post[p.postal.branch=="mailbox" and 3 or 5]
    end
    return Chapter.delivery(p)
end
function Chapter.deliver(p,mode,pos,action)
    local row=Chapter.delivery(p)
    local q=p.postal
    if not row or math.floor(action/10)~=q.step+1 then return end
    if not Chapter.here(p,row,mode,pos) then return "Сначала доберитесь до места выдачи." end
    if row.site~="port" and not p.seen[row.site] then return "Сначала исследуйте объект клавишей F." end
    local option=action%10
    local delta=row.reward
    if row.id=="D1" then
        if option~=2 then return "Прислушайтесь к паузе после переклички." end
    elseif row.id=="D2" then
        if option==1 then
            local cost=Chapter.invoice(p)
            if p.credits<cost or A.stats(p).hold-A.cargo(p)<2 then return "Не хватает места или кредитов. Доступна доставка Артели." end
            delta=-cost
            q.mode="own"
        elseif option==2 then q.mode="sealed"
        else return end
    elseif row.id=="D3" then
        if option~=0 then return end
        if q.mode=="own" then
            local _,income=Chapter.invoice(p)
            delta+=income
        end
    elseif row.id=="D4" then
        if option~=1 then return "Проверьте номера фрагментов и попробуйте снова." end
    elseif row.id=="D5" then
        if option~=1 and option~=2 then return end
        q.branch=option==1 and "mailbox" or "relay"
    elseif option~=0 then return end
    q.step+=1
    p.credits+=delta
    if row.id=="D6" then return "Почтмейстер   •   +20 кр.   /   «"..Chapter.letter(p).."»" end
    return row.unique..(delta==0 and "" or string.format("   /   %+d кр.",delta))
end
function Chapter.here(p,row,mode,pos)
    if p.system~=row.system then return false end
    if row.site=="port" then return mode=="dock" end
    local site=A.systems[row.system].byId[row.site]
    return mode=="space" and pos and (pos-site.pos).Magnitude<=site.radius
end
function Chapter.nextSite(p,row)
    if p.system==row.system then return row.site end
    return (p.system=="thalas" and row.system=="rune") and "arch" or "gate"
end
function Chapter.progress(p,row)
    local c=p.chapter2
    if row.id=="C05" then return c.silkSold.."/3 т" end
    if c.sections[row.id] then
        local n=0
        for _ in pairs(c.sections[row.id]) do n+=1 end
        return n.."/"..(row.id=="C04" and 3 or 2)
    end
    return ""
end
local function finish(p,row)
    local c=p.chapter2
    c.done[row.id]=true
    if c.tracked==row.id then c.tracked=nil end
    p.credits+=row.reward
    if row.id=="C06" then p.rep["Дозор"]=math.min(100,p.rep["Дозор"]+1) end
    return row.unique..(row.reward>0 and ("   /   +"..row.reward.." кр.") or "")
end
-- Called only by the server, once for a successful sale, before the lots are cleared.
function Chapter.sold(p,lots,quantity)
    local row=Chapter.byId.C05
    if p.system~="nacre" or not Chapter.active(p,row) then return end
    local n=0
    for _,lot in ipairs(lots) do
        if lot.origin=="thalas" then n+=lot.count end
    end
    if n==0 then return end
    local c=p.chapter2
    c.rev+=1
    c.silkSold=math.min(3,c.silkSold+math.min(quantity,n))
    if c.silkSold==3 then return finish(p,row) end
    return Chapter.progress(p,row)
end
function Chapter.perform(p,mode,pos,action)
    local row=Chapter.list[math.floor(action/10)]
    local option=action%10
    if not row or not p.sail then return end
    local c,id=p.chapter2,row.id
    if c.done[id] then return row.unique.."   /   уже в архиве" end
    if not Chapter.active(p,row) or not Chapter.here(p,row,mode,pos) then return end
    if id=="C05" then return "Продайте шёлк из Таласа в Гавани" end
    if id=="C06" then
        if option~=1 and option~=2 then return end
        c.choice=option==1 and "artel" or "watch"
    elseif c.sections[id] then
        local flags=c.sections[id]
        local total=id=="C04" and 3 or 2
        if option<1 or option>total then return end
        if flags[tostring(option)] then return "Секция уже восстановлена" end
        flags[tostring(option)]=true
        for i=1,total do
            if not flags[tostring(i)] then
                c.rev+=1
                return "Восстановлено  /  "..Chapter.progress(p,row)
            end
        end
    elseif option~=0 then return end
    c.rev+=1
    return finish(p,row)
end
return Chapter
