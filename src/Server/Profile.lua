local A = require(game.ReplicatedStorage.Perigee.Atlas)
local Chapter=require(game.ReplicatedStorage.Perigee.Chapter)
local Profile = {}
local function stationRules() return require(game.ReplicatedStorage.Perigee.SettlementRules) end
function Profile.settlementAccess(p)
    return A.settlement and A.settlement.enabled and p.system==A.settlement.system and A.settlementAccess(p) and stationRules().eligible(p)
end
-- Local Studio cabin record; not V8 fleet migration or a carrier/assignment.
Profile.cabinPrice=600 -- same permanent pilot price as TycoonManual's slot policy
Profile.cabinReceipt="crew:pilot:1"
local function validCabin(p,record)
    if type(record)~="table" or record.schema~=1 or record.id~="pilot1" or record.name~="Пилот 01"
        or record.cabin~="crew1" or record.receipt~=Profile.cabinReceipt or type(record.owner)~="string"
        or #record.owner>24 or not record.owner:match("^%-?%d+$") or tonumber(record.owner)==0 then return false end
    for k in pairs(record) do
        if k~="schema" and k~="id" and k~="name" and k~="cabin" and k~="receipt" and k~="owner" then return false end
    end
    return p.completed[Profile.cabinReceipt]==true and (stationRules().level(p) or 0)>=1
        and stationRules().eligible(p)==true and Profile.settlementDistrict(p.settlementDistrict)~=nil
end
function Profile.cabin(p,id)
    local record=p.stationCrew
    if validCabin(p,record) and record.owner==tostring(id) then return record end
end
function Profile.hireCabin(p,id)
    if p.stationCrew~=nil or p.completed[Profile.cabinReceipt]~=nil or (stationRules().level(p) or 0)<1
        or stationRules().eligible(p)~=true or not Profile.settlementDistrict(p.settlementDistrict)
        or type(id)~="number" or id%1~=0 or id==0 or math.abs(id)>9007199254740991 or p.credits<Profile.cabinPrice then return false end
    p.stationCrew={schema=1,owner=tostring(id),id="pilot1",name="Пилот 01",cabin="crew1",receipt=Profile.cabinReceipt}
    p.completed[Profile.cabinReceipt]=true
    p.credits-=Profile.cabinPrice
    return true
end
function Profile.settlementDistrict(id)
    return A.settlement and type(id)=="string" and A.settlement.districtById[id] or nil
end
-- Dynamic event receipts are bounded and strictly shaped; credits remain in the single pilot record.
function Profile.raidReceipt(key)
    if type(key)~="string" then return false end
    local id,ordinal=string.match(key,"^raid:([A-Za-z0-9_%-]+):([1-4])$")
    return id~=nil and #id<=64 and ordinal~=nil
end
function Profile.raidCount(p)
    local count=0
    for id,value in pairs(p.completed or {}) do if value==true and Profile.raidReceipt(id) then count+=1 end end
    return count
end
function Profile.raidAccess(p)
    return A.raid and A.raid.enabled and p.system==A.raid.system and A.raidAccess(p)
end
function Profile.raidCanCredit(p,receipt)
    if p.raidLedger~=nil or not Profile.raidAccess(p) or not Profile.raidReceipt(receipt) or p.completed[receipt] then return false end
    local Rules=require(game.ReplicatedStorage.Perigee.PilotRaidRules)
    return Profile.raidCount(p)<Rules.containerCount and type(p.credits)=="number" and p.credits>=0 and p.credits%1==0 and p.credits<=1e9-Rules.containerPrice
end
function Profile.raidCredit(p,receipt)
    if not Profile.raidCanCredit(p,receipt) then return false end
    local Rules=require(game.ReplicatedStorage.Perigee.PilotRaidRules)
    p.credits+=Rules.containerPrice; p.completed[receipt]=true
    return true
end
local function repeatRules() return require(game.ReplicatedStorage.Perigee.RaidRepeatPolicy) end
function Profile.raidRepeatSnapshot(p,now)
    local R=repeatRules()
    if p.raidLedger then return R.snapshot(R.prune(p.raidLedger,now) or p.raidLedger,now) end
    local ledger=R.migrate(p.completed,now)
    return ledger and R.snapshot(ledger,now)
end
function Profile.raidRepeatStatus(p,receipt)
    return p.raidLedger and repeatRules().status(p.raidLedger,receipt) or nil
end
-- Invoked only inside a newly acquired profile lease; old writer is fenced.
function Profile.raidAcquireLease(p,now)
    if not (A.raid and A.raid.repeatable) then return end
    local R=repeatRules()
    if p.raidLedger then
        local next=R.orphans(p.raidLedger,now)
        if next then p.raidLedger=next end
    elseif Profile.raidCount(p)>0 then
        local ledger=assert(R.migrate(p.completed,now))
        p.raidLedger=ledger;p.version=math.max(p.version,3)
    end
end
function Profile.raidRepeatTransition(p,op,receipt,now)
    if not (A.raid and A.raid.repeatable) or (op~="release" and not Profile.raidAccess(p)) then return nil,"unavailable" end
    local R=repeatRules()
    local ledger=p.raidLedger or R.migrate(p.completed,now)
    if not ledger then return nil,"invalid_ledger" end
    local status=R.status(ledger,receipt)
    if op=="reserve" and status=="reserved" or op=="sell" and status=="paid" or op=="release" and status=="released" then return true,"already" end
    local next,reason,amount
    if op=="reserve" then next,reason=R.reserve(ledger,receipt,now)
    elseif op=="sell" then next,reason,amount=R.sell(ledger,receipt,now)
    elseif op=="release" then next,reason=R.release(ledger,receipt,now)
    else return nil,"invalid_operation" end
    if not next then return nil,reason end
    if amount and (type(p.credits)~="number" or p.credits<0 or p.credits%1~=0 or p.credits>1e9-amount) then return nil,"credit_limit" end
    p.raidLedger=next;p.version=math.max(p.version,3);p.credits+=amount or 0
    return true,reason
end
local stationMarket={buy=true,fill=true,sellGoods=true,sell=true,mail=true,job=true,cancel=true,faction=true,record=true,report=true,ship=true,upgrade=true,special=true,specialRare=true}


function Profile.new()
    local p={version=2,rev=0,jobId="ore",distinct={},lots={cells={},silk={}},crossed=false,mail=false,mailAt=0,collectAt=0,
        ship=1,owned={["1"]=true},credits=100,ore=0,cells=0,silk=0,system=A.active,beacons=0,sail=false,level={gun=0,shield=0,speed=0,hp=0,hold=0},
        rep={["Дозор"]=0,["Спектр"]=0,["Артель"]=0,["Пепел"]=0},seen={},completed={},kills=0,relic=false,job=A.jobIndex.ore,progress=0}
    p.visits={}
    p.wear={}
    p.bounties={}
    p.special={}
    p.survey={window=0,paid=0,found={},samples=0,pass=0}
    Chapter.restore(p)
    return p
end

local function uint(v,cap)
    return type(v)=="number" and v==v and math.clamp(math.floor(v),0,cap) or 0
end

function Profile.read(data)
    local p=Profile.new()
    if data==nil then return p end
    assert(type(data)=="table" and (data.version==1 or data.version==2 or data.version==3 or data.version==4 or data.version==6 or data.version==7),"Unknown profile")
    p.rev=uint(data.rev,1e12)
    for id,spec in pairs(A.special) do
        local k=tostring(id)
        local value=type(data.special)=="table" and data.special[k]
        if type(data.owned)=="table" and data.owned[k]==true and (value==true or value==2) then
            -- Preserve paid ordinary modules in pre-tier saves. A rare tier
            -- must have its persistent faction receipt; reputation may fall
            -- after purchase without cancelling the earned specialization.
            local earned=value==2 and type(data.completed)=="table" and data.completed[spec.rare.unlock]==true
            p.special[k]=earned and 2 or true
        end
    end
    local q=data.survey
    if type(q)=="table" then
        local r=p.survey
        r.window=uint(q.window,A.window(os.time()))
        r.paid=uint(q.paid,60)
        r.samples=uint(q.samples,2)
        r.pass=uint(q.pass,os.time()+300)
        r.coupon=q.coupon==true
        for _,row in ipairs(A.signals) do
            if type(q.found)=="table" and q.found[row.id]==true then r.found[row.id]=true end
        end
    end
    p.mail,p.crossed=data.mail==true,data.crossed==true
    p.mailAt,p.collectAt=uint(data.mailAt,1e11),uint(data.collectAt,1e11)
    p.credits=uint(data.credits,1e9)
    p.kills=uint(data.kills,1e9)
    for i=1,#A.enemies do
        local k=tostring(i)
        if type(data.bounties)=="table" then
            p.bounties[k]=math.min(os.time()+(A.enemies[i].cooldown or A.payCooldown),uint(data.bounties[k],1e11))
        end
    end
    for i in ipairs(A.ships) do
        if data.owned[tostring(i)]==true then p.owned[tostring(i)]=true end
    end
    if p.owned[tostring(data.ship)] then p.ship=tonumber(data.ship) end
    -- Optional in old profiles. Store missing HP separately for each owned ship.
    if type(data.wear)=="table" then
        for key in pairs(p.owned) do
            local row=data.wear[key]
            if type(row)=="table" then
                local function deficit(v)
                    return type(v)=="number" and v==v and math.clamp(v,0,10000) or 0
                end
                p.wear[key]={hp=deficit(row.hp),armor=deficit(row.armor)}
            end
        end
    end
    for k in pairs(p.level) do p.level[k]=uint(data.level[k],4) end
    for k in pairs(p.rep) do p.rep[k]=math.clamp(tonumber(data.rep[k]) or 0,-100,100) end
    for _,system in pairs(A.systems) do
        for k in pairs(system.byId) do p.seen[k]=data.seen[k]==true end
        if type(data.visits)=="table" then
            for _,place in ipairs(A.guides[system.id].places) do
                if data.visits[place.id]==true then p.visits[place.id]=true end
            end
        end
    end
    local stationSystem=A.settlement and A.settlement.system
    local raidSystem=A.raid and A.raid.system
    if data.system~=stationSystem and data.system~=raidSystem and p.seen.lab and A.systems[data.system] and (data.system~="rune" or p.seen.jade) then p.system=data.system end
    p.beacons=uint(data.beacons,#A.beacons)
    p.seen.echo=p.seen.echo and p.beacons==#A.beacons
    p.sail=data.sail==true
    if p.sail then
        p.seen.lab,p.seen.jade,p.seen.echo,p.beacons=true,true,true,#A.beacons
        if data.system~=stationSystem and data.system~=raidSystem and A.systems[data.system] then p.system=data.system end
    end
    if data.version==3 or (data.version==4 or data.version==6 or data.version==7) and data.raidLedger~=nil then
        assert(repeatRules().valid(data.raidLedger),"Invalid repeat raid ledger")
        local first=data.raidLedger.firstReceipt
        assert(not Profile.raidReceipt(first) or type(data.completed)=="table" and data.completed[first]==true,"Missing legacy paid receipt")
        p.version=data.version;p.raidLedger=data.raidLedger
    else assert(data.raidLedger==nil,"Unmigrated repeat raid ledger") end
    Chapter.restore(p,data.chapter2)
    Chapter.restorePost(p,data.postal)
    if stationSystem and data.system==stationSystem and A.systems[stationSystem] and A.settlementAccess(p) and stationRules().eligible(p) then p.system=stationSystem end
    if raidSystem and data.system==raidSystem and A.systems[raidSystem] and A.raidAccess(p) then p.system=raidSystem end
    p.relic=data.relic==true
    local oldHold=({12,8,22,50,18})[p.ship]+p.level.hold*6
    -- V2 saves may predate smaller per-hull caps. Grandfather only
    -- cargo actually on board, never grant new space for purchases.
    local previous=({12,8,18,32,18})[p.ship]+math.min(4,p.level.hold)*2
    local base=A.stats(p).hold
    local cap=math.max(base,data.version==1 and oldHold or math.max(previous,uint(data.legacyHold,74)))
    cap-=A.reserved(p)
    for _,good in ipairs(A.goods) do
        p[good.key]=uint(data[good.key],cap)
        cap-=p[good.key]
    end
    if A.ordinaryCargo(p)>base then p.legacyHold=A.ordinaryCargo(p) end
    for k,lots in pairs(p.lots) do
        local remaining=p[k]
        for _,lot in ipairs(type(data.lots)=="table" and type(data.lots[k])=="table" and data.lots[k] or {}) do
            if type(lot)=="table" and A.systems[lot.origin] and type(lot.cost)=="number" then
                local n=uint(lot.count,remaining)
                if n>0 then table.insert(lots,{origin=lot.origin,cost=uint(lot.cost,1e6),count=n}) end
                remaining-=n
            end
        end
    end
    p.job=data.version>=2 and (A.jobIndex[data.jobId] or 0) or uint(data.job,#A.jobs)
    if type(data.completed)=="table" then
        local raidCount=0
        for key,value in pairs(data.completed) do
            if type(key)=="string" and string.sub(key,1,5)=="raid:" then
                assert(Profile.raidReceipt(key) and value==true,"Invalid raid receipt")
                raidCount+=1; assert(raidCount<=4,"First raid receipt limit exceeded")
                p.completed[key]=true
            end
        end
        -- Whitelist only bounded, permanent settlement receipts, even with the feature disabled.
        -- Preserve an invalid order for fail-closed Rules.level; never silently grant or re-buy a tier.
        for _,id in ipairs({"settlement:level:1","settlement:level:2","settlement:level:3","settlement:project:survey","settlement:project:terminal"}) do
            local value=data.completed[id]
            assert(value==nil or type(value)=="boolean","Invalid settlement receipt")
            if value==true then p.completed[id]=true end
        end
        if p.completed["settlement:level:1"] and Profile.settlementDistrict(data.settlementDistrict) then p.settlementDistrict=data.settlementDistrict end
        local c=A.chronicle
        if p.chapter2.done.C10 and data.completed[c.accepted]==true then
            p.completed[c.accepted]=true
            if data.completed[c.verified]==true then
                p.completed[c.verified]=true
                local amend,record=data.completed[c.amend]==true,data.completed[c.record]==true
                if amend~=record then p.completed[amend and c.amend or c.record]=true end
            end
        end
        if data.completed[A.civilRelay.receipt]==true then p.completed[A.civilRelay.receipt]=true end
        if data.completed[A.speedRelay.receipt]==true then p.completed[A.speedRelay.receipt]=true end
        for _,row in ipairs(A.rareEvents) do
            local key="rare:"..row.id
            if data.completed[key]==true then p.completed[key]=true end
        end
        -- Boss victories originate in the authoritative encounter server.
        -- Keep the receipt on reload even before its dock trophy is claimed.
        for _,row in ipairs(A.factionContracts) do
            if row.kind=="boss" and data.completed[row.receipt]==true then p.completed[row.receipt]=true end
            local key=A.factionKey(row)
            if data.completed[key]==true then p.completed[key]=true end
        end
        -- Only a contiguous trail is valid. An old save has none and may begin.
        for _,row in ipairs(A.archiveTrail) do
            local key=A.archiveKey(row)
            if data.completed[key]~=true then break end
            p.completed[key]=true
        end
        -- Observation logs are contiguous: a second record alone is invalid.
        for _,row in ipairs(A.neutralNotes) do
            if data.completed[row.receipt]~=true then break end
            p.completed[row.receipt]=true
        end
        if p.completed["archive:archiveEcho"] and data.completed[A.fieldStart]==true then
            p.completed[A.fieldStart]=true
            for _,row in ipairs(A.fieldRoute) do
                local key=A.fieldKey(row)
                if data.completed[key]~=true then break end
                p.completed[key]=true
            end
        end
        for i,job in ipairs(A.jobs) do
            if data.completed[job.id]==true then
                p.completed[job.id]=true
                if p.job==i then p.job=0 end
            end
        end
    end
    local cabinReceipt
    if type(data.completed)=="table" then cabinReceipt=data.completed[Profile.cabinReceipt] end
    if data.stationCrew~=nil or cabinReceipt~=nil then
        assert(cabinReceipt==true and type(data.stationCrew)=="table","Invalid paid crew record "..tostring(cabinReceipt).." / "..type(data.stationCrew))
        p.completed[Profile.cabinReceipt]=true
        p.stationCrew=table.clone(data.stationCrew)
        assert(validCabin(p,p.stationCrew),"Invalid paid crew provenance")
    end
    p.jobId=A.jobs[p.job] and A.jobs[p.job].id or ""
    p.progress=uint(data.progress,(A.jobs[p.job] or {}).goal or 0)
    if p.jobId=="hunt" and type(data.distinct)=="table" then
        for _,key in ipairs({"1","2"}) do if data.distinct[key] then p.distinct[key]=true end end
    end
    if p.sail and (data.ending=="public" or data.ending=="private") then
        p.ending=data.ending
        p.completed.return_log=true
    end
    if data.version==4 or (data.version==6 or data.version==7) and data.stationPilot~=nil then
        assert(type(data.stationPilot)=="table" and type(data.stationPilot.owner)=="string","Invalid commissioning record")
        p.stationPilot=data.stationPilot
        local Pilot=require(game.ReplicatedStorage.Perigee.StationPilotRules)
        assert(Pilot.snapshot(p,p.stationPilot.owner),"Invalid commissioning prefix")
        p.version=data.version
    else assert(data.stationPilot==nil,"Unmigrated commissioning record") end
    if data.version==6 or data.version==7 then
        assert(type(data.tycoon)=="table" and type(data.tycoon.owner)=="string","Invalid tycoon state")
        p.version=data.version;p.tycoon=data.tycoon;p.tycoonFactoryEnabled=data.tycoonFactoryEnabled;p.tycoonManualHull=data.tycoonManualHull
        local Manual=require(script.Parent.TycoonManual)
        assert(Manual.profileValid(p,tonumber(data.tycoon.owner)),"Invalid bound tycoon state")
    else assert(data.tycoon==nil and data.tycoonFactoryEnabled==nil and data.tycoonManualHull==nil,"Unmigrated tycoon state") end
    return p
end

-- World calls this only after a stationary scan and a server-tracked return.
-- Storage serializes the final receipt; a reconnect cannot pay it twice.
function Profile.encounter(p,index,mode,pos)
    local row=A.rareEvents[index]
    if not A.rareDelivery(row,p,mode,pos) then return end
    local key="rare:"..row.id
    if p.completed[key] then return "Сигнал уже закрыт" end
    p.completed[key]=true
    p.credits+=row.reward
    return row.delivered.."  /  +"..row.reward.." кр."
end

-- The World scan timer (never a client field) authorizes this receipt.
function Profile.archiveClaim(p,index,mode,pos)
    local row=A.archiveTrail[index]
    if not row or A.archiveAt(p,mode,pos)~=row then return end
    local key=A.archiveKey(row)
    if p.completed[key] then return "Запись уже сохранена" end
    p.completed[key]=true
    p.credits+=row.reward
    return row.name.."  /  запись сохранена  +"..row.reward.." кр.  •  L архив"
end

function Profile.rep(p,f,delta)
    p.rep[f]=math.clamp(p.rep[f]+delta,-100,100)
end

function Profile.progress(p,id,count,event)
    local job=A.jobs[p.job]
    if not job or job.id~=id or p.completed[id] then return end
    if id=="hunt" then
        -- Only a unique server-confirmed encounter counts toward this contract.
        if (event~=1 and event~=2) or p.distinct[tostring(event)] then return end
        p.distinct[tostring(event)]=true
    end
    p.progress=math.min(job.goal,p.progress+count)
end

function Profile.loadCargo(p,k,n,cost)
    p[k]+=n
    if p.lots[k] then
        table.insert(p.lots[k],{origin=p.system,cost=cost,count=n})
    end
end

function Profile.remember(s)
    if not s.hull or not s.stats then return end
    s.p.wear=s.p.wear or {}
    s.p.wear[tostring(s.hull)]={hp=math.max(0,s.stats.hp-s.hp),
        armor=math.max(0,s.stats.armor-s.armor)}
end

function Profile.repair(s,quoted)
    if s.mode~="dock" then return end
    local q=A.repairQuote(s.stats,s.hp,s.armor,s.p.credits)
    if q.total==0 then return "Корабль уже исправен" end
    if q.paid==0 then return "Не хватает кредитов на ремонт" end
    -- Reject stale or fabricated quotes. A second click cannot repeat a charge.
    if quoted~=q.paid then return "Цена ремонта изменилась. Проверьте стоимость." end
    s.p.credits-=q.paid
    s.hp=math.min(s.stats.hp,s.hp+q.restoreHull)
    s.armor=math.min(s.stats.armor,s.armor+q.restoreArmor)
    Profile.remember(s)
    return (q.paid<q.total and "Частичный ремонт" or "Ремонт завершён").."  −"..q.paid.." кр."
end

-- The scan timer lives on the server pilot. Only a completed scan can
-- reach this transaction. Save the window and its rewards together.
function Profile.find(p,index,mode,pos,now)
    local row=A.signals[index]
    if not row or mode~="space" or p.system~="nacre" or A.surveyAt(A.system,pos)~=row or not A.available(row,now) then return end
    local q=p.survey
    local window=A.window(now)
    if q.window>window then return end
    if q.window~=window then q.window,q.paid,q.found=window,0,{} end
    if q.found[row.id] then return "Уже изучено" end
    local paid=math.min(row.credits,60-q.paid)
    p.credits+=paid
    q.paid+=paid
    q.found[row.id]=true
    p.seen[row.id]=true
    if index==1 then q.pass=now+300 end
    if index==3 then p.relic=true end
    if index>=3 and not q.coupon then
        q.samples+=index-2
        if q.samples>=3 then q.samples=0 q.coupon=true end
    end
    return row.log.."  /  +"..paid.." кр."..(q.coupon and "  •  скидка 60" or "")
end

-- Called only from the dock command path. The market's purchase lots
-- retain their origin and remaining quantities after the faction delivery.
function Profile.factionClaim(p,index)
    local row=A.factionContracts[index]
    if not row then return end
    local state=A.factionState(p,row)
    if state=="done" then return "Поручение уже закрыто" end
    if state=="prereq" then return "Откроется "..row.hint end
    if state=="rep" then return "Нужна репутация "..row.faction.." ≥ "..row.rep.."  /  "..row.hint end
    if state=="start" then return "Сначала начните полевой маршрут" end
    if state=="goal" then return "Ещё не выполнено  /  "..row.objective end
    if state=="port" then return "Сдайте в порту «"..A.systems[row.port].byId.port.name.."»" end
    if state~="ready" then return end
    local spent=0
    if row.kind=="cargo" then
        local key,origin=row.goods or "cells",row.origin or "nacre"
        local needed=row.goal
        local keep={}
        -- Build the remainder and the actual cost basis before modifying the
        -- authoritative profile. Other origins and unconsumed lots stay put.
        for _,lot in ipairs(p.lots[key] or {}) do
            local used=lot.origin==origin and math.min(needed,lot.count) or 0
            needed-=used
            spent+=used*lot.cost
            if lot.count>used then table.insert(keep,{origin=lot.origin,cost=lot.cost,count=lot.count-used}) end
        end
        if needed>0 or (p[key] or 0)<row.goal then return key=="cells" and "Нет подходящих батарей" or "Нет подходящей партии биошёлка" end
        p[key]-=row.goal
        p.lots[key]=keep
        p.legacyHold=nil
        if A.ordinaryCargo(p)>A.stats(p).hold then p.legacyHold=A.ordinaryCargo(p) end
    end
    p.completed[A.factionKey(row)]=true
    p.credits+=row.reward
    Profile.rep(p,row.faction,2)
    if row.conflict then Profile.rep(p,row.conflict,-2) end
    local reward=row.trophy or ("+"..row.reward.." кр.")
    if row.margin then reward..="  •  маржа груза "..(row.reward-spent).." кр." end
    return row.title.."  /  "..reward.."  •  "..row.faction.." +2"..(row.conflict and "  •  Дозор −2" or "")
end

-- Trusted World proves stationary position and elapsed project timer before this internal claim.
function Profile.settlementProject(p,index,mode,pos)
    if not Profile.settlementAccess(p) or mode~="space" or not pos or not Profile.settlementDistrict(p.settlementDistrict) then return end
    local Rules=stationRules()
    local row=Rules.projects[index]
    local point=row and A.settlement.projects[row.id]
    if not row or not point or not Rules.canProject(p,row.id) or (pos-point.pos).Magnitude>point.radius or not A.protected(A.systems[p.system],pos) then return end
    p.completed[row.receipt]=true
    return row.title.."  /  подтверждено"
end
function Profile.port(p,action,index,now)
    if action=="ship" and p.tycoonManualHull~=nil then return "Сначала завершите доставку груза" end
    if action=="settlementBuy" or action=="settlementStage" then
        if not Profile.settlementAccess(p) then return end
        local Rules=stationRules()
        local buying=action=="settlementBuy"
        local target=buying and 1 or index
        local district=buying and A.settlement.districts[index] or Profile.settlementDistrict(p.settlementDistrict)
        if not district or (buying and p.settlementDistrict~=nil) or (not buying and target<2) then return "Участок или этап недоступен" end
        local ready,why=Rules.canPurchase(p,target)
        if not ready then return why=="insufficient_credits" and "Не хватает кредитов" or why=="project_required" and "Сначала завершите проект" or "Этап уже закрыт или недоступен" end
        local row=Rules.levels[target]
        p.credits-=row.price
        if buying then p.settlementDistrict=district.id end
        p.completed[row.receipt]=true
        return row.title.."  /  −"..row.price.." кр."
    elseif ((A.settlement and p.system==A.settlement.system) or (A.raid and p.system==A.raid.system)) and stationMarket[action] then
        return "В поселении нет обычного рынка или верфи"
    elseif action=="faction" then
        return Profile.factionClaim(p,index)
    elseif action=="mail" then
        if p.system=="rune" and not p.mail then
            if p.mailAt>os.time() then return "Новый выпуск через "..(p.mailAt-os.time()).." с" end
            p.mail=true
            return "Почта Ковчега  /  доставьте в Прилив"
        elseif p.system=="thalas" and p.mail then
            p.mail,p.mailAt=false,os.time()+180
            p.credits+=45
            return "Архивная почта доставлена  /  +45 кр."
        end
        return "Почта ходит из Ковчега в Прилив"
    elseif action=="record" then
        if not p.sail or p.system~="nacre" or p.ending or (index~=1 and index~=2) then return end
        p.ending=index==1 and "public" or "private"
        p.completed.return_log=true
        p.credits+=90
        Profile.rep(p,index==1 and "Артель" or "Дозор",2)
        return "Запись доставлена в Гавань  /  +90 кр."
    elseif action=="report" then
        if p.sail then return "Гелиопарус уже установлен" end
        if p.system~="rune" or not p.seen.echo or p.beacons~=#A.beacons then return "Сначала расшифруйте сигнал в Эхе" end
        p.sail=true
        p.credits+=A.expeditionReward
        Profile.rep(p,"Спектр",5)
        return "Гелиопарус установлен  /  +"..A.expeditionReward.." кр.  •  Спектр +5"
    elseif action=="special" then
        local spec=A.special[p.ship]
        if not spec or index~=p.ship or A.specialState(p,p.ship)~="base" then return "Нет свободного профильного слота" end
        local price=spec.price-(p.survey.coupon and 60 or 0)
        if p.credits<price then return "Не хватает кредитов" end
        p.credits-=price
        p.special[tostring(p.ship)]=true
        p.survey.coupon=false
        return spec.name.."  /  "..spec.info
    elseif action=="specialRare" then
        -- Distinct command: a replay of the ordinary purchase can never buy
        -- the more expensive rare tier accidentally.
        local spec=A.special[p.ship]
        if not spec or index~=p.ship then return "Нет профильного слота" end
        local state=A.specialState(p,p.ship)
        if state~="ready" then
            if state=="contract" or state=="rep" then return "Условие: "..spec.rare.requirement end
            return state=="done" and "Редкий модуль уже установлен" or "Сначала установите обычный модуль"
        end
        local rare=spec.rare
        if p.credits<rare.price then return "Не хватает кредитов" end
        p.credits-=rare.price
        p.special[tostring(p.ship)]=2
        return rare.name.."  /  "..rare.info
    elseif action=="upgrade" then
        local m=A.modules[index]
        if not m or A.maxLevel(m,p.ship)==0 then return "Нет совместимого слота" end
        local n=p.level[m.key]
        local price=A.cost(m,n)
        if n>=A.maxLevel(m,p.ship) then return "Максимальный уровень" end
        if p.credits<price then return "Не хватает кредитов" end
        p.credits-=price
        p.level[m.key]+=1
        return m.name.."  •  установлен уровень "..(n+1)
    elseif action=="ship" then
        local ship=A.ships[index]
        if not ship then return end
        if A.capacity(p,index)<A.cargo(p) then return "Сначала разгрузите трюм" end
        local key=tostring(index)
        if not p.owned[key] then
            local price=A.shipPrice(p,index)
            if p.credits<price then return "Не хватает кредитов" end
            p.credits-=price
            p.owned[key]=true
        end
        p.ship=index
        p.legacyHold=nil
        return "Активный корабль  •  "..ship.name
    elseif action=="buy" or action=="fill" or action=="sellGoods" or action=="sell" then
        -- One server timestamp for validation and execution. If the displayed
        -- quote expired, refresh price without taking cargo or credits.
        local pricedAt=now or os.time()
        local goodIndex=action=="sell" and 1 or A.marketIndex(p,index,pricedAt,action=="sellGoods")
        if not goodIndex then return "Цена изменилась  /  обновите рынок" end
        local good=A.goods[goodIndex]
        if not good then return end
        local k=good.key
        local buy,sell=A.prices(p,k,nil,pricedAt)
        if action=="sell" or action=="sellGoods" then
            if p[k]==0 then return "Нет товара в трюме" end
            local total,markdown=A.saleQuote(p,k,pricedAt)
            local profitable=0
            for _,lot in ipairs(p.lots[k] or {}) do
                if lot.origin~=p.system and sell>lot.cost then profitable+=lot.count end
            end
            if p.crossed and profitable>=3 and p[k]>=3 then
                Profile.rep(p,"Артель",1)
                p.crossed=false
            end
            local extra=k=="silk" and Chapter.sold(p,p.lots.silk,p.silk)
            if p.lots[k] then p.lots[k]={} end
            p.credits+=total
            p[k]=0
            p.legacyHold=nil
            if A.ordinaryCargo(p)>A.stats(p).hold then p.legacyHold=A.ordinaryCargo(p) end
            return good.name.."  /  продано на "..total.." кр."..(markdown>0 and "  •  опт −"..markdown.." кр." or "")..(extra and "  •  "..extra or "")
        end
        if buy<=0 then return "Кобальт добывается в Россыпи" end
        local free=A.stats(p).hold-A.cargo(p)
        if free<=0 then return "Трюм заполнен" end
        if p.credits<buy then return "Не хватает кредитов" end
        local unit,quantity=A.purchase(p,k,action=="fill",pricedAt)
        p.credits-=quantity*unit
        Profile.loadCargo(p,k,quantity,unit)
        return good.name.."  +"..quantity.." т  /  −"..quantity*unit.." кр."
    elseif action=="job" then
        local job=A.jobs[index]
        if not job then return end
        if p.completed[job.id] then return "Контракт уже закрыт" end
        if p.job==0 then
            p.job,p.jobId,p.distinct=index,job.id,{}
            return "Принято  •  "..job.name
        end
        if p.job~=index then return "Сначала завершите или отмените текущее задание" end
        if p.progress<job.goal then return "Задание ещё не выполнено" end
        p.completed[job.id]=true
        p.credits+=job.reward
        Profile.rep(p,job.faction,2)
        p.job,p.progress,p.jobId,p.distinct=0,0,"",{}
        return "Контракт закрыт  +"..job.reward.." кр."
    elseif action=="cancel" then
        if A.jobs[p.job] and p.progress>=A.jobs[p.job].goal then return "Заберите награду за контракт" end
        p.job,p.progress,p.jobId,p.distinct=0,0,"",{}
        return "Контракт отменён"
    end
end

return Profile
