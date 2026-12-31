local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local Flight=require(script.Parent.Flight)
local Obstacles=require(script.Parent.Obstacles)
local Collisions=require(script.Parent.Collisions)
local Combat=require(script.Parent.Combat)
local Raid=A.raid and A.raid.enabled and require(script.Parent.Raid) or nil
local Chapter=require(game.ReplicatedStorage.Perigee.Chapter)
local World={}
World.__index=World
local account,finishRare

-- Kept on World rather than accepting a client-supplied timestamp.
function World:rareNow() return os.time() end

function World.new(id,network)
    local system=A.systems[id or A.active]
    local w=setmetatable({time=0,system=system,network=network,enemies={},players={},missiles={},effects={}},World)
    w.zones,w.haulers=Obstacles.forSystem(system),{}
    Collisions.traffic(w)
    -- Dense stable IDs simplify contacts, rewards and saved bounty timers.
    -- Only slots belonging to this system may ever become active.
    for i,spec in ipairs(A.enemies) do
        w.enemies[i]={id=i,spec=spec,hp=0,pos=spec.home,respawn=0}
    end
    if Raid then Raid.init(w) end
    return w
end

function World.network()
    local network={}
    for id in pairs(A.systems) do network[id]=World.new(id,network) end
    local cfg=A.settlement
    if cfg and cfg.enabled and cfg.tycoon and cfg.tycoonRental and cfg.rentalEscortsReady then
        local out=network[cfg.system]
        if out then
            local Manual=require(script.Parent.TycoonManual)
            out.escortManager=require(script.Parent.FreightEscort).new()
            out.freightManager=require(script.Parent.FreightRoute).new(function(id)
                local s=out.players[id]
                return s and Manual.rentalOwner(out,s,id) and s or nil
            end)
        end
    end
    return network
end

local function commissioningEnabled() return A.settlement and A.settlement.enabled and A.settlement.production==true end
local function productionRules() return require(game.ReplicatedStorage.Perigee.StationPilotRules) end
local function productionServer() return require(script.Parent.StationProduction) end
local function bumpProduction(s)
    s.productionEpoch=(s.productionEpoch or 0)+1
    s.stationProductionTicket=nil
end
local function tycoonEnabled() return A.settlement and A.settlement.enabled and A.settlement.tycoon==true end
local function tycoonManual() return require(script.Parent.TycoonManual) end
local tycoonNotes={workshop="Партия готова",bulkLoad="Груз на борту",rent="Рейс арендован",rentalCancel="Аренда отменена",rentalDepart="Фрахт вылетел",rentalGate="Фрахт прошёл шлюз",rentalArrive="Фрахт доставлен",rentalSale="Фрахт продан",enable="Фабрика включена",pause="Фабрика остановлена",produce="Партия произведена",load="Партия погружена",unload="Партия возвращена",depart="Доставка началась",arrive="Груз доставлен  /  продайте в порту",sell="Груз продан"}
local function runTycoon(w,s,op,proof)
    if not tycoonEnabled() or s.world~=w or w.players[s.id]~=s or s.saving or s.tycoonUncertain or s.claimPending and s.claimPending() then return false end
    local Manual=tycoonManual();local ticket=Manual.prepare(w,s,s.id,op,proof)
    if not ticket then w:note(s,"Проверьте этап и доступ к терминалу");return false end
    local before=Profile.read(s.p)
    s.saving=true;s.tycoonOperation=op
    local ok,status=pcall(function()
        if s.tycoonPort then return s.tycoonPort(ticket) end
        if s.storage=="session" then
            local candidate=Profile.read(s.p);local claim=Manual.stage(ticket,candidate,before)
            if not claim then return "rejected" end
            candidate.rev=before.rev+1;if not Manual.permits(before,candidate,s.id,claim,before,ticket) then return "rejected" end
            table.clear(s.p);for k,v in pairs(candidate) do s.p[k]=v end;return "committed"
        end
        return "rejected"
    end)
    s.saving=nil;s.tycoonOperation=nil
    if ok and status=="committed" then
        if op=="produce" then s.tycoonWork=0 end
        if op=="arrive" or op=="sell" then Manual.invalidate(s) end
        if w.players[s.id]==s then w:note(s,tycoonNotes[op].."  /  подтверждено") end
    elseif not ok or status=="pending" then
        s.tycoonUncertain={op=op,before=before,ticket=ticket,hasClaim=s.claimPending and s.claimPending()==true or false}
        if w.players[s.id]==s then w:note(s,"Операция ожидает подтверждения") end
    elseif ok and status=="retry" then
        -- Definitive busy lease: same trusted action may retry; never retry an
        -- ambiguous write, which is held by Storage.claimPending instead.
        if op=="depart" or op=="arrive" or op=="produce" or op=="rentalDepart" or op=="rentalGate" or op=="rentalArrive" or op=="rentalSale" then s.tycoonQueued={world=w,op=op,proof=proof,retryAt=w.time+2} end
        if w.players[s.id]==s then w:note(s,"Ожидаем свободную запись") end
    else
        if op=="produce" then s.tycoonRetryAt=w.time+2 end
        if string.sub(op,1,6)=="rental" then s.tycoonRentalRetryAt=w.time+2 end
        if w.players[s.id]==s then w:note(s,"Операция не подтверждена") end
    end
    return true
end
-- Called only by the active room controller, never a remote receipt.
function World:workshop(s,kind,token)
    if not token or s.mode~="walk" or not A.settlement.tycoonBulk then return false end
    local op=kind=="build" and "workshop" or kind=="load" and "bulkLoad"
    local before=s.p.rev
    return op and runTycoon(self,s,op,token) and s.p.rev==before+1 or false
end

local function pumpTycoon(w,s)
    local q=s.tycoonQueued
    if not q or q.scheduled then return end
    if q.world~=w or w.players[s.id]~=s then s.tycoonQueued=nil;return end
    if s.saving or s.tycoonUncertain or s.claimPending and s.claimPending() or w.time<(q.retryAt or 0) then return end
    q.scheduled=true
    task.defer(function()
        if s.tycoonQueued~=q then return end
        q.scheduled=nil
        if s.world~=w or w.players[s.id]~=s then s.tycoonQueued=nil;return end
        if s.saving or s.tycoonUncertain or s.claimPending and s.claimPending() then return end
        s.tycoonQueued=nil;runTycoon(w,s,q.op,q.proof)
    end)
end
local function queueTycoon(w,s,op,proof)
    if not tycoonEnabled() or s.tycoonQueued or s.tycoonUncertain then return end
    s.tycoonQueued={world=w,op=op,proof=proof};pumpTycoon(w,s)
end
local function tycoonDeparturePending(s)
    return s.tycoonOperation=="depart" or s.tycoonQueued and s.tycoonQueued.op=="depart" or s.tycoonUncertain and s.tycoonUncertain.op=="depart"
end
local function tickTycoon(w,s,dt)
    if not tycoonEnabled() then return end
    local Manual=tycoonManual()
    if s.tycoonUncertain then
        local u=s.tycoonUncertain
        if Manual.matches(u.before,u.ticket,s.p) then
            s.tycoonUncertain=nil
            if u.op=="produce" then s.tycoonWork=0 end
            if u.op=="arrive" or u.op=="sell" then Manual.invalidate(s) end
        elseif u.hasClaim and s.claimPending and not s.claimPending() then s.tycoonUncertain=nil end
    end
    if tycoonDeparturePending(s) then s.vel=Vector3.zero;s.input={} end
    if s.mode=="down" then Manual.invalidate(s) end
    pumpTycoon(w,s)
    if s.saving or s.tycoonQueued or s.tycoonUncertain or s.claimPending and s.claimPending() then return end
    if Manual.canWork(w,s,s.id) and w.time>=(s.tycoonRetryAt or 0) then
        s.tycoonWork=math.min(Manual.workNeeded(),(s.tycoonWork or 0)+math.clamp(dt,0,.2))
        if s.tycoonWork>=Manual.workNeeded() then queueTycoon(w,s,"produce") end
    end
end
local function tickRental(w,s)
    if not tycoonEnabled() then return end
    local c=s.p.tycoon and s.p.tycoon.carriers[2]
    local m=c and c.kind=="rental" and c.manifest
    if not m then s.tycoonRentalStatus=nil;s.tycoonRentalLaunching=nil;return end
    local Manual=tycoonManual()
    if not Manual.rentalEnabled() then s.tycoonRentalStatus="disabled";return end
    local manager=w.freightManager
    if not manager or not Manual.rentalOwner(w,s,s.id) then s.tycoonRentalStatus="paused";return end
    if m.phase=="arrived" then
        manager.ack(s.id,m.id)
        s.tycoonRentalStatus=Manual.ready(w,s,s.id,"rentalSale") and "arrived" or "wallet_limit";s.tycoonRentalLaunching=nil
        if w.time>=(s.tycoonRentalRetryAt or 0) and s.tycoonRentalStatus=="arrived" and not s.saving and not s.tycoonQueued and not s.tycoonUncertain and not (s.claimPending and s.claimPending()) then queueTycoon(w,s,"rentalSale") end
        return
    end
    local view=manager.snapshot(s.id,m.id)
    if not view then
        if w.time<(s.tycoonRentalRetryAt or 0) or s.saving or s.tycoonQueued or s.tycoonUncertain or s.claimPending and s.claimPending() then return end
        local started,why=manager.start(s.id,s,m.id)
        if not started then s.tycoonRentalStatus=why;s.tycoonRentalRetryAt=w.time+2;return end
        view=started
    end
    s.tycoonRentalStatus=view.status;s.tycoonRentalLaunching=m.phase=="reserved" and view.status~="failed"
    local proof=manager.pending(s.id,m.id)
    if not proof then return end
    if manager.ack(s.id,m.id) then return end
    local op=proof.stage=="depart" and "rentalDepart" or proof.stage=="gate" and "rentalGate" or proof.stage=="arrival" and "rentalArrive"
    if op and w.time>=(s.tycoonRentalRetryAt or 0) and not s.saving and not s.tycoonQueued and not s.tycoonUncertain and not (s.claimPending and s.claimPending()) and Manual.ready(w,s,s.id,op,proof) then
        queueTycoon(w,s,op,proof)
    end
end
function World:departWorkshop(s,t)
    if not A.settlement.tycoonBulk or s.mode~="space" or t.world~=self or t.pilot~=s or t.profile~=s.p
        or t.ship~=s.p.ship or t.district~=s.p.settlementDistrict or s.pos~=t.parkedPos then return end
    local berth=A.settlement.districtById[t.district]
    if not berth or (s.pos-berth.pos).Magnitude>berth.radius or not A.protected(self.system,s.pos) then return end
    if tycoonManual().launched(self,s,true) then
        s.vel=Vector3.zero;s.input={}
        queueTycoon(self,s,"depart")
    end
end
local function launchPilot(s)
    local fromDock=s.mode=="dock" and s.world.system.id=="outlands" and s.world.system.byId.port and (s.pos-s.world.system.byId.port.pos).Magnitude<=s.world.system.byId.port.radius
    if commissioningEnabled() then bumpProduction(s) end
    Flight.launch(s)
    if tycoonEnabled() and tycoonManual().launched(s.world,s,fromDock) then
        s.vel=Vector3.zero;s.input={};queueTycoon(s.world,s,"depart")
    end
end
function World:add(id,name,p,storage)
    local s={id=id,name=name,p=p,world=self,storage=storage,nextScan=0,nextJump=0,sample=1,seq=0,productionEpoch=0}
    self.players[id]=s
    Flight.reset(s)
    return s
end

function World:note(s,message)
    s.message=message
    s.seq+=1
end

function World:effect(kind,a,b)
    if #self.effects<96 then table.insert(self.effects,{kind,a,b}) end
end

function World:dock(s)
    local delivered=tycoonEnabled() and tycoonManual().docked(self,s)
    if commissioningEnabled() then bumpProduction(s) end
    if Raid and Raid.isWorld(self) and s.mode=="down" then Raid.down(self,s) end
    s.speedRelay=nil
    s.archiveScan=nil
    s.stationArenaOptIn,s.stationScan=nil,nil
    if s.mode=="down" then s.rare=nil end
    Flight.reset(s)
    if delivered then queueTycoon(self,s,"arrive") end
    local q=A.repairQuote(s.stats,s.hp,s.armor,s.p.credits)
    self:note(s,q.total>0 and ("В доке  /  ремонт на базе "..q.total.." кр.") or "В доке  /  корабль готов")
    if s.rare and s.rare.stage=="return" and not s.saving then
        if not s.port then finishRare(self,s)
        elseif s.rareDockPending~=s.rare then
            -- DataStore may yield: a single returning pilot must not suspend
            -- Heartbeat's shared simulation of every player and system.
            local encounter=s.rare
            s.rareDockPending=encounter
            task.spawn(function()
                if s.rareDockPending~=encounter then return end
                s.rareDockPending=nil
                if self.players[s.id]~=s or s.world~=self or s.mode~="dock" or s.rare~=encounter or s.saving then return end
                finishRare(self,s)
            end)
        end
    end
end

local function axis(n)
    return if typeof(n)=="number" and n==n then math.clamp(n,-1,1) else 0
end

function World:input(s,u)
    if tycoonEnabled() and tycoonDeparturePending(s) then s.input={};return end
    if typeof(u)~="table" or (s.mode~="space" and s.mode~="surface") then return end
    s.input={time=self.time,thrust=axis(u[1]),yaw=axis(u[2]),pitch=axis(u[3]),
        brake=u[5]==true,boost=u[6]==true,fire=u[7]==true}
end

local function jump(w,s,gate)
    local cfg=A.settlement
    local entry=cfg and cfg.enabled and w.system.id=="nacre" and gate==cfg.entry
    local exit=cfg and w.system.id==cfg.system and gate.id==cfg.returnGate
    local raidEntry=Raid and w.system.id=="nacre" and gate==A.raid.entry
    local raidExit=Raid and Raid.isWorld(w) and gate.id==A.raid.returnGate
    if entry and not A.settlementAccess(s.p) then return end
    if raidEntry and not Raid.entryReady(w,s) then return end
    if not exit and not raidExit and not s.p.seen.lab then w:note(s,"Сначала изучите Линзу  /  M → Линза → F") return end
    if gate.key and not s.p.seen[gate.key] then
        w:note(s,"Нужны координаты Кромки  /  J к Нефриту → F")
        return
    end
    if s.nextJump>w.time then w:note(s,"Врата заряжаются  /  "..math.ceil(s.nextJump-w.time).." с") return end
    local dest=w.network and w.network[gate.to]
    if not dest or w.players[s.id]~=s then return end
    local arrival=dest.system.byId[gate.arrival or "gate"]
    if not arrival then return end
    if raidExit then Raid.leave(w,s) end
    if commissioningEnabled() then bumpProduction(s) end
    w.players[s.id]=nil
    dest.players[s.id]=s
    s.world,s.p.system=dest,gate.to
    s.target,s.track,s.lock,s.drive=nil,false,0,nil
    s.boostActive=false
    s.speedRelay=nil
    s.pvpTarget=nil
    s.research,s.rare,s.radioCheckAt,s.archiveScan,s.neutralScan=nil,nil,nil,nil,nil
    s.salvagePending=nil
    s.p.crossed=true
    s.nextJump=dest.time+3
    if entry or exit then s.stationArenaOptIn,s.stationScan=nil,nil; s.grace=dest.time+6 end
    if raidEntry or raidExit then s.raidOptIn,s.raidHolder=nil,nil; s.grace=dest.time+6 end
    s.vel,s.dir=Vector3.zero,-arrival.pos.Unit
    s.pos=arrival.pos+s.dir*arrival.stop
    s.nav,s.bank,s.input=nil,0,{}
    if tycoonEnabled() then tycoonManual().crossed(w,s,gate) end
    s.yawRate,s.pitchRate=0,0
    dest:note(s,A.galaxies[dest.system.galaxy].name.."  •  "..dest.system.name.."  /  H в порт  •  J экспедиция")
end

local function scanBeacon(w,s)
    local beacon=A.beacons[s.p.beacons+1]
    if not beacon then w:note(s,"Сигнал собран  /  H на орбиту → J к Эху") return end
    if (beacon.pos-s.pos).Magnitude>72 or s.vel.Magnitude>12 then
        s.scan=nil
        w:note(s,"Остановитесь в радиусе 72 м  /  J к маяку")
    elseif not s.scan then
        s.nav=nil
        s.scan=w.time
        w:note(s,"Настройка  /  оставайтесь у маяка 3 с")
    elseif w.time-s.scan>=A.scanSeconds then
        s.scan=nil
        s.p.beacons+=1
        local hint=s.p.beacons==#A.beacons and "H на орбиту → J к Эху" or "J к следующему"
        w:note(s,beacon.name.."  •  связь установлена  /  "..hint)
    end
end

account=function(s,cmd,arg)
    if not s.port then
        if cmd=="settlementProject" then return Profile.settlementProject(s.p,arg,s.mode,s.pos) end
        if cmd=="archive" then return Profile.archiveClaim(s.p,arg,s.mode,s.pos) end
        if cmd=="rare" then return Profile.encounter(s.p,arg,s.mode,s.pos) end
        if cmd=="find" then return Profile.find(s.p,arg,s.mode,s.pos,os.time()) end
        if cmd=="postal" then return Chapter.deliver(s.p,s.mode,s.pos,arg) end
        if cmd=="ward" then return Chapter.perform(s.p,s.mode,s.pos,arg) end
        return Profile.port(s.p,cmd,arg)
    end
    s.saving=true
    local ok,result=pcall(s.port,cmd,arg)
    s.saving=nil
    return if ok then result else "Не удалось обработать заявку"
end

finishRare=function(w,s)
    local encounter=s.rare
    if not encounter or encounter.stage~="return" then return false end
    local row=A.rareEvents[encounter.index]
    if not A.rareDelivery(row,s.p,s.mode,s.pos) then return false end
    if s.saving then return true end
    local msg=account(s,"rare",row.index)
    if s.p.completed["rare:"..row.id] then s.rare=nil end
    if msg then w:note(s,msg) end
    return true
end

local function validRareScan(w,s,row)
    local open=A.rareOpen(s.p,w:rareNow())
    return open==row and s.mode=="space" and not s.nav and s.vel.Magnitude<=A.surveySpeed
        and (s.pos-row.pos).Magnitude<=row.radius and not A.protected(w.system,s.pos)
end

local function rareInteract(w,s)
    if finishRare(w,s) then return true end
    if s.rare and s.rare.stage=="return" then return false end
    local row=A.rareOpen(s.p,w:rareNow())
    if not row or (s.pos-row.pos).Magnitude>row.radius then return false end
    if not validRareScan(w,s,row) then w:note(s,"X   остановитесь у радиосигнала") return true end
    local duration=A.duration(s.p,row)
    if not s.rare or s.rare.index~=row.index then
        s.rare={index=row.index,stage="scan",started=w.time}
        w:note(s,row.action.."  /  удерживайте позицию "..duration.." с")
        return true
    end
    if w.time-s.rare.started<duration then return true end
    s.rare.stage="return"
    s.nav,s.track,s.input=row.retreat,false,{}
    w:note(s,"Принято  /  курс к «"..w.system.byId[row.retreat].name.."»")
    return true
end

local function validArchiveScan(w,s,row)
    return row and A.archiveAt(s.p,s.mode,s.pos)==row and not s.nav
        and s.vel.Magnitude<=A.surveySpeed and A.protected(w.system,s.pos)
end
local function archiveInteract(w,s)
    local row=A.archiveAt(s.p,s.mode,s.pos)
    if not row then return false end
    if not validArchiveScan(w,s,row) then w:note(s,"X   остановитесь у архивной метки") return true end
    if not s.archiveScan or s.archiveScan.index~=row.index then
        s.archiveScan={index=row.index,started=w.time}
        w:note(s,"Расшифровка  /  удерживайте позицию "..row.seconds.." с")
        return true
    end
    if w.time-s.archiveScan.started<row.seconds then return true end
    local msg=account(s,"archive",row.index)
    if s.p.completed[A.archiveKey(row)] then s.archiveScan=nil end
    if msg then w:note(s,msg) end
    return true
end

-- Physical position, speed and timer are authoritative. No new remote claim,
-- reward, reputation or trade action; these are ordinary persistent journal entries.
local function validNeutralScan(w,s,row)
    return row and s.world==w and w.players[s.id]==s and s.hp>0 and s.p.system==w.system.id
        and A.neutralAt(s.p,s.mode,s.pos)==row and not s.nav and s.vel.Magnitude<=A.surveySpeed
end
local function neutralInteract(w,s)
    local row=A.neutralAt(s.p,s.mode,s.pos)
    if not row then return false end
    if not validNeutralScan(w,s,row) then
        s.neutralScan=nil
        w:note(s,"X   Остановитесь у точки наблюдения")
        return true
    end
    if not s.neutralScan or s.neutralScan.id~=row.id then
        s.neutralScan={id=row.id,started=w.time}
        w:note(s,"Наблюдение  /  удерживайте позицию "..row.seconds.." с")
        return true
    end
    if w.time-s.neutralScan.started<row.seconds then return true end
    s.p.completed[row.receipt]=true
    s.neutralScan=nil
    local nextRow=A.neutralNext(s.p)
    w:note(s,nextRow and "Запись сохранена  /  следующий образец: Руна  •  L" or "Пыль и следы  /  оба наблюдения в журнале L")
    return true
end

local function scanning(w,s,row)
    return row and s.mode=="space" and not s.nav and s.vel.Magnitude<=A.surveySpeed
        and A.available(row,os.time()) and A.surveyAt(w.system,s.pos)==row
end

-- A completed salvage scan is the only producer of this runtime marker.
-- Profile.find (never a remote command) sets found.beltOuter only in its
-- confirmed server claim, locally or by Storage's exact receipt recovery.
local function salvageConfirmed(w,s)
    local pending=s.salvagePending
    if not pending then return end
    if pending.world~=w or s.world~=w or w.players[s.id]~=s or s.mode~="space"
        or s.hp<=0 or s.hull~=pending.hull or s.p.ship~=pending.hull
        or A.window(os.time())~=pending.window then
        s.salvagePending=nil
        return
    end
    local q=s.p.survey
    if q.window~=pending.window or not q.found.beltOuter then return end
    -- Consume before applying: an account callback and the next frame may
    -- both see the receipt transition, but only one can deliver the bonus.
    s.salvagePending=nil
    s.armor=math.min(s.stats.armor,s.armor+12)
    Profile.remember(s)
end

local function research(w,s,row)
    local p=s.p
    local now=os.time()
    if not A.available(row,now) then w:note(s,"Аномалия откроется через "..math.ceil((3600-now%3600)/60).." мин") return end
    if row.risk==3 and not w.enemies[3].cleared then w:note(s,"Остов охраняет Корсар") return end
    if p.survey.window==A.window(now) and p.survey.found[row.id] then w:note(s,"Уже изучено  /  "..row.log) return end
    if not scanning(w,s,row) then w:note(s,"X  /  остановитесь у сигнала") return end
    if s.research~=row then
        s.research,s.started=row,w.time
        if row.risk==4 then w.guardUntil=w.time+30 end
        w:note(s,"Сканирование  /  удерживайте позицию")
        return
    end
    if w.time-s.started<A.duration(p,row) then return end
    s.research=nil
    -- The availability, location, stationary timer and absence of an
    -- already-found receipt were checked above, before starting this claim.
    local window=A.window(now)
    if row.risk==2 and row.id=="beltOuter" and not (p.survey.window==window and p.survey.found.beltOuter) then
        s.salvagePending={world=w,hull=s.hull,window=window}
    end
    local msg=account(s,"find",row.risk)
    salvageConfirmed(w,s)
    if p.survey.window==window and p.survey.found[row.id] then
        s.stats=A.stats(p)
    end
    if msg then w:note(s,msg) end
end

-- Occasional reinforcement of a known optional pirate sector. Reuse an
-- existing reserve slot and its shared bounty key; never add a payout or a
-- new enemy ID. This is additive only when the normal party budget allows.
local extraRules={warning=5,rollEvery=60,cooldown=180,chance=.20,wait=35,minDefense=180}
local function extraEligible(w,s)
    if w.players[s.id]~=s or s.world~=w or s.mode~="space" or s.hp<=0 or s.p.ship==1
        or not s.p.sail or A.protected(w.system,s.pos) then return false end
    local stats=s.stats
    return stats and stats.hp+stats.armor+stats.shield>=extraRules.minDefense
end

local function safeExtraSector(w,zone)
    local eligible=false
    for _,s in pairs(w.players) do
        if s.mode~="space" or s.hp<=0 then continue end
        local distance=(s.pos-zone.pos).Magnitude
        if distance<=zone.r+500 and not A.protected(w.system,s.pos) then
            -- Do not add a scripted/random reinforcement on top of a weak
            -- pilot's ordinary sector experience. Normal waves are unchanged.
            if not extraEligible(w,s) then return false end
            if distance<=zone.r then eligible=true end
        end
    end
    return eligible
end

local function extraCandidate(w)
    local scripted,random
    for zoneId,zone in ipairs(A.patrols) do
        if not zone.optional or zone.system~=w.system.id or not safeExtraSector(w,zone) then continue end
        for _,s in pairs(w.players) do
            if not extraEligible(w,s) or (s.pos-zone.pos).Magnitude>zone.r then continue end
            local encounter=s.rare
            local row=encounter and A.rareEvents[encounter.index]
            if row and row.zone==zoneId and encounter.stage=="scan" and (row.id=="rareCourier" or row.id=="rareBeacon")
                and A.rareOpen(s.p,w:rareNow())==row then
                local window=math.floor((w:rareNow()-row.offset)/900)
                if (w.extraMissionWindow or {})[row.id]~=window then
                    scripted={zone=zoneId,kind="mission",mission=row.id,window=window}
                end
            elseif zone.risk>=3 and s.vel.Magnitude>=50 and not random then
                random={zone=zoneId,kind="random"}
            end
        end
        if scripted then return scripted,random end
    end
    return scripted,random
end

local function extraNote(w,zone,message)
    for _,s in pairs(w.players) do
        if extraEligible(w,s) and (s.pos-zone.pos).Magnitude<=zone.r then w:note(s,message) end
    end
end

local function extraUpdate(w)
    local event=w.extraEncounter
    if event then
        local zone=A.patrols[event.zone]
        local slot=event.slot and w.enemies[event.slot]
        -- An escape, weak arrival, destroyed extra hull, or lack of a free
        -- inbound slot ends only the extra wave. Existing mission progress
        -- and ordinary enemies are untouched.
        if not safeExtraSector(w,zone) or event.spawned and (not slot or slot.hp<=0)
            or not event.spawned and w.time>=event.readyAt+extraRules.wait then
            if slot and event.spawned and slot.hp>0 then slot.leaving=true end
            w.extraEncounter=nil
            return
        end
        return
    end
    if w.time<(w.extraCooldownUntil or 0) or w.time<(w.extraSampleAt or 0) then return end
    w.extraSampleAt=w.time+1
    local scripted,random=extraCandidate(w)
    if not scripted then
        if not random or w.time<(w.extraNextRoll or 0) then return end
        w.extraNextRoll=w.time+extraRules.rollEvery
        -- World-local pseudo-random sequence, not a per-frame roll or a
        -- client clock. Does not reseed any existing game RNG.
        local seed=w.extraSeed
        if not seed then
            seed=math.max(1,w:rareNow()%2147483647)
            for i=1,#w.system.id do seed=(seed*31+string.byte(w.system.id,i))%2147483647 end
            seed=math.max(1,seed)
        end
        seed=(seed*48271)%2147483647;w.extraSeed=seed
        if seed/2147483647>=extraRules.chance then return end
    end
    event=scripted or random
    event.readyAt=w.time+extraRules.warning
    w.extraCooldownUntil=w.time+extraRules.cooldown
    w.extraEncounter=event
    if scripted then w.extraMissionWindow=w.extraMissionWindow or {};w.extraMissionWindow[event.mission]=event.window end
    extraNote(w,A.patrols[event.zone],"РАДИО: возможное подкрепление пиратов через 5 сек. / покиньте опасный сектор")
end

local function extraInboundSafe(w,e)
    for _,site in ipairs(w.system.sites) do
        if site.id=="port" or site.to then
            if (e.pos-site.pos).Magnitude<math.max(3000,site.radius+2500) then return false end
        end
    end
    return true
end

-- Count each live pilot once for the global budget and once per nearby
-- optional sector. Protected and docked players create no reserve demand.
local function encounterDemand(w)
    local counts,total={},0
    for _,s in pairs(w.players) do
        if s.mode~="space" or s.hp<=0 or A.protected(w.system,s.pos) then continue end
        local nearby=false
        for id,zone in ipairs(A.patrols) do
            if zone.optional and zone.system==w.system.id and (s.pos-zone.pos).Magnitude<=zone.r+1400 then
                counts[id]=(counts[id] or 0)+1
                nearby=true
            end
        end
        if nearby then total+=1 end
    end
    local cap=A.optionalCap(total)
    local budget=cap-(w.bossOwner and 1 or 0)
    for id in pairs(counts) do budget-=A.patrols[id].crewSize end
    -- First reserve the original crews, then distribute remaining places
    -- in rounds so one busy sector cannot monopolise all reinforcements.
    local quota={}
    for rank=1,A.optionalReserveCap do
        for id,zone in ipairs(A.patrols) do
            if budget<=0 then break end
            if (counts[id] or 0)>rank and not (w.bossOwner and id==A.bossChallenge.zone) then
                quota[id]=rank
                budget-=1
            end
        end
    end
    -- Idle visible crews must not permanently consume every slot needed by
    -- a newly occupied sector. Keep the existing cap and visible departure;
    -- release only obsolete base slots needed by ordinary crews and their
    -- already-budgeted party reserves (never by optional random extras).
    local occupied,missing,departing=0,0,0
    for _,e in ipairs(w.enemies) do
        local z=A.patrols[e.spec.zone]
        if z and z.optional and z.system==w.system.id then
            if e.hp>0 then
                occupied+=1
                if e.leaving or e.spec.reserve and not counts[e.spec.zone] then departing+=1 end
            elseif counts[e.spec.zone] and not e.spec.boss and (not e.spec.reserve or e.spec.reserve<=(quota[e.spec.zone] or 0))
                and not e.engaged and w.time>=(e.respawn or 0) then missing+=1 end
        end
    end
    local needed=math.max(0,occupied+missing-cap-departing)
    if needed>0 then
        for _,e in ipairs(w.enemies) do
            if needed<=0 then break end
            local z=A.patrols[e.spec.zone]
            if z and z.optional and z.system==w.system.id and e.hp>0 and not e.leaving
                and not e.spec.reserve and not e.spec.boss and not counts[e.spec.zone] then
                e.leaving=true;e.capacityRetire=true;needed-=1
            end
        end
    end
    -- Normal crews/reserves and boss keep priority. An announced extra
    -- selects one not-already-demanded reserve; it never creates another
    -- slot if later normal party demand includes this one.
    local event=w.extraEncounter
    local extraId
    if event and not w.bossOwner and w.time>=event.readyAt and budget>0 then
        if not event.slot then
            for i,e in ipairs(w.enemies) do
                if e.spec.zone==event.zone and e.spec.reserve and e.spec.reserve>(quota[event.zone] or 0)
                    and e.hp<=0 and not e.engaged and w.time>=(e.respawn or 0) then event.slot=i;break end
            end
        end
        extraId=event.slot
    end
    return quota,cap,extraId
end

local function eliteInteract(w,s)
    local rules=A.bossChallenge
    if not A.bossAt(s.p,s.mode,s.pos) then return false end
    if s.p.completed[rules.receipt] then w:note(s,"Испытание уже пройдено  /  Ковчег") return true end
    if not A.bossEligible(s.p) then w:note(s,"Допуск: усиленный корпус, защита от 250; Стриж исключён") return true end
    if s.nav or s.vel.Magnitude>A.surveySpeed or A.protected(w.system,s.pos) then w:note(s,"X   остановитесь у метки Арбитра") return true end
    if w.bossOwner then w:note(s,w.bossOwner==s and "Испытание уже идёт" or "Испытание занято другим пилотом") return true end
    local elite=w.enemies[rules.id]
    if elite.hp>0 or w.time<(elite.respawn or 0) then w:note(s,"Арбитр ещё не готов  /  дождитесь ухода") return true end
    local _,cap=encounterDemand(w)
    local active=0
    for _,other in ipairs(w.enemies) do
        if other.hp>0 and A.patrols[other.spec.zone].optional then active+=1 end
        if other.spec.zone==rules.zone and not other.spec.boss and (other.hp>0 or not other.spec.reserve and not other.engaged) then
            w:note(s,"Сначала зачистите обычный отряд P4")
            return true
        end
    end
    if active>=cap then w:note(s,"Сектор занят  /  освободите место для Арбитра") return true end
    w.bossOwner=s
    elite.engaged=false
    w:note(s,"Арбитр на подходе  /  щит, разряд, уязвимость")
    return true
end

-- The contact is deliberately a fallback, not an alternative to docking,
-- gateways, existing research or an active return mission.
local function civilContact(w,s)
    local rule=A.civilRelay
    if w.system.id~=rule.system or s.world~=w or w.players[s.id]~=s or s.mode~="space" or s.hp<=0
        or (s.nav and not rule.transit[s.nav]) or s.p.completed[rule.receipt]
        or not A.protected(w.system,s.pos) or A.near(s.pos,w.system) or A.archiveAt(s.p,s.mode,s.pos)
        or A.surveyAt(w.system,s.pos) or (s.rare and s.rare.stage=="return") then return end
    local rare=A.rareOpen(s.p,w:rareNow())
    if rare and (s.pos-rare.pos).Magnitude<=rare.radius then return end
    local contact,nearest=nil,math.huge
    for _,b in ipairs(w.haulers) do
        local distance=(s.pos-b.pos).Magnitude
        if b.cargo and not b.service and distance>=rule.minimum and distance<=rule.maximum and distance<nearest then
            contact,nearest=b,distance
        end
    end
    return contact
end

local function stationEnterReady(w,s)
    local cfg=A.settlement
    return cfg and cfg.enabled and w.system.id=="nacre" and w.system.byId[cfg.entry.id]==cfg.entry
        and s.world==w and w.players[s.id]==s and s.p.system==w.system.id and s.mode=="space" and s.hp>0
        and not s.nav and s.vel.Magnitude<=A.surveySpeed and (s.pos-cfg.entry.pos).Magnitude<=cfg.entry.radius
        and A.settlementAccess(s.p) and w.time>=s.nextJump
end
local function stationArenaReady(w,s)
    local cfg=A.settlement
    return cfg and cfg.enabled and cfg.arena.enabled and w.system.id==cfg.system and Profile.settlementAccess(s.p)
        and s.world==w and w.players[s.id]==s and s.hp>0 and (s.mode=="dock" or (s.mode=="space" and not s.nav
            and s.vel.Magnitude<=A.surveySpeed and (s.pos-cfg.arena.staging).Magnitude<=cfg.arena.stagingR and A.protected(w.system,s.pos)))
end
local function currentStationProject(w,s)
    if w.system.id~=A.settlement.system or not Profile.settlementAccess(s.p) or not Profile.settlementDistrict(s.p.settlementDistrict)
        or s.world~=w or w.players[s.id]~=s or s.hp<=0 or s.mode~="space" then return end
    local Rules=require(game.ReplicatedStorage.Perigee.SettlementRules)
    local row,ready=Rules.project(s.p)
    local point=row and A.settlement.projects[row.id]
    if ready and point then return row,point end
end
local function stationCourseReady(w,s,site)
    if s.saving or (s.claimPending and s.claimPending()) then return false end
    local row,point=currentStationProject(w,s)
    if row and point.course==site and row.id==site.stationProject then return true end
    -- Commissioning reuses the two exact interaction points. Only the next
    -- server-owned L3 step may select them; craft remains the ordinary port.
    local cfg=A.settlement
    if cfg.production~=true or s.stationProductionUncertain or w.system.id~=cfg.system
        or not Profile.settlementAccess(s.p) or not Profile.settlementDistrict(s.p.settlementDistrict)
        or s.world~=w or w.players[s.id]~=s or s.hp<=0 or s.mode~="space" then return false end
    local Rules=require(game.ReplicatedStorage.Perigee.StationPilotRules)
    local state=Rules.snapshot(s.p,tostring(s.id))
    local step=state and state.nextStep
    return step and step.mode=="space" and (
        step.action=="collect" and step.site=="research" and site==cfg.projects.survey.course
        or step.action=="deliver" and step.site=="engineering" and site==cfg.projects.terminal.course) or false
end
local function stationProject(w,s)
    local row,point=currentStationProject(w,s)
    if row and (s.pos-point.pos).Magnitude<=point.radius and A.protected(w.system,s.pos) then
        return row,not s.nav and s.vel.Magnitude<=A.surveySpeed
    end
end
local commissioningNames={collect="Собрать изолит",craft="Собрать комплект",deliver="Установить комплект"}
local commissioningObjective={collect="Остановитесь у исследовательского маяка",craft="Соберите комплект в доке порта",deliver="Доставьте комплект к инженерному терминалу"}
local function stationCommission(w,s,index)
    if not commissioningEnabled() or s.saving or s.stationProductionUncertain or s.claimPending and s.claimPending() then return false end
    local Pilot=productionRules();local row=Pilot.steps[index]
    local state=Pilot.snapshot(s.p,tostring(s.id))
    if not row or not state or not state.nextStep or state.nextStep.action~=row.action then return false end
    local Production=productionServer()
    local ticket,reason=Production.prepare(w,s,s.id,row.action,s.p.rev,state.revision)
    if not ticket then w:note(s,"Проверьте точку, скорость и текущий этап");return true end
    s.stationProductionTicket=ticket;s.saving=true
    local ok,result=pcall(function()
        if s.stationCommission then return s.stationCommission(ticket) end
        if s.storage=="session" then
            local candidate=Profile.read(s.p)
            local claim=Production.stage(ticket,candidate)
            if not claim then return "rejected" end
            candidate.version=math.max(candidate.version,4)
            if not Production.permits(s.p,candidate,s.id,claim) then return "rejected" end
            s.p.stationPilot=candidate.stationPilot;s.p.version=candidate.version;s.p.rev+=1;return "committed"
        end
        return "rejected"
    end)
    s.saving=nil
    if not ok or result=="pending" then s.stationProductionUncertain={revision=state.revision,hasClaim=s.claimPending and s.claimPending()==true or false}
    elseif s.stationProductionTicket==ticket then s.stationProductionTicket=nil end
    if s.world==w and w.players[s.id]==s then
        local after=Pilot.snapshot(s.p,tostring(s.id))
        if ok and result=="committed" and after and after.revision==state.revision+1 then
            w:note(s,commissioningNames[row.action].."  /  этап подтверждён")
        elseif not ok or result=="pending" then w:note(s,"Операция ожидает подтверждения  /  не повторяйте этап")
        else w:note(s,"Этап не подтверждён  /  проверьте условия") end
    end
    return true
end
local function stationInteract(w,s)
    local cfg=A.settlement
    if not cfg or not cfg.enabled or w.system.id~=cfg.system then return false end
    local row,ready=stationProject(w,s)
    if row then
        if not ready then s.stationScan=nil; w:note(s,"X   остановитесь у отметки проекта") return true end
        if row.seconds>0 and (not s.stationScan or s.stationScan.id~=row.id) then
            s.stationScan={id=row.id,started=w.time}
            w:note(s,row.title.."  /  удерживайте позицию "..row.seconds.." с")
            return true
        end
        if row.seconds>0 and w.time-s.stationScan.started<row.seconds then return true end
        s.stationScan=nil
        local msg=account(s,"settlementProject",row.level)
        if msg and w.players[s.id]==s and s.world==w then w:note(s,msg) end
        return true
    end
    if commissioningEnabled() then
        local state=productionRules().snapshot(s.p,tostring(s.id))
        local step=state and state.nextStep
        local point=step and step.mode=="space" and cfg.projects[step.action=="collect" and "survey" or "terminal"]
        if point and (s.pos-point.pos).Magnitude<=point.radius then
            if not stationCommission(w,s,state.revision+1) then w:note(s,"Этап ожидает подтверждения") end
            return true
        end
    end
    local site=A.near(s.pos,w.system)
    if site==w.system.byId.port then w:dock(s)
    elseif site and site.id==cfg.returnGate then jump(w,s,site)
    elseif site and site.arena then w:note(s,"Арена PvP  /  явное подтверждение участия")
    elseif site then w:note(s,site.name.."  /  личный участок через терминал узла")
    else w:note(s,"Нет активного проекта рядом  /  M карта") end
    return true
end
function World:interact(s)
    local p=s.p
    if s.mode=="surface" then
        if self.system.id=="rune" then scanBeacon(self,s) return end
        local d=(s.pos-A.surface-A.samples[s.sample]).Magnitude
        if d>66 then self:note(s,"Подлетите ближе к кристаллу  /  до 66 м") return end
        if self.time<s.nextScan then self:note(s,"Спектрометр перезаряжается") return end
        s.nextScan=self.time+5
        s.nav=nil
        s.sample=s.sample%#A.samples+1
        Profile.progress(p,"scan",1)
        self:note(s,"Во льду записан голос наставницы  /  H на орбиту")
        return
    end
    if Raid and Raid.isWorld(self) then
        if Raid.pickNearest(self,s) then return end
        local site=A.near(s.pos,self.system)
        if site==self.system.byId.port then self:dock(s)
        elseif site and site.id==A.raid.returnGate then jump(self,s,site)
        elseif site and site.raidStage then self:note(s,"Первый рейд  /  подтвердите участие отдельно")
        else self:note(s,"Контейнеры: F рядом  /  H к Шкале") end
        return
    end
    if stationInteract(self,s) then return end
    if eliteInteract(self,s) then return end
    if archiveInteract(self,s) then return end
    if rareInteract(self,s) then return end
    if neutralInteract(self,s) then return end
    local row=A.surveyAt(self.system,s.pos)
    if row then research(self,s,row) return end
    local site=A.near(s.pos,self.system)
    if not site then
        local contact=civilContact(self,s)
        if contact then
            p.completed[A.civilRelay.receipt]=true
            self:note(s,"Связь: "..A.civilRelay.log.."  •  L архив")
            return
        end
        local pirate=A.pirateAt(self.system,s.pos)
        self:note(s,pirate and "Пиратская зона  /  Z захват цели  •  H уход" or "Нет объектов рядом  /  M откроет карту")
        return
    end
    local id=site.id
    if id=="port" then self:dock(s)
    elseif A.settlement and site==A.settlement.entry then
        self:note(s,stationEnterReady(self,s) and "Дальний шлюз  /  подтвердите переход в интерфейсе" or "Дальний шлюз  /  остановитесь и завершите допуск")
    elseif Raid and site==A.raid.entry then
        self:note(s,Raid.entryReady(self,s) and "Угольный шлюз  /  подтвердите переход в интерфейсе" or "Угольный шлюз  /  остановитесь и завершите C10")
    elseif site.to then jump(self,s,site)
    elseif id=="amber" then
        Flight.land(s)
        self:note(s,"Янтарь  /  J к маяку → F синхронизация")
    elseif id=="echo" then
        if p.beacons<#A.beacons then self:note(s,"Не хватает сигнала  /  J к Янтарю") return end
        p.seen.echo=true
        self:note(s,p.sail and "Архив изучен" or "Наставница погасила огни ради беженцев  /  H в Ковчег")
    elseif id=="garden" then
        local count=math.min(1,s.stats.hold-A.cargo(p))
        if count<=0 then self:note(s,"Трюм заполнен") return end
        if os.time()<p.collectAt then self:note(s,"До сбора  "..(p.collectAt-os.time()).." с") return end
        Profile.loadCargo(p,"silk",count,0)
        p.collectAt=os.time()+16
        self:note(s,"Биошёлк  +"..count.." т  /  выгодная продажа в Нейре")
    elseif id=="ice" then
        Flight.land(s)
        self:note(s,"Инея  /  летите к образцу, F для сбора")
    elseif id=="belt" then
        if os.time()<p.collectAt then self:note(s,"Бур остывает  /  "..(p.collectAt-os.time()).." с") return end
        local count=math.min(3,s.stats.hold-A.cargo(p))
        if count<=0 then self:note(s,"Трюм полон  /  H к станции") return end
        p.collectAt=os.time()+12
        p.ore+=count
        Profile.progress(p,"ore",count)
        self:effect("laser",s.pos,site.pos)
        self:note(s,"Кобальт  +"..count.."  /  повтор через 12 с")
    elseif p.seen[id] then self:note(s,"Объект уже изучен")
    else
        local reward=A.discoveries[id]
        if not reward then return end
        p.credits+=reward
        p.seen[id]=true
        Profile.rep(p,id=="wreck" and "Дозор" or "Спектр",1)
        if id=="lab" then
            self:note(s,"Голос наставницы  /  ключ и +30 кр.  •  J к Вратам")
        elseif id=="jade" then
            self:note(s,"Координаты Кромки  /  +45 кр.  •  J к Арке → F")
        else self:note(s,"Спектр записан  /  +"..reward.." кр.") end
    end
end

function World:raidPending(s)
    if not Raid or not A.raid.repeatable or not Raid.isWorld(self) then return false end
    if s.saving or s.claimPending and s.claimPending() then return true end
    if self.raid and self.raid.pending then
        for _,pending in pairs(self.raid.pending) do if pending.account==s.id then return true end end
    end
    return false
end
local function scrubRaidAttack(s)
    s.pvpTarget,s.target,s.track,s.lock=nil,nil,false,0
    if s.input then s.input.fire=false end
end
function World:command(s,cmd,arg)
    if type(cmd)~="string" or s.mode=="down" or s.mode=="walk" then return end
    if tycoonEnabled() and (s.tycoonQueued or s.tycoonUncertain) then return end
    if cmd=="ship" and s.p.tycoonManualHull~=nil then self:note(s,"Сначала завершите доставку груза");return end
    if self:raidPending(s) and cmd~="home" then return end
    if s.saving and not self:raidPending(s) then return end
    if s.mode~="space" then s.pvpTarget=nil end
    -- Only market quotes use the wider numeric range. Navigation, quests,
    -- module purchases and all other commands retain the original limit.
    local limit=cmd=="repair" and 10000 or cmd=="sellGoods" and A.saleArgumentMax or (cmd=="buy" or cmd=="fill") and A.marketArgumentMax or 128
    if typeof(arg)~="number" or arg~=arg or arg%1~=0 or arg<1 or arg>limit then arg=0 end
    if cmd=="find" or cmd=="rare" or cmd=="archive" or cmd=="settlementProject" or cmd=="raidSale" then return end -- internal claims, never accept a remote receipt
    if cmd=="tycoonRent" or cmd=="tycoonRentalCancel" or cmd=="tycoonRentalRetry" then
        if tycoonEnabled() and tycoonManual().rentalEnabled() and arg==1 then
            if cmd=="tycoonRent" then runTycoon(self,s,"rent")
            elseif cmd=="tycoonRentalCancel" then runTycoon(self,s,"rentalCancel")
            elseif self.freightManager and tycoonManual().rentalOwner(self,s,s.id) then
                local c=s.p.tycoon.carriers[2]
                if c.manifest then self.freightManager.retry(s.id,c.manifest.id) end
            end
        end
        return
    end
    if cmd=="tycoonFactory" or cmd=="tycoonLoad" or cmd=="tycoonUnload" or cmd=="tycoonSell" then
        if tycoonEnabled() then
            local op=cmd=="tycoonFactory" and (arg==1 and "enable" or arg==2 and "pause") or cmd=="tycoonLoad" and arg==1 and "load" or cmd=="tycoonUnload" and arg==1 and "unload" or cmd=="tycoonSell" and arg==1 and "sell"
            if op then runTycoon(self,s,op) end
        end
        return
    end
    if cmd=="stationCommission" then
        stationCommission(self,s,arg);return
    end
    if cmd=="raidEnter" then
        if Raid and arg==1 and Raid.entryReady(self,s) then jump(self,s,A.raid.entry) end
        return
    elseif cmd=="raidArena" then
        if Raid then Raid.changeConsent(self,s,arg) end
        return
    elseif cmd=="raidPick" then
        if Raid then Raid.pick(self,s,arg) end
        return
    elseif cmd=="raidSell" then
        if Raid then Raid.sell(self,s,arg) end
        return
    end
    if Raid and Raid.isWorld(self) then
        if s.mode=="dock" then if cmd~="launch" and cmd~="repair" then return end
        elseif cmd~="use" and cmd~="home" and cmd~="nav" and cmd~="pvp" and cmd~="power" and cmd~="target" and cmd~="track" and cmd~="rocket" then return end
    end
    if cmd=="settlementEnter" then
        if arg==1 and stationEnterReady(self,s) then jump(self,s,A.settlement.entry) end
        return
    elseif cmd=="settlementArena" then
        if (arg==1 or arg==2) and stationArenaReady(self,s) then
            s.stationArenaOptIn=arg==1 and true or nil
            s.pvpTarget=nil
            self:note(s,arg==1 and "Участие в арене подтверждено" or "Участие в арене прекращено")
        end
        return
    elseif cmd=="settlementBuy" or cmd=="settlementStage" then
        if s.mode~="dock" or s.hp<=0 or s.world~=self or self.players[s.id]~=s or not Profile.settlementAccess(s.p) then return end
        local msg=account(s,cmd,arg)
        if msg and self.players[s.id]==s and s.world==self and s.mode=="dock" then self:note(s,msg) end
        return
    end
    -- Keep the new harbour out of the legacy three-market/quest assumptions.
    if A.settlement and self.system.id==A.settlement.system then
        if s.mode=="dock" then
            if cmd~="launch" and cmd~="repair" then return end
        elseif cmd~="use" and cmd~="home" and cmd~="nav" and cmd~="pvp" and cmd~="power" and cmd~="target" and cmd~="track" and cmd~="rocket" then return end
    end
    if cmd=="faction" and s.mode~="dock" then return end
    if cmd=="waypoint" then
        local site=self.system.sites[arg]
        local pilotAt=self.waypointPilotAt or {}
        if s.mode~="space" or s.hp<=0 or s.world~=self or self.players[s.id]~=s
            or A.pvpSector(self.system,s.pos) or not A.sharedWaypoint(s.p,self.system,site)
            or self.time<(self.nextWaypointAt or 0) or self.time<(s.nextWaypointAt or 0)
            or self.time<(pilotAt[s.id] or 0) then return end
        for id,due in pairs(pilotAt) do if due<=self.time then pilotAt[id]=nil end end
        self.waypointPilotAt=pilotAt
        pilotAt[s.id]=self.time+20
        s.nextWaypointAt=self.time+20
        self.nextWaypointAt=self.time+12
        self.waypoint={site=site,untilAt=self.time+8}
        self:note(s,"Метка системы  •  "..site.name.."  •  8 с")
        return
    end
    if cmd=="pvp" then
        if s.mode=="space" and A.pvpSector(self.system,s.pos) then Combat.pvpSelect(self,s) end
        return
    end
    if cmd=="speedRelay" then
        local row=A.speedRelay
        if s.mode=="dock" and self.system.id==row.system and self.players[s.id]==s and A.speedRelayReady(s.p) then
            launchPilot(s)
            s.nav=row.site
            s.speedRelay={world=self,ship=s.p.ship,started=self.time}
            self:note(s,"Скоростная связь Арки  /  "..row.seconds.." с  •  X отмена")
        end
        return
    end
    if cmd=="chronicle" then
        local p,c=s.p,A.chronicle
        local stage=A.chronicleStage(p)
        if s.world~=self or self.players[s.id]~=s or s.hp<=0 or p.system~=self.system.id
            or not A.chronicleHere(p,s.mode,s.pos,s.vel.Magnitude,s.nav) then return end
        if stage==1 and arg==1 then
            p.completed[c.accepted]=true
            self:note(s,"Поручение принято  /  Линза: сверить срок записи")
        elseif stage==2 and (arg==2 or arg==3) then
            p.completed[c.verified]=true
            self:note(s,"Подтверждено: предупреждение было временным  /  Прилив: решение")
        elseif stage==3 and (arg==4 or arg==5) then
            p.completed[arg==4 and c.amend or c.record]=true
            self:note(s,"Право на проход  /  запись сохранена в журнале K")
        end
        return
    end
    if cmd=="fieldStart" then
        local row=A.fieldContract
        if s.mode=="dock" and row.kind=="route" and A.factionState(s.p,row)=="start" then
            s.p.completed[A.fieldStart]=true
            self:note(s,"Спектр: проверка маршрутов  /  Нейра, Россыпь  •  журнал задач")
        end
        return
    end
    if cmd=="power" then
        if s.mode~="space" or self.time<(s.switchAt or 0) then return end
        s.power=(s.power or 1)%#A.power+1
        s.switchAt=self.time+8
        local power=A.power[s.power]
        self:note(s,power.name.."  /  щит • тяга • огонь  "..power.split)
        return
    end
    if cmd=="ward" or cmd=="postal" then
        local msg=account(s,cmd,arg)
        if msg then self:note(s,msg) end
        return
    elseif cmd=="postalRoute" then
        local row=Chapter.postStop(s.p)
        if not row or arg~=s.p.postal.step+1 then return end
        if s.mode=="surface" then self:note(s,"H   Взлетите на орбиту") return end
        if Chapter.here(s.p,row,s.mode,s.pos) then self:note(s,"На месте  /  K   Почта облаков") return end
        if s.mode=="dock" then launchPilot(s) end
        self:command(s,"nav",self.system.byId[Chapter.nextSite(s.p,row)].index)
        return
    elseif cmd=="wardRoute" then
        local row=Chapter.list[arg]
        if not Chapter.active(s.p,row) then return end
        s.p.chapter2.tracked=row.id
        if s.mode=="surface" then self:note(s,"H  на орбиту  /  K  курс") return end
        if Chapter.here(s.p,row,s.mode,s.pos) then self:note(s,"На месте  /  K  Палата 7") return end
        if s.mode=="dock" then launchPilot(s) end
        local site=self.system.byId[Chapter.nextSite(s.p,row)]
        self:command(s,"nav",site.index)
        return
    elseif cmd=="archiveRoute" then
        local row=A.archiveNext(s.p)
        if not row then self:note(s,"Архив маршрутов собран") return end
        if s.mode=="surface" then self:note(s,"H   сначала взлетите на орбиту") return end
        local site=A.surveyLeg(s.p,row.system,row.id)
        if not site then return end
        if s.mode=="dock" then launchPilot(s) end
        self:command(s,"nav",site.index)
        return
    elseif cmd=="expedition" then
        local goal=A.destination(s.p,s.mode)
        if not goal then self:note(s,"Экспедиция завершена") return end
        if s.mode=="surface" then
            if goal~="beacon" then self:note(s,"H для взлёта на орбиту") return end
            if s.scan then return end
            s.nav="beacon"
            s.input={}
            self:note(s,"Курс к маяку  /  "..A.beacons[s.p.beacons+1].name)
            return
        end
        if s.mode=="dock" then
            if goal=="port" then
                if s.p.sail then self:note(s,"В журнале J выберите судьбу записи")
                else self:command(s,"report") end
                return
            end
            launchPilot(s)
        end
        self:command(s,"nav",self.system.byId[goal].index)
        return
    end
    if cmd=="repair" then
        local msg=Profile.repair(s,arg)
        if msg then self:note(s,msg) end
        return
    end
    if s.mode=="dock" then
        if cmd=="use" and finishRare(self,s) then return end
        if cmd=="launch" then
            s.neutralScan=nil
            if s.rare and s.rare.stage=="scan" then s.rare=nil end
            launchPilot(s)
            self:note(s,"G выбранный курс    /    M навигация    /    H домой")
        else
            local msg=account(s,cmd,arg)
            if msg then if commissioningEnabled() then bumpProduction(s) end;Flight.reset(s) self:note(s,msg) end
        end
    elseif cmd=="use" then self:interact(s)
    elseif s.mode=="surface" then
        if cmd=="sample" and self.system.id=="nacre" then
            s.nav,s.input="sample",{}
            self:note(s,"Курс к образцу  /  X отмена")
        elseif cmd=="home" then
            Flight.leave(s)
            self:note(s,s.p.system=="rune" and "На орбите  /  J экспедиция  •  H в Ковчег" or "На орбите  /  H вернуться в Гавань")
        end
    elseif cmd=="home" or cmd=="nav" then
        local site=cmd=="home" and self.system.byId.port or self.system.courses[arg]
        if site then
            local signal=A.signalById[site.id]
            if signal and not A.available(signal,os.time()) then self:note(s,"Аномалия пока закрыта") return end
            if site.rare and A.rareOpen(s.p,self:rareNow())~=A.rareById[site.id] then self:note(s,"Радиосигнал недоступен") return end
            if site.archive and A.archiveNext(s.p)~=A.archiveById[site.id] then self:note(s,"Сначала предыдущая архивная запись") return end
            if site.boss and (not A.bossEligible(s.p) or s.p.completed[A.bossChallenge.receipt]) then self:note(s,"Элита: допуск от 250 защиты; одно прохождение") return end
            if site.stationProject and not stationCourseReady(self,s,site) then self:note(s,"Проект станции недоступен") return end
            s.nav,s.track=site.id,false
            s.pvpTarget=nil
            s.input={}
            self:note(s,"Автопилот  /  "..site.name.."  •  X отмена")
        end
    elseif cmd=="target" then Combat.select(self,s)
    elseif cmd=="track" then
        s.pvpTarget=nil
        if s.target then s.track=not s.track s.nav=nil else Combat.select(self,s) end
    elseif cmd=="rocket" and not s.pvpTarget then Combat.missile(self,s)
    end
end

-- One bounded wave per visit. Empty slots are not contacts or colliders.
-- A kill clears a slot until every player leaves and its cooldown expires.
local function patrolSlot(w,i,e,dt,counts,cap,extraId)
    local zone=A.patrols[e.spec.zone]
    if zone.system~=w.system.id then return end
    local challenger
    if e.spec.boss then
        challenger=w.bossOwner
        if challenger and (w.players[challenger.id]~=challenger or challenger.mode~="space" or challenger.hp<=0
            or A.protected(w.system,challenger.pos) or (challenger.pos-zone.pos).Magnitude>zone.r) then
            w.bossOwner=nil
            if w.players[challenger.id]==challenger and challenger.mode=="space" then w:note(challenger,"Испытание отменено  /  Арбитр уходит") end
            challenger=nil
            e.respawn=w.time+45
        end
        if e.crashed then challenger=nil w.bossOwner=nil e.crashed=nil e.respawn=w.time+45 end
        if not challenger then
            if e.hp<=0 then e.engaged=false return end
            e.leaving=true
        end
    end
    local trigger,seen=false,false
    for _,s in pairs(w.players) do
        if s.mode~="space" then continue end
        local d=(s.pos-zone.pos).Magnitude
        local range=zone.optional and zone.r+1400 or i<=3 and zone.r+1950 or zone.r
        if d<=range and not A.protected(w.system,s.pos) then trigger=true end
        if d<zone.r+2450 or (e.hp>0 and (s.pos-e.pos).Magnitude<3200) then seen=true end
    end
    if e.spec.boss then
        trigger=challenger~=nil
        if e.hp<=0 and trigger then
            local active=0
            for _,other in ipairs(w.enemies) do
                if other.hp>0 and A.patrols[other.spec.zone].optional then active+=1 end
            end
            trigger=active<cap
        end
    elseif i==2 then
        local first=w.enemies[1]
        trigger=trigger and first.cleared and w.time>=(first.defeatedAt or 0)+8
    elseif i==5 then
        trigger=trigger and A.available(A.signals[4],os.time()) and w.time<(w.guardUntil or 0)
    elseif zone.optional then
        if e.spec.reserve then
            local wanted=e.spec.reserve<=(counts[e.spec.zone] or 0) or i==extraId
            trigger=trigger and wanted
            -- A reserve retires visibly when the crowd shrinks; it cannot be
            -- farmed by toggling demand while the encounter is still seen.
            if not wanted and e.hp>0 then e.leaving=true end
        end
        local leader=w.enemies[e.spec.leader]
        -- Reinforcements follow the leader's approach, not the player's kill.
        if e.spec.delay>0 then trigger=trigger and leader.startedAt~=nil and w.time>=leader.startedAt+e.spec.delay end
        if e.hp<=0 and trigger then
            local active=0
            for _,other in ipairs(w.enemies) do
                if other.hp>0 and A.patrols[other.spec.zone].optional then active+=1 end
            end
            trigger=active<cap
        end
    end
    if e.crashed then
        if not zone.optional then e.engaged=false end
        e.crashed=nil
    end
    if not seen then
        e.emptySince=e.emptySince or w.time
        if w.time-e.emptySince>=12 and (e.hp>0 or e.engaged) then
            w.enemies[i]={id=i,spec=e.spec,hp=0,pos=e.spec.home,respawn=e.respawn or 0}
        end
        return
    end
    e.emptySince=nil
    if e.hp<=0 then
        if e.capacityRetire then
            e.capacityRetire=nil;e.engaged=false;e.leaving=nil
            e.respawn=math.max(e.respawn or 0,w.time+12)
        end
        if not trigger or e.engaged or w.time<(e.respawn or 0) then return end
        local nextShip=Combat.spawn(i,w.time)
        if Collisions.inbound(w,nextShip) and (i~=extraId or extraInboundSafe(w,nextShip)) then
            nextShip.engaged=true
            nextShip.startedAt=e.startedAt or w.time
            w.enemies[i]=nextShip
            if i==extraId and w.extraEncounter then
                w.extraEncounter.spawned=true
                extraNote(w,zone,"РАДИО: подкрепление вошло в сектор / выход по прежнему свободен")
            end
        else
            e.respawn=w.time+1
        end
        return
    end
    if (i==4 and w.time>=e.ready+21) or (i==5 and not A.available(A.signals[4],os.time())) then
        e.leaving=true
    end
    if e.leaving then
        local from=e.pos
        e.state="Отход"
        e.dir=Vector3.yAxis
        e.vel=e.vel:Lerp(e.dir*320,1-math.exp(-dt*2))
        e.pos+=e.vel*dt
        Collisions.move(w,e,from)
        if (e.pos-zone.pos).Magnitude>3500 then
            local visible=false
            for _,s in pairs(w.players) do
                if s.mode=="space" and (s.pos-e.pos).Magnitude<3100 then visible=true end
            end
            if not visible then e.hp=0 end
        end
        return
    end
    local from=e.pos
    Combat.patrol(w,e,dt)
    Collisions.move(w,e,from)
end

local function speedRelayActive(w,s)
    local run,row=s.speedRelay,A.speedRelay
    return run and run.world==w and run.ship==s.p.ship and w.players[s.id]==s
        and s.mode=="space" and s.hp>0 and w.system.id==row.system and s.p.system==row.system
        and s.nav==row.site and not s.p.completed[row.receipt]
end

function World:step(dt)
    self.time+=dt
    if self.freightManager then
        self.freightManager.step(dt)
        self.escortManager.update({outlands=self.freightManager.contacts("outlands"),nacre=self.freightManager.contacts("nacre")},math.min(dt,.2))
    end
    for _,s in pairs(self.players) do
        if s.mode=="walk" then continue end -- parked ship and dock-only factory/rental work paused
        tickTycoon(self,s,dt)
        tickRental(self,s)
        if s.stationProductionUncertain then
            local state=productionRules().snapshot(s.p,tostring(s.id))
            if state and state.revision>s.stationProductionUncertain.revision or s.stationProductionUncertain.hasClaim and s.claimPending and not s.claimPending() then
                s.stationProductionUncertain=nil;s.stationProductionTicket=nil
            end
        end
        if s.stationProductionTicket and not productionServer().recheck(s.stationProductionTicket) then bumpProduction(s) end
        if self:raidPending(s) then scrubRaidAttack(s) end
        if s.stationScan then
            local row,ready=stationProject(self,s)
            if not row or not ready or row.id~=s.stationScan.id then s.stationScan=nil end
        end
        if s.neutralScan and not validNeutralScan(self,s,A.neutralAt(s.p,s.mode,s.pos)) then s.neutralScan=nil end
        salvageConfirmed(self,s)
        if s.speedRelay and not speedRelayActive(self,s) then
            s.speedRelay=nil
            if s.mode=="space" then self:note(s,"Испытание отменено / полёт продолжается") end
        end
        if s.mode~="space" then s.pvpTarget=nil end
        if s.mode=="down" then
            s.rare,s.archiveScan,s.neutralScan=nil,nil,nil
            s.stationArenaOptIn,s.stationScan=nil,nil
            if Raid and Raid.isWorld(self) then Raid.down(self,s) end
            if self.time>=s.recover then self:dock(s) end
        elseif s.mode~="dock" then
            s.rescuedOre=s.p.ore
            local destination=s.nav and self.system.byId[s.nav]
            if destination and destination.stationProject and not stationCourseReady(self,s,destination) then s.nav=nil; destination=nil; self:note(s,"Проект станции недоступен") end
            if destination and destination.rare and A.rareOpen(s.p,self:rareNow())~=A.rareById[destination.id] then
                s.nav=nil
                self:note(s,"Радиосигнал погас  /  H безопасный порт")
            end
            if s.mode=="space" and self.time>=(s.radioCheckAt or 0) then
                s.radioCheckAt=self.time+2
                local now=self:rareNow()
                local row=A.rareOpen(s.p,now)
                if row and not s.rare and not s.research and A.protected(self.system,s.pos) then
                    local key=row.id..":"..math.floor((now-row.offset)/900)
                    if s.radioSeen~=key then
                        s.radioSeen=key
                        self:note(s,"РАДИО  /  "..row.name.."  •  курс в M")
                    end
                end
            end
            local from=s.pos
            local result=Flight.step(s,dt,self.time,self.enemies)
            result=Collisions.move(self,s,from) or result
            local relayNote
            local run,row=s.speedRelay,A.speedRelay
            -- The active route was validated before Flight.step clears nav
            -- on arrival. Only an authoritative arrival can earn the title.
            if run then
                local elapsed=self.time-run.started
                local arrived=result=="arrival" and s.mode=="space" and s.hp>0
                    and A.near(s.pos,self.system)==self.system.byId[row.site] and A.protected(self.system,s.pos)
                if arrived or elapsed>row.seconds or not speedRelayActive(self,s) then
                    s.speedRelay=nil
                    if arrived and elapsed<=row.seconds and not s.p.completed[row.receipt] then
                        s.p.completed[row.receipt]=true
                        relayNote=row.title.."  /  запись в журнале"
                    elseif elapsed>row.seconds then
                        relayNote="Время вышло  /  обычный курс сохранён"
                    else
                        relayNote="Испытание отменено / полёт продолжается"
                    end
                end
            end
            if s.archiveScan and not validArchiveScan(self,s,A.archiveTrail[s.archiveScan.index]) then
                s.archiveScan=nil
                if s.mode=="space" then self:note(s,"Архивная расшифровка прервана") end
            end
            if s.neutralScan and not validNeutralScan(self,s,A.neutralAt(s.p,s.mode,s.pos)) then
                s.neutralScan=nil
                if s.mode=="space" then self:note(s,"Наблюдение прервано") end
            end
            if s.rare and s.rare.stage=="scan" and not validRareScan(self,s,A.rareEvents[s.rare.index]) then
                s.rare=nil
                if s.mode=="space" then self:note(s,"Связь с радиосигналом прервана") end
            end
            if s.research and not scanning(self,s,s.research) then
                s.research=nil
                if s.mode=="space" then self:note(s,"Исследование прервано") end
            end
            if s.mode=="down" then continue end
            if s.scan and s.mode=="surface" then scanBeacon(self,s) end
            if result=="dock" then self:dock(s)
            elseif result=="arrival" then
                local site=A.near(s.pos,self.system)
                local rare=A.rareOpen(s.p,self:rareNow())
                if site==A.byId.rift then
                    Combat.select(self,s)
                    self:note(s,s.target and "Цель захвачена  /  держите ЛКМ или B для огня" or
                        (self.enemies[1].cleared and self.enemies[2].cleared) and "Патруль уничтожен  /  H домой" or "Патруль на подходе  /  Z при сближении")
                elseif A.bossAt(s.p,s.mode,s.pos) then
                    self:note(s,"Арбитр P4  /  F добровольное испытание  •  H уход")
                elseif A.archiveAt(s.p,s.mode,s.pos) then
                    self:note(s,"Архивная метка  /  F расшифровать")
                elseif rare and (s.pos-rare.pos).Magnitude<=rare.radius then
                    self:note(s,"Радиосигнал  /  F исследовать  •  H уход")
                elseif A.pirateAt(self.system,s.pos) then
                    self:note(s,"Пиратский сектор  /  Z захват цели  •  H уход")
                else
                    self:note(s,"На месте  /  F взаимодействие")
                end
            end
            if relayNote and s.mode=="space" then self:note(s,relayNote) end
            -- Fire after every pilot has moved; eligibility is evaluated at
            -- the same authoritative frame, including a target crossing a boundary.
        end
    end
    for _,s in pairs(self.players) do
        if s.mode=="space" then
            if self:raidPending(s) then
                scrubRaidAttack(s)
            else Combat.fire(self,s) end
        end
    end
    Combat.ordnance(self,dt)
    extraUpdate(self)
    local counts,cap,extraId=encounterDemand(self)
    for i,e in ipairs(self.enemies) do if not e.spec.raid then patrolSlot(self,i,e,dt,counts,cap,extraId) end end
    if Raid and Raid.isWorld(self) then Raid.step(self,dt); Combat.raidDefense(self) end
    Collisions.traffic(self)
    Collisions.ships(self)
    for _,s in pairs(self.players) do
        if s.mode=="down" then
            s.rare,s.archiveScan,s.neutralScan=nil,nil,nil
            if Raid and Raid.isWorld(self) then Raid.down(self,s) end
            Flight.loss(s)
        elseif s.mode=="space" and not s.nav and s.vel.Magnitude<=A.surveySpeed then
            local site=A.near(s.pos,self.system)
            if site and site.landmark and not s.p.visits[site.id] then
                s.p.visits[site.id]=true
                local n,total=A.surveyProgress(s.p)
                self:note(s,site.name.."  •  Атлас "..n.."/"..total.."   /   L  Запись     F  Действие")
            end
            local field=A.fieldNext(s.p)
            if field and field.system==self.system.id and site and site.id==field.id and A.protected(self.system,s.pos) then
                s.p.completed[A.fieldKey(field)]=true
                self:note(s,field.note.."  •  "..A.fieldProgress(s.p).."/3")
            end
        end
    end
end

function World:raidDisconnect(s)
    if Raid and self.players[s.id]==s and Raid.isWorld(self) then Raid.leave(self,s) end
end
function World:raidFlushDeparture(s)
    if Raid and Raid.isWorld(self) then Raid.flushDeparture(self,s) end
end
function World:contacts()
    local list={}
    local network=rawget(self,"network") -- standalone World.new has no network table
    local out=network and A.settlement and network[A.settlement.system]
    if out and out.freightManager then
        local parents={}
        for _,contact in ipairs(out.freightManager.contacts(self.system.id)) do
            parents[contact.id]=true
            table.insert(list,{id=contact.id,name="Фрахт",ship=contact.hull,hull=contact.hull,pos=contact.pos,dir=contact.dir,vel=contact.vel,mode="space",freight=true,rental=true,visualOnly=true})
        end
        for _,contact in ipairs(out.escortManager.contacts(self.system.id)) do
            if parents[contact.parentId] then table.insert(list,contact) end
        end
    end
    for _,b in ipairs(self.haulers) do
        table.insert(list,{id=b.id,name=b.name,pos=b.pos,dir=b.dir,ship=4,courier=true,service=b.service,mode="space"})
    end
    for i,e in ipairs(self.enemies) do
        if e.hp>0 then
            table.insert(list,{id=i,name=e.spec.name,hull=e.spec.hull,variant=e.spec.variant,raid=e.spec.raid,boss=e.spec.boss,bossPhase=e.bossPhase,pos=e.pos,dir=e.dir,hp=e.hp,armor=e.armor,shield=e.shield,state=e.state})
        end
    end
    for id,s in pairs(self.players) do
        if s.mode=="space" or s.mode=="surface" then
            table.insert(list,{id="p"..id,name=s.name,pos=s.pos,dir=s.dir,ship=s.p.ship,fit=A.loadout(s.p),mode=s.mode,
                pvp=s.mode=="space" and A.pvpSector(self.system,s.pos)~=nil and
                    (not A.settlement or self.system.id~=A.settlement.system or s.stationArenaOptIn==true) and
                    (not Raid or not Raid.isWorld(self) or Raid.canContest(self,s)),state="Игрок",
                hp=s.hp,armor=s.armor,shield=s.shield})
        end
    end
    return list
end

function World:snapshot(s)
    local snap={}
    for _,k in ipairs({"pos","dir","bank","mode","hp","armor","shield","energy","ammo","target","track","lock",
        "nav","sample","message","seq","storage"}) do snap[k]=s[k] end
    if s.mode=="space" then
        snap.zone,snap.danger,snap.risk,snap.etaRisk=A.warning(s.p,s.pos,s.vel,os.time())
        local event=self.extraEncounter
        if event and extraEligible(self,s) and (s.pos-A.patrols[event.zone].pos).Magnitude<=A.patrols[event.zone].r then
            snap.extraEncounter={kind=event.kind,zone=A.patrols[event.zone].id,active=event.spawned==true,
                warning=math.max(0,math.ceil(event.readyAt-self.time))}
        end
        snap.safe=A.protected(self.system,s.pos)
        local civic=civilContact(self,s)
        if civic then snap.civilRelay=civic.name end
        local pocket=A.pvpSector(self.system,s.pos)
        snap.pvp=pocket and pocket.name or nil
        local waypoint=self.waypoint
        if not pocket and s.hp>0 and s.world==self and self.players[s.id]==s and waypoint and self.time<waypoint.untilAt
            and A.sharedWaypoint(s.p,self.system,waypoint.site) then
            snap.waypointSite=waypoint.site.id
            snap.waypointSeconds=math.ceil(waypoint.untilAt-self.time)
        end
        local other=s.pvpTarget
        if Combat.pvpPair(self,s,other) and (other.pos-s.pos).Magnitude<=A.pvpReach then snap.pvpTarget="p"..other.id end
        if self.bossOwner==s then
            local elite=self.enemies[A.bossChallenge.id]
            snap.elitePhase,snap.eliteTimer=Combat.elitePhase(elite,self.time)
            if elite.hp<=0 or elite.inbound then snap.elitePhase="inbound" end
            snap.eliteDistance=(s.pos-elite.pos).Magnitude
        end
        if not snap.safe then
            for _,e in ipairs(self.enemies) do
                if e.hp>0 and e.specialTarget==s.id and e.specialUntil then
                    local left=math.max(0,e.specialUntil-self.time)
                    snap.rocketAlert=math.min(snap.rocketAlert or left,left)
                end
            end
        end
    end
    if s.mode=="space" or s.mode=="dock" then
        local event,left=A.rareOpen(s.p,self:rareNow())
        local state=s.rare
        if state and state.stage=="return" then
            snap.rareEvent,snap.rareStage=state.index,"return"
        elseif event then
            snap.rareEvent,snap.rareSeconds=event.index,left
            if state and state.index==event.index and state.stage=="scan" then
                snap.rareStage="scan"
                snap.rareProgress=math.clamp((self.time-state.started)/A.duration(s.p,event),0,1)
            end
        end
    end
    if s.archiveScan then
        local row=A.archiveTrail[s.archiveScan.index]
        if validArchiveScan(self,s,row) then snap.archiveProgress=math.clamp((self.time-s.archiveScan.started)/row.seconds,0,1) end
    end
    if s.neutralScan then
        local row=A.neutralAt(s.p,s.mode,s.pos)
        if row and s.neutralScan.id==row.id and validNeutralScan(self,s,row) then
            snap.neutralProgress=math.clamp((self.time-s.neutralScan.started)/row.seconds,0,1)
        end
    end
    if speedRelayActive(self,s) then
        snap.speedRelayLeft=math.max(0,A.speedRelay.seconds-(self.time-s.speedRelay.started))
    end
    if Raid then
        snap.raidRepeatable=A.raid.repeatable==true
        snap.raidAvailable=A.raidAccess(s.p)==true
        snap.raidPortal=Raid.entryNear(self,s)==true
        snap.raidEnterReady=Raid.entryReady(self,s)==true and not s.saving and not (s.claimPending and s.claimPending())
        snap.raid=Raid.snapshot(self,s)
    end
    local cfg=A.settlement
    if cfg and cfg.enabled then
        local Rules=require(game.ReplicatedStorage.Perigee.SettlementRules)
        snap.station=Rules.snapshot(s.p)
        snap.station.district=s.p.settlementDistrict
        if tycoonEnabled() then snap.station.tycoon=tycoonManual().snapshot(self,s) end
        if cfg.production then
            local state=productionRules().snapshot(s.p,tostring(s.id))
            if state then
                local step=state.nextStep
                local pending=s.saving==true or s.stationProductionUncertain~=nil or s.claimPending and s.claimPending()==true or false
                snap.station.production={revision=state.revision,isolite=state.isolite,kit=state.kit,installed=state.installed,nextStep=step,
                    pending=pending,canAct=not pending and step~=nil and productionServer().ready(self,s,s.id,step.action) or false,
                    activeTask=step and {id=step.receipt,title=commissioningNames[step.action],objective=commissioningObjective[step.action],site=step.site} or nil}
            end
        end
        if snap.station.level and snap.station.level>0 and not Profile.settlementDistrict(s.p.settlementDistrict) then
            snap.station.valid,snap.station.canPurchase,snap.station.canProject=false,false,false
            snap.station.purchaseReason,snap.station.projectReason="invalid_progress","invalid_progress"
        end
        local pending=s.saving==true or s.claimPending and s.claimPending()
        snap.stationPending=pending==true
        if pending then
            snap.station.canPurchase,snap.station.canProject=false,false
            snap.station.purchaseReason,snap.station.projectReason="pending","pending"
        end
        snap.stationAvailable=A.settlementAccess(s.p)==true
        snap.stationPortal=self.system.id=="nacre" and s.mode=="space" and (s.pos-cfg.entry.pos).Magnitude<=cfg.entry.radius
        snap.stationEnterReady=not snap.stationPending and stationEnterReady(self,s)==true
        snap.stationArenaOptIn=s.stationArenaOptIn==true
        snap.stationArenaCanJoin=not snap.stationPending and stationArenaReady(self,s)==true and not snap.stationArenaOptIn
        snap.stationArenaCanLeave=not snap.stationPending and stationArenaReady(self,s)==true and snap.stationArenaOptIn
        if s.stationScan then
            local row,ready=stationProject(self,s)
            if row and ready and row.id==s.stationScan.id and row.seconds>0 then
                snap.stationProject=row.id
                snap.stationProgress=math.clamp((self.time-s.stationScan.started)/row.seconds,0,1)
            end
        end
    end
    snap.fit=A.loadout(s.p)
    snap.now=os.time()
    snap.power=s.power or 1
    snap.switchIn=math.max(0,math.ceil((s.switchAt or 0)-self.time))
    if s.research then snap.research=math.clamp((self.time-s.started)/A.duration(s.p,s.research),0,1) end
    snap.vel=s.vel
    snap.speed=s.vel.Magnitude
    snap.boostActive=s.mode=="space" and s.boostActive==true
    if s.mode=="space" then
        if s.nav then snap.drive=s.drive end
        snap.cooling=s.cooling==true
    end
    snap.recoverIn=s.recover and math.clamp(math.ceil(s.recover-self.time),0,4) or nil
    snap.scan=s.scan and math.clamp((self.time-s.scan)/A.scanSeconds,0,1) or nil
    snap.reload=math.max(0,s.rocket-self.time)
    snap.mine=math.max(0,s.p.collectAt-os.time())
    snap.p=s.p
    return snap
end
return World
