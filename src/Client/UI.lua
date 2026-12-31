local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Chapter=require(game.ReplicatedStorage.Perigee.Chapter)
local UpgradeTree=require(game.ReplicatedStorage.Perigee.UpgradeTree)
local SettlementRules=require(game.ReplicatedStorage.Perigee.SettlementRules)
local Players=game:GetService("Players")
local textChat=game:GetService("TextChatService")
local guiService=game:GetService("GuiService")
local rgb=Color3.fromRGB
local off=UDim2.fromOffset
local white=rgb(234,244,253)
local steel=rgb(153,177,200)
local ice=rgb(94,235,238)
local amber=rgb(255,185,101)
local red=rgb(255,104,101)
local ink=rgb(7,15,28)
local shade=rgb(16,31,49)
local edge=rgb(43,65,84)
local blue=rgb(108,158,255)
local center=Enum.TextXAlignment.Center
local right=Enum.TextXAlignment.Right
local bold=Enum.Font.GothamBold
local normal=Enum.Font.GothamMedium
local mono=Enum.Font.RobotoMono
local UI={}
local Fx=require(script.Parent:WaitForChild("Fx"))
local UpgradeIcons=require(script.Parent:WaitForChild("UpgradeIcons"))
local root,scale,dock,flight,overlay,send,menu,hud,notices
local walkUI={tabs={},manage=false}
local page=1
local shipyardChoice,shipyardFit
local advancedFactions=false
-- Local learning checklist, never a gameplay gate or a persisted quest.
local learned={flight=false,course=false,returned=false}
local firstTips=true
-- Local, optional guidance; no progress, reward or command changes.
local function firstFlightEligible(p)
    if not firstTips or p.system~="nacre" or p.ship~=1 or p.job~=A.jobIndex.ore or p.kills>0 or p.seen.lab then return false end
    for _,job in ipairs(A.jobs) do if p.completed[job.id] then return false end end
    for _,level in pairs(p.level) do if level>0 then return false end end
    return true
end
local pinnedJob
local function pinKey(row)
    return row.site and A.archiveKey(row) or A.factionKey(row)
end
local function togglePin(row)
    local key=pinKey(row)
    if pinnedJob==key then pinnedJob=nil else pinnedJob=key end
end
local function pinTitle(row,i)
    return (pinnedJob==pinKey(row) and "Снять " or "Закрепить ")..i
end
local function pinInfo(p,snap)
    if not pinnedJob then return end
    if p.completed[pinnedJob] then pinnedJob=nil return end
    for _,row in ipairs(A.factionContracts) do
        if pinnedJob==A.factionKey(row) then
            local progress=A.factionProgress(p,row).."/"..row.goal
            local state=A.factionState(p,row)
            local target=A.systems[row.port].byId.port.name
            if row.kind=="route" and (state=="goal" or state=="start") then
                return row.title,progress.."  •  "..A.fieldHint(p)
            end
            local extra=state=="rep" and ("Реп. "..p.rep[row.faction].."/"..row.rep) or state=="prereq" and "Пред. поручение" or state=="ready" and "Сдать" or state=="port" and "Сдать" or "Цель"
            return row.title,progress.."  •  "..extra.."  •  "..target
        end
    end
    for _,row in ipairs(A.archiveTrail) do
        if pinnedJob==A.archiveKey(row) then
            local nextRow=A.archiveNext(p)
            local scan=nextRow==row and A.archiveAt(p,snap.mode,snap.pos) and snap.archiveProgress
            local progress=scan and (math.floor(scan*100).."%  •  "..(scan>=1 and "F сохранить" or "Сканирование")) or nextRow==row and "0/1  •  Поиск" or "0/1  •  Пред. запись"
            return row.name,progress.."  •  "..A.systems[row.system].name
        end
    end
    pinnedJob=nil
end
local system
local following=false
local selected=2
local suggestedCourse
local signalsOpen=false
local markers,dots,bars={},{},{}
local dotRoles={}
local lastMode,lastSeq,toastUntil,lastView
local lastMarketQuote,lastStarterChoice
local mapOpen,wardOpen=false,false
local upgradeOpen=false
local postOpen=false
local chronicleOpen=false
local guideRegion,refreshMap
local neutralTracking=false
local archive,chosen
local snap
local lastRaidDockKey
local function raidEnabled(s)
    return A.raid and A.raid.enabled and s~=nil
end
local function inRaid(s)
    return raidEnabled(s) and s.p.system==A.raid.system and s.raid~=nil
end
-- V2 changes admission allowance, not the cargo banking deadline.
local function repeatRaid(s)
    if not raidEnabled(s) then return false end
    if s.raid then return s.raid.repeatable==true end
    return s.raidRepeatable==true or A.raid.repeatable==true
end
local function raidFrozen(q)
    return q.clockBlocked==true or q.status=="frozen" or q.pendingReason=="frozen"
end
local function raidCanSell(q)
    if q.pending or raidFrozen(q) or not (q.held and q.held[1]) then return false end
    if q.repeatable==true then return q.canSell==true end
    return q.sold<q.cap
end
local function raidWait(q)
    if q.clockBlocked then return "Сохранение недоступно: сверка времени" end
    if raidFrozen(q) then return "Груз заблокирован: сверка сохранения" end
    if q.pendingReason=="reserve" then return "Подтверждение сбора • подождите" end
    if q.pendingReason=="release" then return "Подтверждение выхода • подождите" end
    if q.pendingReason=="orphan" then return "Сверка прежнего груза • подождите" end
    return "Подтверждение продажи • подождите"
end
local function raidAvailability(q)
    if raidFrozen(q) then return "Рейд: сверка сохранения" end
    if q.ledgerFull then return "Сбор временно недоступен" end
    if q.status=="disabled" then return "Рейд недоступен" end
    if q.status=="cooldown" or q.status=="closed" then return "Следующий рейд пока закрыт" end
    if q.status=="waiting" then return "Рейд: ожидается крейсер" end
    if q.admissionOpen==false then return "Сбор закрыт • возврат в Шкалу" end
    if q.status=="convoy" then return "Рейд: крейсер" end
    if q.status=="cargo" then return "Рейд: груз доступен" end
    return "Рейд"
end
local function raidDockKey(s)
    if not inRaid(s) then return nil end
    local q=s.raid
    local key=tostring(q.pending)..":"..tostring(q.optIn)..":"..tostring(q.sold)..":"..table.concat(q.held or {},",")
    if q.repeatable==true then
        key..=":"..tostring(q.remaining)..":"..tostring(q.reserved)..":"..tostring(q.status)..":"..tostring(q.pendingReason)..":"..tostring(q.canSell)..":"..tostring(q.admissionOpen)..":"..tostring(q.arenaCanLeave)..":"..tostring(q.blueprint)..":"..tostring(q.clockBlocked)..":"..tostring(q.ledgerFull)
    end
    return key
end
local function closestRaidLoot(s)
    if not inRaid(s) or s.mode~="space" or s.nav or not s.raid.optIn or s.raid.pending then return end
    if s.raid.repeatable==true then
        if raidFrozen(s.raid) or s.raid.ledgerFull or not s.raid.canPick or s.raid.admissionOpen~=true then return end
    elseif #(s.raid.held or {})>0 then return end
    local best,d
    for _,m in ipairs(s.raid.markers or {}) do
        local dist=(m.pos-s.pos).Magnitude
        if not d or dist<d then best,d=m,dist end
    end
    return best,d
end
local stationChoice,lastStationPending,lastProductionKey
local function settlementEnabled(s)
    return A.settlement and A.settlement.enabled and s and s.station~=nil
end
local function inOutlands(s)
    return settlementEnabled(s) and s.p.system==A.settlement.system
end
-- The dock button and keyboard entry use only the server snapshot grant.
-- A stale button rechecks the current snapshot before sending anything.
function walkUI.canEnter(s)
    local q=A.settlement and A.settlement.walk==true and s and s.station and s.station.walk
    return (q and q.canEnter==true and (s.mode=="space" or (s.mode=="dock" and inOutlands(s))))==true
end
function UI.enterStationWalk()
    if mapOpen or wardOpen or upgradeOpen or not walkUI.canEnter(snap) then return false end
    send("stationWalkEnter",1)
    return true
end
-- Factory controls display the authoritative status, never the persisted
-- owner ledger or a locally estimated payout. One small state table.
local tycoonUI={}
function tycoonUI.state(s)
    return settlementEnabled(s) and A.settlement.tycoon==true and s.station.tycoon or nil
end
function tycoonUI.rental(s)
    local q=tycoonUI.state(s)
    local r=q and q.rental
    if A.settlement.tycoonRental==true and A.settlement.rentalEscortsReady==true and r and r.enabled==true then return r end
end
function tycoonUI.rentalAvailable(s)
    local r=tycoonUI.rental(s)
    return r and (inOutlands(s) or (r.active==true and not inRaid(s)))
end
function tycoonUI.rentalCommand(flag,cmd,fee)
    local q=tycoonUI.state(snap)
    local r=tycoonUI.rental(snap)
    if not (snap and snap.mode=="dock" and inOutlands(snap) and q and r and not q.pending
        and not r.pending and not snap.stationPending and r[flag]==true and (fee==nil or r.fee==fee)) then return end
    if cmd=="tycoonRent" and not r.active and q.stock>0 and snap.p.credits>=r.fee and (r.includedEscorts or 0)>0
        or cmd=="tycoonRentalCancel" and r.active and r.phase=="reserved"
        or cmd=="tycoonRentalRetry" and r.active and r.status=="failed" then send(cmd,1) end
end
function tycoonUI.key(s)
    local q=tycoonUI.state(s)
    if not q then return end
    local r=tycoonUI.rental(s)
    local rentalKey=r and table.concat({tostring(r.active),tostring(r.phase),tostring(r.checkpoint),tostring(r.status),
        tostring(r.pending),tostring(r.fee),tostring(r.includedEscorts),tostring(r.canRent),tostring(r.canCancel),tostring(r.canRetry)},":") or ""
    return table.concat({tostring(q.active),tostring(q.enabled),tostring(q.stock),tostring(q.capacity),
        tostring(math.floor((q.work or 0)*100)),tostring(q.pending),tostring(q.manualPhase),tostring(q.manualHull),
        tostring(q.canEnable),tostring(q.canPause),tostring(q.canLoad),tostring(q.canUnload),
        tostring(q.canSell),tostring(q.redoRoute),tostring(s.stationPending),tostring(s.p.credits),rentalKey},":")
end
function tycoonUI.available(s)
    return tycoonUI.state(s) and (inOutlands(s) or s.p.system=="nacre")
end
function tycoonUI.destination(s)
    local q=tycoonUI.state(s)
    if not q or q.manualPhase=="empty" then return end
    local sys=A.systems[s.p.system]
    if inOutlands(s) then
        if q.redoRoute and s.mode=="space" then return sys.byId.port end
        return sys.byId[A.settlement.returnGate]
    elseif s.p.system=="nacre" then
        if q.redoRoute or q.manualPhase=="reserved" then return sys.byId.settlementGate end
        return sys.byId.port
    end
end
function tycoonUI.command(flag,cmd,arg)
    local q=tycoonUI.state(snap)
    if snap and snap.mode=="dock" and q and not q.pending and not snap.stationPending and q[flag]==true
        and ((cmd=="tycoonSell" and snap.p.system=="nacre" and q.manualPhase=="arrived") or (cmd~="tycoonSell" and inOutlands(snap))) then
        send(cmd,arg)
    end
end
-- Commissioning is one acknowledged sequence, not repeatable production.
local function productionState(s)
    if not inOutlands(s) or A.settlement.production~=true then return end
    return s.station.production
end
local function productionKey(s)
    local q=productionState(s)
    if not q then return nil end
    return tostring(q.revision)..":"..tostring(q.pending)..":"..tostring(q.canAct)..":"..tostring(q.installed)..":"..tostring(q.nextStep and q.nextStep.action)
end
local function productionPoint(s)
    local q=productionState(s)
    local action=q and q.nextStep and q.nextStep.action
    local step=q and q.nextStep
    if q and not q.installed and step and step.mode=="space" then
        if action=="collect" and step.site=="research" then return A.settlement.projects.survey
        elseif action=="deliver" and step.site=="engineering" then return A.settlement.projects.terminal end
    end
end
local function productionPending(s,q)
    return s.stationPending==true or q.pending==true
end
-- This is the server-authorized exact project target, not a district centre.
local function activeStationCourse(s)
    if not inOutlands(s) or s.mode~="space" or s.stationPending then return end
    if s.station.canProject then
        local project=A.settlement.projects[s.station.projectId]
        return project and project.course
    end
    local q=productionState(s)
    local point=q and not productionPending(s,q) and productionPoint(s)
    return point and point.course
end
local function stationCourseTitle(s,course)
    local q=productionState(s)
    local point=productionPoint(s)
    if point and point.course==course and q and q.activeTask then return q.activeTask.title end
    return course.name
end
local function arenaEnabled(s)
    return inOutlands(s) and A.settlement.arena.enabled
end
local stationReasons={
    missing_lab="Изучите Линзу",missing_jade="Изучите Нефрит",missing_expedition="Завершите экспедицию",
    missing_c03="Завершите C03",project_required="Сначала завершите проект",insufficient_credits="Недостаточно средств",
    not_next_level="Недоступный этап",invalid_progress="Проверьте состояние станции",complete="Все этапы завершены",
    invalid_credits="Баланс недоступен",not_current_project="Другой этап проекта",already_complete="Проект завершён",no_project="Нет проекта",
}
local function stationReason(key)
    return stationReasons[key] or "Действие пока недоступно"
end
local menuScale,mapPanel,mapScale,menuScroll,mapScroll
local lastDockScrollPage
local object,mouseMode,lastNav
-- Local, non-interactive civilian radio on two charted protected legs.
-- No contact, mission, command, sound, persistence or player information.
local radioRoutes={thalas={target="arch",text="Артель: Арка свободна"},rune={target="echo",text="Спектр: архивный канал свободен"}}
local radioLeg,radioUntil,radioNext=nil,nil,0
local function transitRadio(s)
    local sys=A.systems[s.p.system]
    local row=radioRoutes[sys.id]
    if s.mode~="space" or not row or s.nav~=row.target then
        radioLeg,radioUntil=nil,nil
        return
    end
    local start,finish=sys.byId.gate.pos,sys.byId[row.target].pos
    local axis=finish-start
    local t=(s.pos-start):Dot(axis)/axis:Dot(axis)
    local safe=s.safe and A.safeLane(sys,s.pos) and not s.danger and not s.pvp and not s.zone
        and s.speedRelayLeft==nil and s.rareStage==nil and s.archiveProgress==nil and s.research==nil
    if not radioLeg or radioLeg.system~=sys.id then
        radioUntil=nil
        radioLeg={system=sys.id,eligible=(s.pos-start).Magnitude<=700 and safe,used=false}
    end
    if not safe or not A.clearLane(s.pos,start,finish) then
        -- At a gate the protected 700 m approach is wider than the lane.
        if not safe or (s.pos-start).Magnitude>700 then radioLeg.eligible=false end
        radioUntil=nil
        return
    end
    if not radioLeg.eligible then return end
    if not radioLeg.used and t>=.35 then
        radioLeg.used=true
        if t<=.65 and s.now>=radioNext then
            radioUntil=s.now+5
            radioNext=s.now+45
        end
    end
    if radioUntil and s.now<radioUntil and t<=.65 then return row.text end
end

-- Use the wider side of the screen outside the chat column. Coordinates in HUD units.
local function panelLayout(width,height,first,last,bottom,isDock,top,customW,customH)
    local left,right=14,width-14
    local w,h=customW or 936,customH or 528
    if isDock then w,h=456,530 end
    if last>first then
        if first>=width-last then right=first-12 else left=last+12 end
        if math.min((height-bottom-26)/h,(width-28)/w)>(right-left)/w then
            left,right,top=14,width-14,math.max(top,bottom+12)
        end
    end
    local zoom=math.max(.01,math.min(1,(right-left)/w,(height-top-14)/h))
    local x=width/2
    if isDock then x=42+w*zoom/2 end
    local y=height/2+(isDock and 10 or 0)
    x=math.max(left+w*zoom/2,math.min(x,right-w*zoom/2))
    y=math.max(top+h*zoom/2,math.min(y,height-14-h*zoom/2))
    return x,y,zoom
end

local function layoutPanels()
    if upgradeOpen then return end -- fullscreen graph handles real pixel geometry
    local isDock=dock.Visible
    local factor=scale.Scale
    local width,height=root.AbsoluteSize.X/factor,root.AbsoluteSize.Y/factor
    if width<1 or height<1 then return end
    local first,last,bottom=width,0,0
    local function include(region)
        if not region or region.AbsoluteSize.X<=0 or region.AbsoluteSize.Y<=0 then return end
        local x=(region.AbsolutePosition.X-root.AbsolutePosition.X)/factor
        first=math.min(first,x)
        last=math.max(last,x+region.AbsoluteSize.X/factor)
        bottom=math.max(bottom,(region.AbsolutePosition.Y+region.AbsoluteSize.Y-root.AbsolutePosition.Y)/factor)
    end
    local window=textChat:FindFirstChildOfClass("ChatWindowConfiguration")
    local bar=textChat:FindFirstChildOfClass("ChatInputBarConfiguration")
    if window and window.Enabled then include(window) end
    if bar and bar.Enabled then include(bar) end
    -- Older Studio places can still create an independent PlayerGui.Chat.
    local old=Players.LocalPlayer.PlayerGui:FindFirstChild("Chat")
    if last==0 and old and old:IsA("ScreenGui") and old.Enabled then
        for _,frame in ipairs(old:GetChildren()) do
            if frame:IsA("GuiObject") and frame.Visible and frame.AbsoluteSize.X<root.AbsoluteSize.X then include(frame) end
        end
    end
    local inset=guiService:GetGuiInset()
    if not isDock and not mapOpen then
        local beside=math.clamp((width-last-34)/254,.01,1)
        local below=math.max(227,bottom+12)
        local sideHeight=hud.sideHeight or 245
        if math.min(1,(height-196-below)/sideHeight)>beside then
            hud.sideZoom.Scale=math.min(1,(height-196-below)/sideHeight)
            hud.side.Position=UDim2.new(1,-26,0,below)
        else
            hud.sideZoom.Scale=sideHeight>245 and math.min(beside,math.max(.01,(height-196-227)/sideHeight)) or beside
            hud.side.Position=UDim2.new(1,-26,0,227)
        end
        return
    end
    local top=(inset.Y+8)/factor
    local x,y,z=panelLayout(width,height,first,last,bottom,isDock,top)
    local panel=isDock and menu or mapPanel
    local zoom=isDock and menuScale or mapScale
    local scroll=isDock and menuScroll or mapScroll
    local w,h=isDock and 456 or 936,isDock and 530 or 528
    local readable=.85
    local left,upper,vw,vh=x-w*z/2,y-h*z/2,w*z,h*z
    local overflow=factor*z<readable
    if overflow then
        z=readable/factor
        local l,r,upperBound=14,width-14,top
        if last>first then
            local sl,sr=14,width-14
            if first>=width-last then sr=first-12 else sl=last+12 end
            local below=math.max(top,bottom+12)
            local sideArea=math.max(0,sr-sl)*math.max(0,height-top-14)
            local belowArea=(width-28)*math.max(0,height-below-14)
            if belowArea>=sideArea and height-below-14>=54/factor then
                upperBound=below
            else
                l,r=sl,sr
            end
        end
        local availW=math.max(1,r-l)
        local availH=math.max(1,height-upperBound-14)
        vw,vh=math.min(w*z+12,availW),math.min(h*z+12,availH)
        left=l+math.max(0,(availW-vw)/2)
        upper=upperBound+math.max(0,(availH-vh)/2)
    else
        scroll.CanvasPosition=Vector2.new(0,0)
    end
    scroll.Position=off(left,upper)
    scroll.Size=off(vw,vh)
    scroll.CanvasSize=off(w*z+(overflow and 12 or 0),h*z+(overflow and 12 or 0))
    scroll.ScrollingEnabled=overflow
    scroll.ScrollBarThickness=overflow and 8 or 0
    panel.Position=off(0,0)
    zoom.Scale=z
end
local function box(parent,x,y,w,h,color,alpha)
    local f=Instance.new("Frame")
    f.BorderSizePixel=0
    f.Size=off(w,h)
    f.Position=off(x,y)
    f.BackgroundColor3=color or ink
    f.BackgroundTransparency=alpha or 0
    f.Parent=parent
    return f
end
local function label(parent,x,y,w,h,txt,size,col,font,align)
    local f=Instance.new("TextLabel")
    f.Size=off(w,h)
    f.Position=off(x,y)
    f.BackgroundTransparency=1
    f.Font=font or normal
    f.TextSize=size
    f.TextXAlignment=align or Enum.TextXAlignment.Left
    f.TextColor3=col or white
    f.Text=txt
    f.Parent=parent
    return f
end
local function button(parent,x,y,w,h,txt,fn,primary,color)
    local b=Instance.new("TextButton")
    b.Position=off(x,y)
    b.Size=off(w,h)
    b.BackgroundColor3=primary and ice or shade
    b.BorderSizePixel=0
    b.TextColor3=primary and ink or color or white
    b.TextSize=h>=44 and 16 or 13
    b.Font=bold
    b.Text=txt
    b.Parent=parent
    b.Activated:Connect(Fx.click)
    b.Activated:Connect(fn)
    return b
end
local function lessonRows(p)
    local completed=false
    for _,job in ipairs(A.jobs) do if p.completed[job.id] then completed=true break end end
    local upgrade=false
    local bodyCost=0
    for _,m in ipairs(A.modules) do
        if (p.level[m.key] or 0)>0 then upgrade=true end
        if m.key=="hp" then bodyCost=A.cost(m,p.level.hp or 0) end
    end
    local contractHint="«Задания»: отмените боевой, возьмите «Сырьё». M → Россыпь, F до 6 т, H домой — награда."
    if completed then
        contractHint="Первый контракт уже закрыт. Остальные доступны во вкладке «Задания»."
    elseif p.job==A.jobIndex.ore then
        contractHint=p.progress>=A.jobs[p.job].goal and "«Сырьё» выполнено. H домой: заберите награду в порту." or "«Сырьё» уже принято. Вылет, G → Россыпь, F до 6 т, H домой — награда."
    elseif p.job==0 then
        contractHint="«Задания»: примите «Сырьё». Вылет, G → Россыпь, F до 6 т, H домой — награда."
    elseif p.job~=A.jobIndex.hunt then
        contractHint="Контракт уже принят. Цель указана во вкладке «Задания». H домой — награда."
    end
    return {
        {done=learned.flight,title="Первый вылет",text="Enter — вылет. W/S — тяга, A/D — поворот, X — стоп. Оставайтесь у порта."},
        {done=learned.course,title="Выбор объекта и курс",text="N — объект, G — подтвердить курс. M — карта: «Курс» у порта. X — отмена."},
        {done=learned.returned,title="Возвращение и стыковка",text="H — автопилот и стыковка. Вблизи порта: X (стоп), F (стыковка)."},
        {done=completed,title="Первый контракт",text=contractHint},
        {done=upgrade,title="Первая прокачка",text="«Модули»: Обшивка улучшает корпус и броню. Цена "..bodyCost.." кр. (если доступен слот)."},
    }
end
local function drawLessons(parent,p,w,dy,y,font,onToggle)
    local rows=lessonRows(p)
    local count=0
    for _,row in ipairs(rows) do if row.done then count+=1 end end
    label(parent,0,y,w-166,24,"ПЕРВЫЕ ШАГИ  •  "..count.."/5",font+3,ice,bold)
    button(parent,w-160,y,160,24,firstTips and "Скрыть подсказку" or "Вернуть подсказку",function()
        firstTips=not firstTips
        onToggle()
    end,false,ice)
    for i,row in ipairs(rows) do
        local top=y+28+(i-1)*dy
        label(parent,0,top,w,20,(row.done and "✓  " or i..".  ")..row.title,font+1,row.done and ice or white,bold)
        label(parent,0,top+20,w,dy-24,row.text,font,steel).TextWrapped=true
    end
end
local function line(parent,y,w)
    box(parent,0,y,w,1,edge)
end
-- Field observations are already saved as per-stop receipts. Both archive
-- views read the same existing text; opening this page is never a command.
local function fieldRecords(parent,p,width,dy,font)
    for i,row in ipairs(A.fieldRoute) do
        local y=(i-1)*dy
        local read=p.completed[A.fieldKey(row)]==true
        local region=A.systems[row.system]
        label(parent,0,y,width,24,(read and "✓  " or i..".  ")..region.name.."  /  "..region.byId[row.id].name,font+2,read and ice or steel,bold)
        label(parent,0,y+25,width,dy-30,read and row.note or "Запись ещё не получена",font,read and white or steel).TextWrapped=true
        line(parent,y+dy-3,width)
    end
end
local function anchor(o,x,y,dx,dy)
    o.AnchorPoint=Vector2.new(x,y)
    o.Position=UDim2.new(x,dx,y,dy)
    return o
end
local function menuViewport(parent)
    local frame=Instance.new("ScrollingFrame")
    frame.BackgroundTransparency=1
    frame.BorderSizePixel=0
    frame.ClipsDescendants=true
    frame.ScrollingDirection=Enum.ScrollingDirection.XY
    frame.ScrollBarImageColor3=ice
    frame.ScrollBarThickness=0
    frame.CanvasPosition=Vector2.new(0,0)
    frame.Parent=parent
    return frame
end
local function group(parent)
    local f=box(parent,0,0,0,0,ink,1)
    f.Size=UDim2.fromScale(1,1)
    return f
end

local compare
local function route(p,freshSystem)
    -- Factory tab recommends only a real charted route; G remains explicit.
    local cargoRoute=page==17 and tycoonUI.destination(snap)
    if cargoRoute then return cargoRoute end
    -- Personal industrial operations are at the main dock; optional legacy
    -- districts remain map destinations, not the default after a launch.
    if inOutlands(snap) or inRaid(snap) then return system.byId.port end
    if not freshSystem and page==6 and system.id=="thalas" and compare=="rune" then
        return p.seen.jade and system.byId.arch or system.byId.jade
    end
    if not freshSystem and page==6 then
        return p.seen.lab and system.byId.gate or system.byId.lab
    end
    local job=A.jobs[p.job]
    local goal=A.destination(p,"space")
    if p.system=="nacre" and job and not p.completed[job.id] and not following then
        return p.progress>=job.goal and system.byId.port or system.byId[job.site] or system.byId.port
    end
    if goal and system.byId[goal] then return system.byId[goal] end
    local tracked=Chapter.byId[p.chapter2.tracked]
    if Chapter.active(p,tracked) then return system.byId[Chapter.nextSite(p,tracked)] or system.byId.port end
    local delivery=Chapter.delivery(p)
    if delivery then return system.byId[Chapter.nextSite(p,delivery)] or system.byId.port end
    -- Do not auto-launch or select a dangerous contract when none is accepted.
    if system.peaceful then return system.byId.gate or system.byId.port end
    return system.byId.port
end

-- One immediate action, derived from the current authoritative profile
-- and navigation. This is display-only, not a new task or route selector.
local function currentGoal(s,site,dest,goal,job,stats)
    local p=s.p
    local tracked=Chapter.byId[p.chapter2.tracked]
    local function chapterGoal(row,postal)
        local title=postal and ("Почта "..(p.postal.step+1).."/6") or row.title
        local nextId=Chapter.nextSite(p,row)
        local target=system.byId[nextId]
        if not target then return end
        local progress=not postal and Chapter.progress(p,row) or ""
        if Chapter.here(p,row,s.mode,s.pos) then return "Цель: "..title.." • K → действие" end
        if s.nav==nextId then return "Цель: "..target.name.." • в пути" end
        if site==target then
            if target.id=="port" then return "Цель: "..title.." • H стыковка" end
            if target.to then return "Цель: "..target.name.." • "..(s.speed>A.surveySpeed and "X стоп" or "F переход") end
        end
        return "Цель: "..target.name.." • K → Курс"..(progress~="" and (" • "..progress) or "")
    end
    if Chapter.active(p,tracked) then return chapterGoal(tracked,false) end
    if job and not p.completed[job.id] and p.progress>=job.goal then
        return "Цель: забрать награду • H порт"
    end
    local function storyGoal()
        local target=goal and system.byId[goal]
        if not target then return end
        local title=p.sail and "Отчёт" or "Три огня"
        if s.nav==goal then return "Цель: "..target.name.." • в пути" end
        if site==target then
            if target.id=="port" then return "Цель: "..title.." • H стыковка" end
            if s.speed>A.surveySpeed then return "Цель: "..target.name.." • X стоп" end
            local action=target.to and "F переход" or target.id=="amber" and "F посадка" or "F исследовать"
            return "Цель: "..target.name.." • "..action
        end
        return "Цель: "..target.name.." • J курс"
    end
    if (following or system.peaceful) and goal then return storyGoal() end
    if job and not p.completed[job.id] then
        local progress=p.progress.."/"..job.goal
        local target=system.byId[job.site]
        if not target or p.system~="nacre" then
            local gate=system.byId.gate
            if gate then
                if s.nav==gate.id then return "Цель: контракт "..progress.." • домой" end
                if site==gate then return "Цель: Нейра • "..(s.speed>A.surveySpeed and "X стоп" or "F переход") end
                return "Цель: Нейра • "..(dest==gate and "G курс" or "M карта")
            end
            return "Цель: контракт "..progress.." • M карта"
        end
        if job.id=="ore" then
            local prefix="Цель: руда "..progress.." т • "
            if A.cargo(p)>=stats.hold then return prefix.."H трюм полон" end
            if s.nav==target.id then return prefix.."в пути к Россыпи" end
            if site==target then
                return prefix..(s.speed>10 and "X стоп" or s.mine>0 and ("бур "..math.ceil(s.mine).." с") or "F добыть")
            end
            return prefix..(dest==target and "G Россыпь" or "M Россыпь")
        end
        if s.nav==target.id then return "Цель: "..target.name.." • "..progress.." • в пути" end
        if site==target then
            local action=job.id=="scan" and (s.speed>A.surveySpeed and "X стоп" or "F посадка") or "Z цель / ЛКМ"
            return "Цель: "..job.name.." "..progress.." • "..action
        end
        return "Цель: "..target.name.." "..progress.." • "..(dest==target and "G курс" or "M карта")
    end
    if goal then return storyGoal() end
    local delivery=Chapter.delivery(p)
    if delivery then return chapterGoal(delivery,true) end
    for _,row in ipairs(Chapter.list) do
        if Chapter.active(p,row) then return chapterGoal(row,false) end
    end
end

-- A first contract already leaves the mined ore in the hold. Offer a
-- real comparison of the existing market, never a guaranteed future price.
local function starterChoiceKey(s)
    local p=s.p
    if s.mode~="dock" or p.system~="nacre" or not p.completed.ore or p.job~=0 or p.ore<=0 or p.sail then return end
    return table.concat({p.ore,p.credits,p.ship,p.level.hp,tostring(p.seen.lab),A.marketPhase(p,s.now)},":")
end
local function optionalLoom(s)
    if not s or s.mode~="space" or s.p.system~="nacre" or not s.p.seen.lab or s.p.seen.jade or s.p.sail
        or not s.safe or s.nav or s.zone or s.danger or s.pvp or s.target or s.pvpTarget or s.rocketAlert or s.elitePhase
        or s.scan or s.research or s.archiveProgress or s.rareStage or s.neutralProgress or s.civilRelay or s.speedRelayLeft~=nil then return end
    local row=A.archiveNext(s.p)
    local lab=A.systems.nacre.byId.lab
    if row and row.id=="archiveLoom" and (s.pos-lab.pos).Magnitude<=900 and (s.pos-row.pos).Magnitude<=1300 and A.protected(A.systems.nacre,s.pos) then return row end
end
local dockPage
local function market(body,p,stats)
    local other=A.systems[compare or system.byId.gate.to]
    local transit=other.id~=system.byId.gate.to and system.id~="thalas"
    button(body,0,-4,254,29,system.name.." → "..other.name..(transit and "  •  через Талас" or "").."  ↻",function()
        for _,id in ipairs({"nacre","thalas","rune"}) do
            if id~=system.id and id~=other.id then compare=id break end
        end
        dockPage(snap)
    end,false,ice)
    label(body,265,0,142,21,"Трюм  "..A.cargo(p).."/"..stats.hold.." т",14,white,bold,right)
    local now=snap.now
    local phase=A.marketPhase(p,now)
    local period=phase<0 and "стабильные" or (phase+1).."/6"
    if phase>=0 then
        local nextAt=(math.floor(now/A.marketPeriod)+1)*A.marketPeriod
        period..=(" · до %02d:%02d UTC"):format(math.floor(nextAt/3600)%24,math.floor(nextAt/60)%60)
    end
    lastMarketQuote=A.marketQuote(p,1,now)
    local marketSystem=p.system
    label(body,0,27,408,19,"1 т / партия: итог кр. · "..period..(p.ship==4 and (" · Опт с "..A.freightThreshold.."т −"..A.freightDiscount(p).."%") or ""),13,steel)
    for i,good in ipairs(A.goods) do
        local y=58+(i-1)*65
        local buy,sell,abroad=A.prices(p,good.key,other.id,now)
        local quote=A.marketQuote(p,i,now)
        local stock=p[good.key]
        label(body,0,y,118,22,good.name.."  ×"..stock,15,white,bold)
        local function currentMarket()
            return snap and snap.mode=="dock" and not mapOpen and page==6 and snap.p.system==marketSystem
        end
        -- Display the actual quantity and total debit, not the unit price
        -- on a button that might spend the entire available wallet.
        local unit,count=A.purchase(p,good.key,false,now)
        local fillUnit,fillCount=A.purchase(p,good.key,true,now)
        local function purchase(fill,shownUnit,shownCount)
            if not currentMarket() then return end
            local actualUnit,actualCount=A.purchase(snap.p,good.key,fill,snap.now)
            if shownCount>0 and actualUnit==shownUnit and actualCount==shownCount and A.marketQuote(snap.p,i,snap.now)==quote then
                send(fill and "fill" or "buy",quote)
            else dockPage(snap) end
        end
        if buy<=0 then
            label(body,120,y,179,31,"Добыча в Россыпи",13,steel)
        elseif count<=0 then
            label(body,120,y,179,31,A.cargo(p)>=stats.hold and "Трюм заполнен" or "Нет средств",13,steel)
        else
            button(body,120,y,95,31,"Купить 1 • "..unit,function() purchase(false,unit,count) end,false,ice)
            button(body,217,y,82,31,fillCount.."т • "..fillUnit*fillCount,function() purchase(true,fillUnit,fillCount) end,false,ice)
        end
        local total,markdown=A.saleQuote(p,good.key,now)
        local saleArg=A.saleArgument(p,i,now)
        if stock>0 then
            button(body,301,y,107,31,"Продать "..total,function()
                if currentMarket() then
                    if snap.p[good.key]==stock and A.saleArgument(snap.p,i,snap.now)==saleArg then send("sellGoods",saleArg)
                    else dockPage(snap) end
                end
            end,false,amber)
        else label(body,301,y,107,31,"Нет товара",13,steel,normal,center) end
        local localState=A.marketStatus(p,good.key,system.id,now)
        local remoteState=A.marketStatus(p,good.key,other.id,now)
        local localText=phase<0 and "" or " ("..localState..")"
        local remoteText=phase<0 and "" or " ("..remoteState..")"
        label(body,0,y+32,407,20,system.name.." "..sell..localText.."  /  "..other.name.." "..abroad..remoteText..(markdown>0 and " · опт −"..markdown.." кр." or ""),13,abroad>sell and ice or steel)
        line(body,y+58,408)
    end
    if system.id=="rune" or (system.id=="thalas" and p.mail) then
        button(body,0,259,407,36,p.mail and (system.id=="thalas" and "Сдать почту  /  +45 кр." or "Почта на борту  →  Прилив") or "Взять почту  →  Прилив  /  +45 кр.",function() send("mail") end,false,amber)
    else
        label(body,0,255,410,19,p.seen.lab and "Вылет → G → F для перехода" or "Откройте врата   /   Вылет → G к Линзе → F",14,amber,bold)
        label(body,0,280,410,19,"↻ Сравнить порт • партия по трюму и деньгам; продажа целиком.",13,steel)
    end
end

local function journal(body,p)
    local relay=A.speedRelay
    local y=p.sail and 122 or 289
    if p.completed[relay.receipt] then
        label(body,0,y,408,24,"✓ "..relay.title.."  /  проверка Арки",14,ice,bold)
    elseif A.speedRelayReady(p) then
        button(body,0,y,408,24,"Связь Арки ≤"..relay.seconds.." с  •  Начать",function() send("speedRelay") end,false,ice)
    end
    if p.sail then
        label(body,0,0,410,32,"Чьи огни видны из дома",22,ice,bold)
        label(body,0,45,410,22,"Запись наставницы",15,amber,bold)
        label(body,0,76,410,21,"«Я погасила огни, чтобы за конвоем не пошли.",15,white)
        label(body,0,99,410,21,"Все, кого мы успели взять на борт, спасены».",15,white)
        if p.chapter2.done.C10 then
            button(body,0,277,408,34,"K   Почта облаков   /   "..p.postal.step.." из 6",UI.ward,false,ice)
        end
        if p.ending then
            label(body,0,160,410,22,"Письмо из Гавани",15,ice,bold)
            label(body,0,193,410,22,p.ending=="public" and "Семьи открыли список и узнали своих." or "Дозор сообщил семьям, где искать родных.",15,white)
            label(body,0,217,410,22,p.ending=="public" and "Имена спасённых теперь знают на каждой верфи." or "Координаты убежища остались в закрытом архиве.",14,steel)
        elseif p.system=="nacre" then
            label(body,0,153,410,23,"Кому передать запись?    +90 кр.",16,amber,bold)
            button(body,0,195,198,41,"Открыть  /  Артель +2",function() send("record",1) end)
            button(body,207,195,201,41,"Закрыть  /  Дозор +2",function() send("record",2) end)
            label(body,0,250,410,23,"Выбор сохранится в журнале.",14,steel)
        else
            label(body,0,160,410,24,"Отвезите копию архива в Гавань.",16,amber,bold)
            label(body,0,191,410,22,"J    Обратный курс через Талас     F    Переход",14,steel)
        end
        return
    end
    label(body,0,0,400,29,"Три огня",24,white,bold)
    label(body,246,0,162,28,"СПЕКТР   /   01",13,amber,bold,right)
    label(body,0,31,410,21,"Гелиопарус   •   +25% скорости автопилота в космосе",14,ice)
    local steps={
        {"Линза · узнать голос наставницы",p.seen.lab},
        {"Вычислить координаты у Нефрита",p.seen.jade},
        {"Восстановить маяки на Янтаре",p.beacons==#A.beacons},
        {"Прочесть сигнал в архиве Эхо",p.seen.echo},
        {"Сдать отчёт в Ковчеге",p.sail},
    }
    for i,step in ipairs(steps) do
        local y=60+(i-1)*34
        line(body,y,408)
        label(body,0,y,35,32,"0"..i,14,step[2] and ice or steel,mono)
        label(body,35,y,310,32,step[1],14,step[2] and ice or white)
        label(body,344,y,63,32,step[2] and "Готово" or i==3 and p.beacons.."/3" or "—",13,step[2] and ice or steel,normal,right)
    end
    label(body,0,238,410,22,p.sail and "Гелиопарус установлен на всем флоте" or "Награда   /   "..A.expeditionReward.." кр.   •   Спектр +5   •   Гелиопарус",14,amber,bold)
    label(body,0,266,410,22,p.sail and "Экспедиция завершена" or "J    Следующая точка      F    Действие      H    Взлёт",14,steel)
end

function tycoonUI.draw(body,s)
    local q=tycoonUI.state(s)
    if not q then return end
    local own=inOutlands(s)
    local phase=q.manualPhase
    local waiting=q.pending or s.stationPending
    label(body,0,0,408,26,own and "ФАБРИКА   /   ЛИЧНАЯ БАЗА" or "ФАБРИКА   /   РУЧНАЯ ДОСТАВКА",18,ice,bold)
    local cargo=phase~="empty"
    local reserved=(phase=="reserved" and 1 or 0)+(q.rental and q.rental.active and q.rental.phase=="reserved" and 1 or 0)
    local stock=tostring(q.stock).." / "..tostring(q.capacity).." партий"
    label(body,0,31,408,24,"Склад: "..stock..(reserved>0 and ("  •  "..reserved..(reserved==1 and " занята загрузкой" or " заняты загрузкой")) or ""),15,white,bold)
    local progress=math.floor(math.clamp(q.work or 0,0,1)*100)
    local status=A.settlement.tycoonBulk and (q.active and "Цех I   •   Производство по заказу" or "Постройте цех у станка на личной базе")
        or not q.active and "Фабрика ещё не запущена" or not q.enabled and "Производство на паузе"
        or not own and "Производство только в порту станции"
        or q.stock+reserved>=q.capacity and "Склад заполнен"
        or s.p.credits<q.fabricationCost and "Не хватает средств на следующую партию"
        or "Производство: "..progress.."%  •  "..q.cycleSeconds.." с / в порту"
    label(body,0,57,408,22,status,14,steel)
    box(body,0,83,408,5,edge)
    if progress>0 then box(body,0,83,408*progress/100,5,ice) end
    label(body,0,94,408,23,"Изготовление "..q.fabricationCost.." кр.  •  продажа "..q.salePrice.." кр.",15,white)
    label(body,0,119,408,20,"Разница +"..(q.salePrice-q.fabricationCost).." кр. / партия, до расходов на полёт",13,steel)
    if waiting then
        label(body,0,145,408,32,"Подтверждение сохранения • подождите",15,amber,bold)
    elseif own and q.canEnable then
        button(body,0,145,408,32,q.active and "Возобновить производство" or "Запустить фабрику • бесплатно",function() tycoonUI.command("canEnable","tycoonFactory",1) end,true,ice)
    elseif own and q.canPause then
        button(body,0,145,408,32,"Приостановить производство",function() tycoonUI.command("canPause","tycoonFactory",2) end,false,ice)
    else
        label(body,0,145,408,32,own and "Заказы и погрузка — внутри личной базы" or "Производство в порту «Сборочный узел»",14,steel)
    end
    line(body,184,408)
    local hull=q.manualHull and A.ships[q.manualHull]
    label(body,0,190,408,22,cargo and ("Груз: "..((q.batches or 1)*4).." т • "..(hull and hull.name or "этот корабль")) or "Груз: нет",16,white,bold)
    local instruction
    if waiting then instruction="Груз и баланс изменятся после подтверждения."
    elseif phase=="empty" then instruction=own and "Войдите на базу, изготовьте партию и загрузитесь у терминала." or "Вернитесь в Сборочный узел: там ваша личная база."
    elseif q.redoRoute then instruction=own and "Повторите вылет из порта станции. Груз сохранён." or "Вернитесь в порт станции и повторите маршрут. Груз сохранён."
    elseif phase=="reserved" then instruction="Вылет → шлюз → Гавань. До вылета можно выгрузить."
    elseif phase=="outbound" then instruction="Шлюз → Гавань → стыковка. Награда только после сдачи."
    elseif phase=="arrived" then instruction="Доставка подтверждена. Продайте партию в Гавани."
    end
    label(body,0,214,408,45,instruction or "",14,steel).TextWrapped=true
    if not waiting and own and q.canLoad and phase=="empty" then
        button(body,0,265,408,36,"Загрузить 1 партию",function() tycoonUI.command("canLoad","tycoonLoad",1) end,true,ice)
    elseif not waiting and own and q.canUnload and phase=="reserved" then
        button(body,0,265,408,36,"Выгрузить на склад",function() tycoonUI.command("canUnload","tycoonUnload",1) end,false,ice)
    elseif not waiting and s.p.system=="nacre" and q.canSell and phase=="arrived" then
        button(body,0,265,408,36,"Продать груз   +"..(q.deliveryValue or q.salePrice).." кр.",function() tycoonUI.command("canSell","tycoonSell",1) end,true,amber)
    elseif cargo then
        label(body,0,265,408,36,"Корабль привязан к грузу до сдачи или выгрузки.",14,amber)
    else
        label(body,0,265,408,36,own and "F — войти на базу • деньги только после продажи" or "M — карта • маршрут к Сборочному узлу",14,steel).TextWrapped=true
    end
end
function tycoonUI.drawRental(body,s)
    local q,r=tycoonUI.state(s),tycoonUI.rental(s)
    if not q or not r then return end
    local waiting=q.pending or r.pending or s.stationPending
    local own=inOutlands(s)
    label(body,0,0,408,26,"ПЕРЕВОЗЧИК  /  ОДИН РЕЙС",19,ice,bold)
    label(body,0,31,408,22,"Порт станции → шлюз → Гавань",15,white)
    label(body,0,56,408,22,"Аренда "..r.fee.." кр.  •  1 партия со склада",15,white,bold)
    if type(r.includedEscorts)=="number" and r.includedEscorts>0 then
        label(body,0,80,408,22,"Сопровождение: "..r.includedEscorts.." корабля • входит в цену",14,ice)
    end
    label(body,0,105,408,22,"Продажа "..q.salePrice.." кр.  •  изготовление "..q.fabricationCost.." кр.",14,steel)
    label(body,0,129,408,22,("Разница за рейс: %+d кр."):format(q.salePrice-q.fabricationCost-r.fee),16,amber,bold)
    line(body,157,408)
    local status
    if waiting then status="Подтверждение сохранения • подождите"
    elseif not r.active then status="Нет активного рейса"
    elseif r.phase=="arrived" then status=r.status=="wallet_limit" and "Продажа ожидает: лимит баланса" or "Прибытие подтверждено • ожидается продажа"
    elseif not own or r.status=="paused" then status="Рейс на паузе"
    elseif r.status=="failed" then status="Рейс остановлен • груз сохранён"
    elseif r.status=="await_depart" then status="Подтверждение отправления"
    elseif r.status=="await_gate" then status="Подтверждение прохода шлюза"
    elseif r.status=="await_arrival" then status="Подтверждение прибытия"
    elseif r.status=="flying" then status="Перевозчик в пути"
    elseif r.phase=="reserved" then status="Партия зарезервирована • подготовка"
    else status="Ожидание подтверждения маршрута" end
    label(body,0,165,408,24,status,16,waiting and amber or ice,bold)
    local checkpoint=r.active and type(r.checkpoint)=="number" and type(r.totalCheckpoints)=="number"
    local proof=checkpoint and ("Контрольные точки: "..r.checkpoint.." / "..r.totalCheckpoints) or "Склад: "..q.stock.." готовых партий"
    if r.active and r.phase=="reserved" then proof=proof.." • до отправления"
    elseif r.active and r.phase=="outbound" then proof=proof.." • отправление подтверждено"
    elseif r.active and r.phase=="arrived" then proof=proof.." • доставка подтверждена" end
    label(body,0,192,408,24,proof,13,white)
    local detail=not r.active and "Рейс только онлайн, пока вы в порту станции. Без автопродления."
        or (not own or r.status=="paused") and "Вернитесь в порт станции. Продолжится тот же рейс, без новой платы."
        or r.phase=="arrived" and "Продажа автоматическая только после подтверждения. Баланс изменится после сохранения."
        or "Оплата и партия уже зарезервированы. После выхода из порта рейс приостановится."
    label(body,0,217,408,43,detail,14,steel).TextWrapped=true
    local fee=r.fee
    if not waiting and own and not r.active and r.canRent and (r.includedEscorts or 0)>0 then
        button(body,0,265,408,36,"Арендовать на 1 рейс  •  "..fee.." кр.",function() tycoonUI.rentalCommand("canRent","tycoonRent",fee) end,true,amber)
    elseif not waiting and own and r.active and r.phase=="reserved" and r.canCancel then
        button(body,0,265,408,36,"Отменить • возврат партии и "..fee.." кр.",function() tycoonUI.rentalCommand("canCancel","tycoonRentalCancel",fee) end,false,ice)
    elseif not waiting and own and r.active and r.status=="failed" and r.canRetry then
        button(body,0,265,408,36,"Повторить тот же рейс • бесплатно",function() tycoonUI.rentalCommand("canRetry","tycoonRentalRetry") end,false,ice)
    else
        local why=waiting and "Дождитесь сохранения" or not own and "Управление только в порту станции"
            or r.active and "Повторная аренда недоступна во время рейса"
            or q.stock<=0 and "Нужна готовая партия на складе"
            or s.p.credits<fee and "Недостаточно средств"
            or "Аренда пока недоступна"
        label(body,0,265,408,36,why,14,steel)
    end
end
local function drawSettlementDock(body,s,stats)
    local q=s.station
    if page==13 then
        label(body,0,8,408,32,"ДОБРОВОЛЬНЫЙ ПОЛИГОН",21,amber,bold)
        label(body,0,54,408,30,"На полигоне другие игроки могут атаковать.",15,white)
        label(body,0,91,408,30,"Порт и районы защищены; станция не теряется.",15,steel)
        label(body,0,128,408,30,"Выход из PvP в порту или у входа на полигон.",15,steel)
        if arenaEnabled(s) and s.stationArenaCanJoin then
            button(body,0,179,408,38,"Согласен: войти в PvP",function()
                if arenaEnabled(snap) and snap.mode=="dock" and snap.stationArenaCanJoin then send("settlementArena",1) end
                page=12 dockPage(snap)
            end,false,amber)
        end
        button(body,0,244,408,38,"Назад к станции",function() page=12 dockPage(snap) end,false,ice)
        return
    end
    local district=q.district and A.settlement.districtById[q.district]
    label(body,0,0,408,25,"Личная станция  •  "..tostring(q.level or "?").."/3",22,white,bold)
    label(body,0,28,408,22,district and ("Специализация: "..district.name) or "Выберите специализацию личной базы",15,ice)
    label(body,0,53,408,20,q.nextLevel and (q.nextTitle.."  •  "..q.nextPrice.." кр.") or "Станция завершена",15,amber,bold)
    if q.nextLevel==1 then
        for i,row in ipairs(A.settlement.districts) do
            button(body,0,77+(i-1)*26,408,24,row.name,function()
                stationChoice=i dockPage(snap)
            end,stationChoice==i,ice)
        end
    elseif q.projectId then
        label(body,0,79,408,22,q.projectTitle,16,ice,bold)
        label(body,0,105,408,28,q.projectObjective,14,steel)
        label(body,0,137,408,20,q.canProject and "Вылет → L Проект → точная точка" or stationReason(q.projectReason),14,steel)
    else
        local production=productionState(s)
        if production then
            label(body,0,79,408,22,"Ввод модуля  •  "..production.revision.."/3",16,ice,bold)
            label(body,0,104,408,20,"Изолит "..production.isolite.."/1  •  комплект "..production.kit.."/1",14,white)
            if q.supplierBlueprint then label(body,0,126,408,18,"Чертёж поставщика открыт",13,ice) end
            label(body,0,146,408,18,production.installed and "Модуль установлен • разовый ввод завершён" or (production.activeTask and production.activeTask.title or "Ожидается подтверждение"),13,steel).TextWrapped=true
            if productionPending(s,production) then
                label(body,0,164,408,34,"Подтверждение сохранения • подождите",15,amber)
            elseif production.installed then
                label(body,0,164,408,34,"Без пассивного дохода или новых заказов",14,steel)
            elseif production.nextStep and production.nextStep.action=="craft" and production.nextStep.site=="port" and production.nextStep.mode=="dock" then
                if production.canAct and production.revision==1 then
                    local revision=production.revision
                    button(body,0,164,408,34,"Собрать комплект • бесплатно",function()
                        local current=productionState(snap)
                        if current and snap.mode=="dock" and not productionPending(snap,current) and current.revision==revision and current.canAct and current.nextStep and current.nextStep.action=="craft" and current.nextStep.site=="port" and current.nextStep.mode=="dock" then
                            send("stationCommission",2)
                        end
                    end,true,ice)
                else label(body,0,164,408,34,"Сборка доступна после подтверждения изолита",14,steel) end
            elseif production.nextStep then
                label(body,0,164,408,34,"Вылет → L Проект → "..(production.nextStep.action=="collect" and "точка сбора" or "точка установки"),15,ice)
            end
        else
            label(body,0,92,408,31,q.nextBenefit or "Личная станция готова",15,steel)
            if q.supplierBlueprint then label(body,0,129,408,22,"Чертёж поставщика открыт",14,ice) end
        end
    end
    if s.stationPending and not productionState(s) then
        label(body,0,164,408,34,"Подтверждение сохранения • подождите",15,amber)
    elseif q.nextLevel and q.canPurchase and (q.nextLevel~=1 or stationChoice) then
        local tier,choice=q.nextLevel,stationChoice
        button(body,0,164,408,34,"Купить этап "..tier.."  •  "..q.nextPrice.." кр.",function()
            local current=snap.station
            if inOutlands(snap) and snap.mode=="dock" and not snap.stationPending and current.canPurchase and current.nextLevel==tier then
                if tier==1 and choice and stationChoice==choice and not current.district then send("settlementBuy",choice)
                elseif tier==2 or tier==3 then send("settlementStage",tier) end
            end
        end,true,amber)
    elseif q.nextLevel then
        label(body,0,164,408,34,q.canPurchase and "Выберите специализацию перед покупкой" or stationReason(q.purchaseReason),15,amber)
    end
    if q.remaining and q.recommendedReserve then
        label(body,0,203,408,22,"После покупки "..q.remaining.." кр.  •  резерв "..q.recommendedReserve.." кр.",13,q.lowReserve and amber or steel)
    end
    local repair=A.repairQuote(stats,s.hp,s.armor,s.p.credits)
    if repair.paid>0 then
        button(body,0,231,408,33,"Ремонт  "..repair.paid.."/"..repair.total.." кр.",function()
            if inOutlands(snap) and snap.mode=="dock" then
                local quote=A.repairQuote(A.stats(snap.p),snap.hp,snap.armor,snap.p.credits)
                if quote.paid>0 then send("repair",quote.paid) end
            end
        end,false,amber)
    else
        label(body,0,231,408,33,repair.total==0 and "Корабль исправен" or "Ремонт: недостаточно средств",15,steel)
    end
    if arenaEnabled(s) and s.stationArenaCanJoin then
        button(body,0,274,408,33,"Полигон PvP: условия входа",function() page=13 dockPage(snap) end,false,amber)
    elseif arenaEnabled(s) and s.stationArenaCanLeave then
        button(body,0,274,408,33,"Выйти из режима PvP",function()
            if arenaEnabled(snap) and snap.mode=="dock" and snap.stationArenaCanLeave then send("settlementArena",2) end
        end,false,ice)
    else
        label(body,0,274,408,33,"Выход: вылет → M → Обратный шлюз → F",14,ice)
    end
end

local function drawRaidDock(body,s,stats)
    local q=s.raid
    local held=q.held or {}
    local repeatable=q.repeatable==true
    label(body,0,0,408,26,repeatable and ("Рейд • продано "..q.sold.."/"..q.cap.." за 150 с") or ("Первый рейд  •  "..q.sold.."/"..q.cap.." продано"),21,ice,bold)
    label(body,0,29,408,22,"Груз временный: "..#held.."  •  при гибели теряется",15,white)
    label(body,0,54,408,22,repeatable and ("Слоты: "..q.remaining.." свободно • резерв "..q.reserved) or "За победу над игроком награды нет.",14,steel)
    if q.pending or (repeatable and raidFrozen(q)) then
        label(body,0,84,408,35,repeatable and raidWait(q) or "Подтверждение продажи • подождите",16,amber)
    elseif raidCanSell(q) then
        local index=held[1]
        button(body,0,82,408,36,"Продать контейнер  •  +"..(q.purse/q.cap).." кр.",function()
            if inRaid(snap) and snap.mode=="dock" and raidCanSell(snap.raid) and snap.raid.held[1]==index then
                send("raidSell",index)
            end
        end,true,amber)
    else
        local reason=repeatable and (held[1] and "Груз пока недоступен для продажи" or raidAvailability(q)) or (q.sold>=q.cap and "Лимит первого рейда исчерпан" or "Нет контейнера для продажи")
        label(body,0,84,408,35,reason,15,steel)
    end
    label(body,0,126,408,22,q.blueprint and "Чертёж открыт" or "Чертёж: после первой продажи",15,ice)
    local repair=A.repairQuote(stats,s.hp,s.armor,s.p.credits)
    if repair.paid>0 then
        button(body,0,156,408,36,"Ремонт  "..repair.paid.."/"..repair.total.." кр.",function()
            if inRaid(snap) and snap.mode=="dock" and not snap.raid.pending then
                local quote=A.repairQuote(A.stats(snap.p),snap.hp,snap.armor,snap.p.credits)
                if quote.paid>0 then send("repair",quote.paid) end
            end
        end,false,amber)
    else
        label(body,0,156,408,36,repair.total==0 and "Корабль исправен" or "Ремонт: недостаточно кредитов",15,steel)
    end
    if q.arenaCanLeave and not q.pending and not raidFrozen(q) then
        button(body,0,204,408,36,"Выйти из рейда (сбросить груз)",function()
            if inRaid(snap) and snap.mode=="dock" and snap.raid.arenaCanLeave and not snap.raid.pending and not raidFrozen(snap.raid) then send("raidArena",2) end
        end,false,amber)
    end
    label(body,0,250,408,28,"Возврат: вылет → обратные врата → F.",14,steel)
    label(body,0,280,408,22,"Шкала: ремонт и сдача, без обычного рынка.",14,ice)
end
-- Mission tree is presentation only: all progression comes from the same
-- server-owned profile, Chapter requirements, and Atlas eligibility.
local treeSection,treeSelected=1,nil
local treeStates={done="Готово",active="Активно",available="Открыто",locked="Закрыто"}
local treeColors={done=ice,active=amber,available=ice,locked=steel}
local function treeState(done,active,available)
    return done and "done" or active and "active" or available and "available" or "locked"
end
local function treeLink(parent,a,b)
    if a.y==b.y then
        local x1,x2=math.min(a.x+a.w,b.x+b.w),math.max(a.x,b.x)
        if x2>x1 then box(parent,x1,a.y+15,x2-x1,2,edge) end
    else
        local ax,bx=a.x+a.w/2,b.x+b.w/2
        local ay,by=a.y+30,b.y
        local mid=(ay+by)/2
        box(parent,ax,math.min(ay,mid),2,math.abs(ay-mid),edge)
        box(parent,math.min(ax,bx),mid,math.max(2,math.abs(ax-bx)),2,edge)
        box(parent,bx,math.min(mid,by),2,math.abs(by-mid),edge)
    end
end
local function missionTree(body,p)
    local tabs={"Начало","Палата 7","Почта","Ветки","Фракции"}
    for i,name in ipairs(tabs) do
        button(body,(i-1)*82,0,78,28,name,function() treeSection=i treeSelected=nil dockPage(snap) end,treeSection==i,ice)
    end
    local nodes,byId={},{}
    local function add(id,short,title,state,requires,detail,x,y,w)
        local n={id=id,short=short,title=title,state=state,requires=requires,detail=detail,x=x,y=y,w=w}
        table.insert(nodes,n)
        byId[id]=n
    end
    if treeSection==1 then
        local steps={
            {"Линза","Изучите Линзу в Нейре. Открывает врата.",p.seen.lab},
            {"Нефрит","Изучите Нефрит в Таласе. Открывает Руну.",p.seen.jade},
            {"Янтарь","Восстановите все маяки на Янтаре: "..p.beacons.."/"..#A.beacons,p.beacons==#A.beacons},
            {"Эхо","Прочтите архивный сигнал в Руне.",p.seen.echo},
            {"Гелиопарус","Сдайте отчёт в Ковчеге. Открывает Палату 7.",p.sail},
        }
        local prev=true
        for i,row in ipairs(steps) do
            local state=treeState(row[3],not row[3] and prev,prev)
            add("intro"..i,tostring(i),row[1],state,i>1 and {"intro"..(i-1)} or {},
                state=="locked" and ("Сначала: "..steps[i-1][1]) or row[2],0,36+(i-1)*40,140)
            prev=row[3]==true
        end
    elseif treeSection==2 then
        -- Coordinates show the actual DAG; requirements are not duplicated.
        local coords={{145,34,120},{0,72,122},{225,72,122},{141,110,126},{281,110,126},{225,148,126},{0,190,98},{103,190,98},{206,190,98},{309,190,98}}
        for i,row in ipairs(Chapter.list) do
            local done=p.chapter2.done[row.id]==true
            local available=Chapter.active(p,row)
            local state=treeState(done,available and p.chapter2.tracked==row.id,available)
            local missing={}
            for _,id in ipairs(row.requires) do
                if id=="sail" then
                    if not p.sail then table.insert(missing,"Гелиопарус") end
                elseif not p.chapter2.done[id] then table.insert(missing,id) end
            end
            local detail=state=="locked" and ("Требуется: "..table.concat(missing," + ")) or row.objective
            local pos=coords[i]
            add(row.id,row.id,state=="locked" and row.id or row.title,state,row.requires,detail,pos[1],pos[2],pos[3])
        end
    elseif treeSection==3 then
        local step=p.postal.step or 0
        local open=p.chapter2.done.C10==true
        local coords={{0,46},{140,46},{280,46},{280,104},{140,104},{0,104}}
        for i,row in ipairs(Chapter.post) do
            local done=open and step>=i
            local active=open and step+1==i
            local state=treeState(done,active,active)
            local detail=not open and "Требуется: C10" or state=="locked" and ("Требуется: D"..(i-1)) or ("Точка: "..A.systems[row.system].name.." / "..A.systems[row.system].byId[row.site].name)
            add(row.id,row.id,state=="locked" and row.id or row.title,state,i==1 and {"C10"} or {"D"..(i-1)},detail,coords[i][1],coords[i][2],128)
        end
        label(body,0,154,408,28,"Почта открывается после C10, этапы идут по очереди.",14,steel).TextWrapped=true
    elseif treeSection==4 then
        local job=A.jobs[p.job]
        local allJobs=true
        for _,row in ipairs(A.jobs) do if not p.completed[row.id] then allJobs=false end end
        local function gate(flag,eligible,chapter)
            if not flag then return "locked","Режим отключён в этой версии" end
            if eligible then return "available","Вход через отдельные врата Нейры; требуется явный выбор" end
            local missing={}
            if not p.seen.lab then table.insert(missing,"Линза") end
            if not p.seen.jade then table.insert(missing,"Нефрит") end
            if not p.sail then table.insert(missing,"Гелиопарус") end
            if not p.chapter2.done[chapter] then table.insert(missing,chapter) end
            return "locked","Требуется: "..table.concat(missing," + ")
        end
        local st,sd=gate(A.settlement.enabled,A.settlementAccess(p),"C03")
        local rt,rd=gate(A.raid and A.raid.enabled,A.raid and A.raidAccess(p),"C10")
        local _,done=A.archiveNext(p)
        local archiveState=treeState(done==#A.archiveTrail,done>0,true)
        add("starter","Контракт","Стартовые контракты",allJobs and "done" or job and "active" or "available",{},job and (job.name.." • "..p.progress.."/"..job.goal) or "Необязательно для Гелиопаруса. Выбирайте в контрактах.",0,42,196)
        add("archive","Архив","Забытые маршруты",archiveState,{},done.."/"..#A.archiveTrail.." • необязательные наблюдения",212,42,196)
        add("station","Станция","Дальний рубеж",st,{"C03"},sd,0,85,196)
        add("raid","Рейд","Пепельная окраина",rt,{"C10"},rd,212,85,196)
        add("return","Отчёт","Возвращение с отчётом",treeState(p.completed.return_log,false,p.sail),{"intro5"},p.sail and "Необязательная запись после Гелиопаруса." or "Требуется: Гелиопарус",0,128,196)
        add("relay","Реле","Реле Арки",treeState(p.completed[A.speedRelay.receipt],false,A.speedRelayReady(p)),{},p.completed[A.speedRelay.receipt] and "Испытание пройдено." or not p.seen.jade and "Требуется: Нефрит, затем Прилив." or p.system~=A.speedRelay.system and "Требуется: Прилив." or "Необязательное испытание в Приливе.",212,128,196)
        label(body,0,172,408,44,"Боковые ветки не нужно выполнять для каждой основной миссии. Условия указаны отдельно.",14,steel).TextWrapped=true
    else
        local rows=A.factionContracts
        for i,row in ipairs(rows) do
            local fs=A.factionState(p,row)
            local state=fs=="done" and "done" or (fs=="prereq" or fs=="rep") and "locked" or fs=="goal" and "active" or "available"
            local req={}
            if row.prior then table.insert(req,row.prior) end
            local detail
            if state=="locked" then
                local missing={}
                if row.prior and not p.completed[row.prior] then
                    local name=row.prior=="archive:archiveEcho" and "Забытые маршруты" or row.hint
                    for _,prior in ipairs(rows) do if A.factionKey(prior)==row.prior then name=prior.title end end
                    table.insert(missing,name)
                end
                if p.rep[row.faction]<row.rep then table.insert(missing,row.faction.." реп. "..p.rep[row.faction].."/"..row.rep) end
                detail="Требуется: "..table.concat(missing," + ")
            else detail=row.objective.." • "..A.factionProgress(p,row).."/"..row.goal end
            local x=(i-1)%4*103
            local y=i<=4 and 52 or 117
            add(A.factionKey(row),"П"..i,row.title,state,req,detail,x,y,98)
        end
        label(body,0,163,408,40,"П1–П8: необязательные поручения; линии соединяют требования.",14,steel).TextWrapped=true
    end
    for _,n in ipairs(nodes) do
        for _,id in ipairs(n.requires) do if byId[id] then treeLink(body,byId[id],n) end end
    end
    local selected=byId[treeSelected]
    if not selected then
        for _,n in ipairs(nodes) do if n.state=="active" or n.state=="available" then selected=n break end end
        selected=selected or nodes[1]
    end
    for _,n in ipairs(nodes) do
        local target=n.id
        local txt=treeSection==1 and (n.title.." • "..treeStates[n.state]) or (n.short.." • "..treeStates[n.state])
        local btn=button(body,n.x,n.y,n.w,30,txt,function() treeSelected=target dockPage(snap) end,n==selected,treeColors[n.state])
        btn.TextSize=treeSection==1 and 13 or 12
    end
    if selected then
        local y=treeSection==1 and 36 or 232
        local x=treeSection==1 and 155 or 0
        local w=408-x
        label(body,x,y,w,24,selected.title.." • "..treeStates[selected.state],16,treeColors[selected.state],bold).TextWrapped=true
        label(body,x,y+27,w,treeSection==1 and 100 or 53,selected.detail,14,white).TextWrapped=true
    end
    if treeSection==1 then label(body,0,248,408,30,"Последовательность открытий. Выбор узла не выдаёт задание.",14,steel).TextWrapped=true end
end

-- Read-only upgrade viewer. The normal purchase and station menus retain
-- every existing server command; selecting a node never spends credits.
local upgradeSelected,graphScroll,graphZoom=nil,nil,1.35
local graphViewW,graphViewH=610,382
local openUpgradeGraph,renderUpgradeGraph,closeUpgradeGraph
local upgradeStates={completed="Готово",available="Открыто",locked="Закрыто"}
local upgradeColors={completed=ice,available=ice,locked=steel}
local graphWidth,graphHeight,nodeW,nodeH=1230,1230,104,92
function UI.graphChat(enter)
    if enter then
        if UI.graphChatRestore~=nil then return end
        pcall(function()
            local starter=game:GetService("StarterGui")
            local prior=starter:GetCoreGuiEnabled(Enum.CoreGuiType.Chat)
            if type(prior)=="boolean" then
                starter:SetCoreGuiEnabled(Enum.CoreGuiType.Chat,false)
                UI.graphChatRestore=prior
            end
        end)
    elseif UI.graphChatRestore~=nil then
        local prior=UI.graphChatRestore;UI.graphChatRestore=nil
        pcall(function() game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Chat,prior) end)
    end
end
local function graphArea()
    -- An enabled chat configuration can describe a collapsed, invisible chat.
    -- It must not reserve a third of the screen in a dedicated modal.
    local w,h=root.AbsoluteSize.X,root.AbsoluteSize.Y
    local inset=guiService:GetGuiInset()
    local top=math.max(8,inset.Y+8)
    return 8,top,math.max(28,w-16),math.max(28,h-top-8)
end
local function graphEdge(canvas,a,b,color,alpha)
    local tagged=false
    local function tag(part)
        if not tagged then part.Name="Dependency:"..a.n.id.."->"..b.n.id tagged=true end
    end
    local function hline(x1,x2,y)
        tag(box(canvas,math.min(x1,x2),y,math.max(2,math.abs(x2-x1)),2,color,alpha))
    end
    local function vline(y1,y2,x)
        tag(box(canvas,x,math.min(y1,y2),2,math.max(2,math.abs(y2-y1)),color,alpha))
    end
    local ax,ay=a.x+nodeW/2,a.y+nodeH/2
    local bx,by=b.x+nodeW/2,b.y+nodeH/2
    if a.y==b.y then
        hline(a.x+nodeW,b.x,ay)
    elseif a.x==b.x then
        vline(a.y+nodeH,b.y,ax)
    elseif math.abs(ax-bx)>nodeW then
        local x1,x2=ax<bx and a.x+nodeW or a.x,ax<bx and b.x or b.x+nodeW
        local mid=(x1+x2)/2
        hline(x1,mid,ay) vline(ay,by,mid) hline(mid,x2,by)
    else
        local y1,y2=ay<by and a.y+nodeH or a.y,ay<by and b.y or b.y+nodeH
        local mid=(y1+y2)/2
        vline(y1,mid,ax) hline(ax,bx,mid) vline(mid,y2,bx)
    end
end
local function graphRail(canvas,x1,x2,y)
    -- Dashed category rail: visually groups independent branches; never a prerequisite.
    for x=x1,x2,14 do box(canvas,x,y,math.min(8,x2-x+1),2,blue,.58) end
end
local function graphKey(n)
    if n.kind=="hull" or n.kind=="special" then return string.match(n.id,":(%d+)") end
    if n.kind=="module" then return string.match(n.id,"module:([^:]+):") end
    if n.kind=="station" then return string.match(n.id,":(%d+)$") end
    return string.match(n.id,":([^:]+)$") or n.id
end
local function graphPan(x,y)
    if not graphScroll then return end
    graphScroll.CanvasPosition=Vector2.new(math.clamp(x,0,math.max(0,graphWidth*graphZoom+12-graphViewW)),math.clamp(y,0,math.max(0,graphHeight*graphZoom+12-graphViewH)))
end
closeUpgradeGraph=function(nextPage,nextHull)
    if not upgradeOpen then return end
    upgradeOpen,mapOpen=false,false
    UI.graphChat(false)
    refreshMap=nil
    overlay:ClearAllChildren()
    graphScroll,mapScroll=nil,nil
    overlay.Visible=false
    overlay.BackgroundTransparency=1
    dock.Visible=snap and snap.mode=="dock"
    flight.Visible=not dock.Visible and (not snap or snap.mode~="walk")
    if snap and snap.mode=="walk" then
        walkUI.panel.Visible=true
        send("stationWalkReview",walkUI.manage and 1 or 2)
    end
    if dock.Visible then
        if nextPage then page=nextPage end
        if nextHull then shipyardChoice=nextHull end
        dockPage(snap)
    end
    layoutPanels()
end
renderUpgradeGraph=function(resetPan,requestedX,requestedY)
    if not upgradeOpen or not snap or (snap.mode~="dock" and snap.mode~="walk") then return end
    local priorPan=graphScroll and graphScroll.CanvasPosition or Vector2.new(0,0)
    local outerPan=mapScroll and mapScroll.CanvasPosition or Vector2.new(0,0)
    local ax,ay,aw,ah=graphArea()
    local compact=aw<920 or ah<440
    local pw,ph=math.max(420,aw),math.max(compact and (math.max(190,math.min(330,ah-175))+436) or 440,ah)
    local factor=math.max(.1,scale.Scale)
    overlay:ClearAllChildren()
    mapScroll=menuViewport(overlay)
    mapScroll.Name="FullscreenUpgradeViewport"
    mapScroll.Position=off(ax/factor,ay/factor)
    mapScroll.Size=off(aw/factor,ah/factor)
    mapScroll.CanvasSize=off(pw/factor,ph/factor)
    mapScroll.ScrollingEnabled=pw>aw+.01 or ph>ah+.01
    mapScroll.ScrollBarThickness=mapScroll.ScrollingEnabled and 10 or 0
    if not resetPan then mapScroll.CanvasPosition=outerPan end
    local panel=box(mapScroll,0,0,pw,ph,ink,0)
    mapPanel=panel
    mapScale=Instance.new("UIScale",panel) mapScale.Scale=1/factor
    label(panel,14,4,pw-157,40,"ДЕРЕВО РАЗВИТИЯ",compact and 22 or 30,white,bold)
    local close=button(panel,pw-141,6,127,38,"× Закрыть",function() closeUpgradeGraph() end,false,ice)
    close.TextSize=18
    if not compact then label(panel,pw-141,45,127,18,"K / Esc",14,steel,normal,center) end
    local function changeZoom(delta)
        local old=graphZoom
        graphZoom=math.clamp(math.floor((graphZoom+delta)*100+.5)/100,.65,1.95)
        if old~=graphZoom then
            local pan=graphScroll.CanvasPosition
            renderUpgradeGraph(false,pan.X*graphZoom/old,pan.Y*graphZoom/old)
        end
    end
    button(panel,14,50,48,34,"−",function() changeZoom(-.2) end,false,ice).TextSize=20
    label(panel,66,50,71,34,math.floor(graphZoom*100+.5).."%",18,white,bold,center)
    button(panel,141,50,48,34,"+",function() changeZoom(.2) end,false,ice).TextSize=20
    button(panel,193,50,92,34,"Сброс",function() graphZoom=1.35 renderUpgradeGraph(true) end,false,ice).TextSize=16
    local detailW=compact and pw-28 or math.clamp(math.floor(pw*.29),300,420)
    local gw=compact and pw-28 or pw-detailW-42
    local gh=compact and math.max(190,math.min(330,ah-175)) or ph-167
    local detailY=compact and 138+gh+40 or 138
    if compact then
        button(panel,289,50,math.min(116,pw-303),34,"Описание ↓",function()
            mapScroll.CanvasPosition=Vector2.new(0,math.max(0,math.min(detailY-5,ph-ah))/factor)
        end,false,ice).TextSize=15
    else
        label(panel,298,48,pw-454,36,"Прокрутка во все стороны • выберите узел",17,steel).TextWrapped=true
    end
    graphViewW,graphViewH=gw,gh
    local shortcuts={{"Корпуса",0,0},{"Особые",305,105},{"Модули",0,345},{"Доступ",810,0},{"Станция",945,555}}
    local sw=math.floor((gw-4*4)/#shortcuts)
    for i,entry in ipairs(shortcuts) do
        button(panel,14+(i-1)*(sw+4),91,sw,38,entry[1],function() graphPan(entry[2]*graphZoom,entry[3]*graphZoom) end,false,ice).TextSize=compact and 15 or 18
    end
    graphScroll=menuViewport(panel)
    graphScroll.Name="UpgradeGraphViewport"
    graphScroll.Position=off(14,138)
    graphScroll.Size=off(gw,gh)
    graphScroll.CanvasSize=off(graphWidth*graphZoom+12,graphHeight*graphZoom+12)
    graphScroll.ScrollingEnabled=true graphScroll.ScrollBarThickness=12
    local canvas=box(graphScroll,0,0,graphWidth,graphHeight,ink,.02)
    local gscale=Instance.new("UIScale",canvas) gscale.Scale=graphZoom
    for x=120,graphWidth-10,120 do box(canvas,x,0,1,graphHeight,edge,.82) end
    for y=110,graphHeight-10,110 do box(canvas,0,y,graphWidth,1,edge,.82) end
    local data=UpgradeTree.build(A,SettlementRules,snap)
    local positions,nodes,nodeById={},{},{}
    if data.valid then
        local function add(n,x,y,short)
            local pos={n=n,x=x,y=y,short=short}
            table.insert(nodes,pos) positions[n.id]=pos nodeById[n.id]=n
        end
        local moduleRow=0
        label(canvas,18,308,730,32,"ОБЩИЕ МОДУЛИ • отдельные уровни",20,ice,bold)
        for y=342,900,14 do box(canvas,146,y,2,8,blue,.58) end
        for _,branch in ipairs(data.branches) do
            if branch.id=="hulls" then
                label(canvas,18,18,770,30,"КОРПУСА • независимый выбор, не последовательность",21,ice,bold)
                for i,n in ipairs(branch.nodes) do add(n,170+(i-1)*120,54,n.title) end
                graphRail(canvas,170,754,46)
            elseif string.sub(branch.id,1,7)=="module:" then
                moduleRow+=1
                local y=350+(moduleRow-1)*118
                label(canvas,18,y+13,140,48,branch.title,16,ice,bold).TextWrapped=true
                graphRail(canvas,136,166,y+42)
                for i,n in ipairs(branch.nodes) do add(n,170+(i-1)*112,y,"Уровень "..i) end
            elseif branch.id=="special" then
                label(canvas,18,166,285,30,"ПРОФИЛЬНЫЕ МОДУЛИ",18,ice,bold)
                label(canvas,18,197,285,44,"I → II на подходящем корпусе",15,steel).TextWrapped=true
                for _,n in ipairs(branch.nodes) do
                    local id,tier=string.match(n.id,"special:(%d+):(%d+)")
                    add(n,170+(tonumber(id)-1)*120,156+(tonumber(tier)-1)*98,A.ships[tonumber(id)].name.." "..(tier=="1" and "I" or "II"))
                end
            elseif branch.id=="access" then
                label(canvas,832,18,370,30,"ОТКРЫТИЕ СИСТЕМ",20,ice,bold)
                local names={"Линза","Нефрит","Парус","C03","C10","Станция","Рейд"}
                for i,n in ipairs(branch.nodes) do
                    if i<=5 then add(n,840,54+(i-1)*100,names[i])
                    else add(n,1085,i==6 and 190 or 405,names[i]) end
                end
            elseif branch.id=="workshop" then
                add(branch.nodes[1],880,1110,"Грузовой причал")
                add(branch.nodes[2],1085,1110,"Цех I")
            elseif branch.id=="station" then
                label(canvas,832,560,360,30,"ЛИЧНАЯ СТАНЦИЯ",19,ice,bold)
                for i,n in ipairs(branch.nodes) do
                    local x=i%2==1 and 1085 or 930
                    add(n,x,600+(i-1)*98,n.kind=="project" and ("Проект "..math.ceil(i/2)) or ("Этап "..math.ceil(i/2)))
                end
            end
        end
        -- Only canonical dependencies have solid links.
        for _,pos in ipairs(nodes) do
            for _,id in ipairs(pos.n.requires or {}) do
                local prev=positions[id]
                if prev then graphEdge(canvas,prev,pos,prev.n.state=="completed" and ice or edge,prev.n.state=="completed" and .2 or .1) end
            end
        end
    end
    local selected=positions[upgradeSelected]
    if not selected then
        for _,pos in ipairs(nodes) do if pos.n.active then selected=pos break end end
        selected=selected or nodes[1]
    end
    for _,pos in ipairs(nodes) do
        local n=pos.n
        local color=upgradeColors[n.state]
        local node=button(canvas,pos.x,pos.y,nodeW,nodeH,n.title.." • "..upgradeStates[n.state],function()
            upgradeSelected=n.id renderUpgradeGraph(false)
            if compact then mapScroll.CanvasPosition=Vector2.new(0,math.max(0,math.min(detailY-5,ph-ah))/factor) end
        end,false,color)
        node.Name="GraphNode:"..n.id
        node.ZIndex=3 node.TextTransparency=1 node.TextStrokeTransparency=1
        node.BackgroundColor3=pos==selected and edge or shade
        node.BackgroundTransparency=n.state=="locked" and .35 or 0
        local stroke=Instance.new("UIStroke")
        stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
        stroke.Color=pos==selected and ice or color
        stroke.Thickness=pos==selected and 3 or 1
        stroke.Parent=node
        local icon=UpgradeIcons.draw(node,(n.kind=="site" or n.kind=="factory") and "station" or n.kind,graphKey(n),34,n.state=="locked")
        icon.Position=off((nodeW-34)/2,3)
        local title=label(node,3,37,nodeW-6,34,pos.short,14,n.state=="locked" and steel or white,bold,center)
        title.ZIndex=4 title.TextWrapped=true
        local status=label(node,3,73,nodeW-6,16,upgradeStates[n.state],13,color,normal,center)
        status.ZIndex=4
    end
    graphPan(resetPan and 0 or requestedX or priorPan.X,resetPan and 0 or requestedY or priorPan.Y)
    local dx,dy,dw,dh=compact and 14 or 28+gw,detailY,detailW,compact and ph-detailY-8 or gh
    local detail=box(panel,dx,dy,dw,dh,shade)
    if compact then
        button(detail,dw-111,5,101,32,"↑ К графу",function() mapScroll.CanvasPosition=Vector2.new(0,0) end,false,ice).TextSize=15
    end
    if selected then
        local n=selected.n
        local equipped=n.active and " • активен" or n.equipped and " • установлен" or ""
        label(detail,12,10,dw-(compact and 125 or 24),46,n.title..equipped,24,upgradeColors[n.state],bold).TextWrapped=true
        label(detail,12,56,dw-24,26,upgradeStates[n.state]..(n.price and " • "..n.price.." кр." or ""),18,white,bold).TextWrapped=true
        local details={}
        if n.detail then table.insert(details,n.detail) end
        if n.reason then table.insert(details,n.reason) end
        if n.requirement and n.requirement~=n.reason then table.insert(details,n.requirement) end
        if n.compatible then table.insert(details,"Подходящие корпуса: "..table.concat(n.compatible,", ")) end
        if n.reputation then table.insert(details,"Репутация "..n.reputation.faction.." ≥ "..n.reputation.minimum) end
        if n.needsDistrict then table.insert(details,"Выберите район на станции.") end
        if n.grantMissing and #n.grantMissing>0 then table.insert(details,"Грант: "..table.concat(n.grantMissing,", ")) end
        local req={}
        for _,id in ipairs(n.requires or {}) do table.insert(req,nodeById[id] and nodeById[id].title or id) end
        if #req>0 then table.insert(details,"Требуется: "..table.concat(req," + ")) end
        if n.state=="available" and not n.actionReady and n.kind~="factory" then table.insert(details,"Действие доступно в подходящем порту/корпусе.") end
        local nextPage,nextHull,cta
        if not inOutlands(snap) and not inRaid(snap) then
            if n.kind=="hull" then nextPage,nextHull,cta=3,tonumber(string.match(n.id,"hull:(%d+)")),"К выбору корабля"
            elseif n.kind=="module" then nextPage,cta=2,"К установке модулей"
            elseif n.kind=="special" then
                local id=tonumber(string.match(n.id,"special:(%d+):"))
                if id==snap.p.ship then nextPage,cta=2,"К профильному модулю"
                elseif id then nextPage,nextHull,cta=3,id,"К выбору корпуса" end
            end
        elseif inOutlands(snap) and (n.kind=="station" or n.kind=="project") then nextPage,cta=12,"К станции" end
        if snap.mode~="dock" then cta=nil end
        local detailH=dh-90-(cta and 54 or 12)
        local textW=dw-36
        local chars=math.max(1,math.floor(textW/10))
        local lines=0
        for _,text in ipairs(details) do lines+=math.max(1,math.ceil((utf8.len(text) or #text)/chars))+1 end
        local contentH=math.max(detailH,lines*24)
        local detailScroll=menuViewport(detail)
        detailScroll.Name="UpgradeDetailViewport"
        detailScroll.Position=off(12,90)
        detailScroll.Size=off(dw-24,detailH)
        detailScroll.CanvasSize=off(dw-24,contentH)
        detailScroll.ScrollingEnabled=contentH>detailH
        detailScroll.ScrollBarThickness=contentH>detailH and 8 or 0
        local text=label(detailScroll,0,0,textW,contentH,table.concat(details,"\n"),18,white)
        text.TextWrapped=true text.TextYAlignment=Enum.TextYAlignment.Top
        if cta then
            button(detail,12,dh-46,dw-24,36,cta,function()
                if not upgradeOpen or not snap or snap.mode~="dock" then return end
                if nextPage==12 then if not inOutlands(snap) then return end
                elseif inOutlands(snap) or inRaid(snap) then return end
                closeUpgradeGraph(nextPage,nextHull)
            end,true,ice).TextSize=17
        end
    else label(detail,12,18,dw-24,54,data.reason or "Данные профиля недоступны",18,steel).TextWrapped=true end
    label(panel,14,138+gh+4,pw-28,34,"Линия — требуется  •  Пунктир — раздел  •  Готово / Открыто / Закрыто"..(compact and "  •  K/Esc" or ""),compact and 14 or 17,steel).TextWrapped=true
    local seq,pending=snap.seq,snap.stationPending
    refreshMap=function()
        local x,y,w,h=graphArea()
        if upgradeOpen and (snap.seq~=seq or snap.stationPending~=pending or x~=ax or y~=ay or w~=aw or h~=ah or factor~=scale.Scale) then renderUpgradeGraph(false) end
    end
end
openUpgradeGraph=function()
    if not snap or (snap.mode~="dock" and snap.mode~="walk") or mapOpen or inRaid(snap) then return end
    upgradeOpen,mapOpen=true,true
    UI.graphChat(true)
    upgradeSelected=snap.mode=="walk" and "workshop:line" or nil
    graphZoom=1.35 graphScroll=nil
    if snap.mode=="walk" then walkUI.panel.Visible=false;send("stationWalkReview",1) end
    dock.Visible=false flight.Visible=false overlay.Visible=true
    overlay.BackgroundColor3=ink overlay.BackgroundTransparency=0
    renderUpgradeGraph(true)
    if snap.mode=="walk" then graphPan(860*graphZoom,1040*graphZoom) end
end
function UI.workshopTree()
    if upgradeOpen then closeUpgradeGraph() else openUpgradeGraph() end
end

local dockGroups={
    {name="Полёт",first=1,tabs={{1,"База"},{10,"Помощь пилоту"}}},
    {name="Корабль",first=2,tabs={{2,"Модули"},{3,"Верфь"},{16,"Развитие"}}},
    {name="Торговля",first=6,tabs={{6,"Рынок"},{5,"Трюм"}}},
    {name="Задания",first=4,tabs={{4,"Контракты"},{8,"Фракции"},{7,"Журнал"}}},
}
local function dockGroup()
    if page==1 or page==10 then return 1 end
    if page==2 or page==3 or page==16 then return 2 end
    if page==5 or page==6 or page==17 or page==18 then return 3 end
    return 4 -- 4,7,8,9,11 (including nested archive/field notes)
end
local function chooseDockPage(section)
    if section==16 then openUpgradeGraph() return end
    page=section
    if section==3 then shipyardChoice=snap.p.ship end
    if section==8 then advancedFactions=false end
    dockPage(snap)
end
local function drawDockNavigation(panel,p)
    local group=dockGroup()
    for i,entry in ipairs(dockGroups) do
        local tab=button(panel,23+(i-1)*103,66,99,31,entry.name,function() chooseDockPage(entry.first) end,group==i,ice)
        tab.TextSize=17
    end
    local tabs=table.clone(dockGroups[group].tabs)
    if group==3 and tycoonUI.available(snap) then table.insert(tabs,{17,"Фабрика"}) end
    if group==3 and tycoonUI.rentalAvailable(snap) then table.insert(tabs,{18,"Перевозчик"}) end
    if group==4 and p.sail then table.insert(tabs,{0,"K  Палата 7"}) end
    if group~=1 or page~=1 then table.insert(tabs,{-1,"Назад"}) end
    local width=math.floor((408-(#tabs-1)*4)/#tabs)
    for i,entry in ipairs(tabs) do
        local section,name=entry[1],entry[2]
        local tab=button(panel,23+(i-1)*(width+4),101,width,29,name,function()
            if section==0 then UI.ward()
            elseif section==-1 then
                if page==9 then chooseDockPage(8)
                elseif page==11 then chooseDockPage(9)
                elseif page==10 then chooseDockPage(1)
                elseif page==15 then chooseDockPage(4)
                elseif page==16 then chooseDockPage(2)
                else chooseDockPage(1) end
            else chooseDockPage(section) end
        end,page==section,ice)
        tab.TextSize=#tabs>=5 and 13 or 16
    end
end
dockPage=function(s)
    if page==17 and not tycoonUI.available(s) or page==18 and not tycoonUI.rentalAvailable(s) then
        page=inOutlands(s) and 12 or 1
    end
    if lastDockScrollPage~=page then
        menuScroll.CanvasPosition=Vector2.new(0,0)
        lastDockScrollPage=page
    end
    for _,child in ipairs(menu:GetChildren()) do
        if child~=menuScale then child:Destroy() end
    end
    local p=s.p
    local stats=A.stats(p)
    local panel=box(menu,0,0,456,530,ink,.055)
    box(panel,0,0,5,62,ice)
    label(panel,24,12,320,19,"Система: "..system.name,14,ice,bold)
    label(panel,24,32,260,26,"Порт «"..system.byId.port.name.."»",22,white,bold)
    label(panel,265,14,165,36,p.credits.." кр.",20,amber,bold,right)
    if inRaid(s) then
        page=14
        label(panel,23,80,408,34,repeatRaid(s) and "Рейд / безопасная гавань" or "Первый рейд / безопасная гавань",17,ice,bold)
    elseif inOutlands(s) then
        if page~=13 and not (page==17 and tycoonUI.available(s)) and not (page==18 and tycoonUI.rentalAvailable(s)) then page=12 end
        if tycoonUI.rentalAvailable(s) then
            button(panel,23,80,94,34,"Станция",function() page=12 dockPage(snap) end,page==12 or page==13,ice)
            button(panel,121,80,94,34,"Фабрика",function()
                if tycoonUI.available(snap) then page=17 dockPage(snap) end
            end,page==17,ice)
            button(panel,219,80,114,34,"Перевозчик",function()
                if tycoonUI.rentalAvailable(snap) then page=18 dockPage(snap) end
            end,page==18,ice)
            button(panel,337,80,95,34,"Развитие",openUpgradeGraph,false,ice)
        else
            if tycoonUI.available(s) then
                button(panel,23,80,110,34,"Станция",function() page=12 dockPage(snap) end,page~=17,ice)
                button(panel,137,80,111,34,"Фабрика",function()
                    if tycoonUI.available(snap) then page=17 dockPage(snap) end
                end,page==17,ice)
            else
                label(panel,23,80,225,34,"Станция • развитие",17,ice,bold)
            end
            button(panel,252,80,180,34,"Дерево улучшений",openUpgradeGraph,false,ice)
        end
    else
        drawDockNavigation(panel,p)
    end
    local body=box(panel,23,133,410,315,ink,1)
    local job=A.jobs[p.job]
    if inRaid(s) then
        drawRaidDock(body,s,stats)
    elseif page==18 and tycoonUI.rentalAvailable(s) then
        tycoonUI.drawRental(body,s)
    elseif page==17 and tycoonUI.available(s) then
        tycoonUI.draw(body,s)
    elseif inOutlands(s) then
        drawSettlementDock(body,s,stats)
    elseif page==1 then
        label(body,0,0,400,21,"ДОК  07     /     "..string.upper(stats.kind),13,steel,bold)
        label(body,0,24,300,48,stats.name,38,white,bold)
        label(body,215,23,194,44,stats.speed.." м/с",21,ice,mono,right)
        label(body,0,76,408,20,("Щит %d/%d   Броня %d/%d   Корпус %d/%d"):format(math.floor(s.shield),stats.shield,math.floor(s.armor),stats.armor,math.floor(s.hp),stats.hp),15,steel)
        local repair=A.repairQuote(stats,s.hp,s.armor,p.credits)
        if repair.total==0 then
            label(body,0,100,408,33,"Корабль исправен  •  Урон "..stats.gun,14,ice)
        elseif repair.paid>0 then
            button(body,0,100,408,33,(repair.paid<repair.total and ("Частичный ремонт "..repair.paid.."/"..repair.total.." кр.") or ("Ремонт  "..repair.paid.." кр.")).."   •   1 кр./HP",function() send("repair",repair.paid) end,false,amber)
        else
            label(body,0,100,408,33,"Ремонт "..repair.total.." кр.  •  Нет средств",14,amber)
        end
        line(body,141,408)
        local choice=starterChoiceKey(s)
        lastStarterChoice=choice
        label(body,0,148,405,20,"ТЕКУЩАЯ ЦЕЛЬ    /    "..(job and job.faction or "ВЫБОР МАРШРУТА"),13,amber,bold)
        label(body,0,170,410,30,choice and "Что сделать с рудой?" or job and job.name or "Свободный полёт",21,white,bold)
        local summary=job and (job.id=="ore" and "Добыть руду в Россыпи • "..p.progress.."/"..job.goal.." т" or job.name.." • "..p.progress.."/"..job.goal) or "Выберите контракт в «Задания» или сюжет ниже."
        if choice then
            local here=A.saleQuote(p,"ore",s.now)
            local quoteProfile=table.clone(p)
            quoteProfile.system="thalas"
            local there=A.saleQuote(quoteProfile,"ore",s.now)
            summary=p.ore.." т: Гавань "..here.." кр.  /  Прилив сейчас "..there.." кр."
        end
        label(body,0,201,410,20,summary,15,steel)
        if choice then
            label(body,0,224,408,22,p.seen.lab and "Цена Прилива на сейчас; путь и выбор за вами." or "Для рейса в Прилив нужен ключ Линзы (сюжет J).",14,ice)
            button(body,0,248,200,30,"К рынку (продать)",function()
                if starterChoiceKey(snap) then page=6 compare="thalas" dockPage(snap) end
            end,true,amber)
            local armor
            for _,m in ipairs(A.modules) do if m.key=="hp" and p.level.hp<A.maxLevel(m,p.ship) then armor=m break end end
            if armor then
                button(body,208,248,200,30,"Обшивка • "..A.cost(armor,p.level.hp).." кр.",function()
                    if starterChoiceKey(snap) then page=2 dockPage(snap) end
                end,false,ice)
            else
                button(body,208,248,200,30,"К модулям",function() if starterChoiceKey(snap) then page=2 dockPage(snap) end end,false,ice)
            end
        elseif job and p.progress>=job.goal then
            button(body,0,237,408,40,"Забрать награду   +"..job.reward.." кр.",function() send("job",p.job) end,true)
        else
            label(body,0,224,415,22,firstFlightEligible(p) and "Первый полёт: Enter — вылет" or ("G   "..route(p).name.."     /     M   Карта     /     Z   Захват"),15,ice)
            label(body,0,248,415,22,job and job.id=="ore" and "После вылета: G Россыпь → F добыча → H порт" or stats.rockets>0 and "ЛКМ   Лазеры     /     R   Ракета     /     H   Домой" or "ЛКМ   Лазеры     /     Без ракет     /     H   Домой",15,steel)
        end
        button(body,0,282,408,32,choice and "Везти руду • журнал маршрута (J)" or p.sail and "J    Чьи огни видны из дома" or "J    Экспедиция «Три огня»   →   Кромка",UI.expedition,false,amber)
    elseif page==2 then
        for i,m in ipairs(A.modules) do
            local y=(i-1)*51
            local cap=A.maxLevel(m,p.ship)
            local n=math.min(cap,p.level[m.key])
            label(body,0,y,270,23,m.name.."   "..n.."/"..math.max(cap,n),16,white,bold)
            local value=stats[m.key].."  "..m.unit..(n<cap and "   /   +"..m.step or "")
            if m.armor then
                value=stats[m.key].." HP • "..stats.armor.." броня"..(n<cap and " / +"..m.step.." / +"..m.armor or "")
            end
            label(body,0,y+23,272,18,value,13,steel)
            local cost=A.cost(m,n)
            button(body,280,y+3,128,36,cap==0 and "Нет слота" or n<cap and cost.." кр." or "Макс.",function() send("upgrade",i) end,false,p.credits>=cost and ice or steel)
            line(body,y+46,408)
        end
        local mod=A.special[p.ship]
        if mod then
            local tier=A.specialTier(p,p.ship)
            local state=A.specialState(p,p.ship)
            local rare=mod.rare
            local offer=tier==0 and mod or rare
            local price=tier==0 and mod.price-(p.survey.coupon and 60 or 0) or rare.price
            label(body,0,257,275,22,offer.name..(tier>0 and " · II" or " · I"),16,ice,bold)
            label(body,0,281,275,20,offer.info,13,steel)
            label(body,0,301,408,14,tier==2 and "Редкий модуль установлен · базовый эффект сохранён" or "II: "..rare.requirement,12,steel)
            local available=state=="base" or state=="ready"
            local text=state=="done" and "Установлен" or not available and "Закрыт" or price.." кр."
            button(body,280,260,128,36,text,function()
                if available then send(tier==0 and "special" or "specialRare",p.ship) end
            end,state=="done",available and p.credits>=price and amber or steel)
        else
            label(body,0,265,410,23,"Уровни общие. Предел зависит от корпуса.",14,ice)
            label(body,0,291,410,20,p.ship==1 and "Платный ремонт  •  нет ракетных слотов" or "Скоростной корпус  •  трюм фиксирован",13,steel)
        end
    elseif page==3 then
        -- Select a comparison row without purchasing or changing the ship.
        shipyardChoice=shipyardChoice or p.ship
        local choices={}
        local roles={"Учебный · без ракет", "Быстрые перелёты · малый трюм", "Исследование сигналов · ранний радар",
            "Караваны · грузовой трюм · льгота закупки", "Бронированный тяжёлый · медленный поворот"}
        for i,ship in ipairs(A.ships) do
            local y=(i-1)*31
            local preview=A.shipPreview(p,i)
            choices[i]=preview
            local fit=preview.stats
            button(body,0,y,130,28,ship.name,function() shipyardChoice=i dockPage(snap) end,shipyardChoice==i,ice)
            label(body,136,y,130,16,("%d м/с · %.2f пов."):format(fit.speed,fit.turn),14,white)
            label(body,136,y+15,130,14,"Трюм "..preview.capacity.." т",13,steel)
            label(body,269,y,139,16,"P4 "..(preview.boss and "да" or "нет").." · "..preview.cargoGoal.."т "..(preview.freight and "да" or "нет"),13,(preview.boss or preview.freight) and ice or steel)
            local cost=preview.price<ship.price and ship.price.."→"..preview.price.." кр." or preview.price.." кр."
            label(body,269,y+15,139,14,p.ship==i and "Активен" or preview.owned and "Куплен" or cost,13,(p.ship==i or preview.price<ship.price) and ice or steel)
        end
        line(body,156,408)
        local id=shipyardChoice
        local candidate=table.clone(p)
        candidate.ship=id
        shipyardFit=A.loadout(candidate)
        local selectedHull=choices[id]
        local base,fit=selectedHull.base,selectedHull.stats
        label(body,0,158,408,20,(p.ship==id and "Активен: " or "Предпросмотр: ")..base.name.."  •  база → модули",16,ice,bold)
        local missing=selectedHull.grantMissing
        local shift=missing and 11 or 0
        if missing then
            local ready=#missing==0
            local count=A.scoutGrantStages-#missing
            label(body,0,178,408,15,("Грант исследователя: %d→%d кр. · %d/%d"):format(base.price,base.price-A.scoutGrantDiscount,count,A.scoutGrantStages),13,ready and ice or steel,bold)
            label(body,0,193,408,15,ready and "Готов: экономия 770 кр. при первой покупке" or "Нужно: "..table.concat(missing,", "),12,ready and ice or white)
        else
            label(body,0,178,408,18,roles[id],14,white)
        end
        local names={"Корпус","Щит","Броня","Трюм"}
        local keys={"hp","shield","armor","hold"}
        for i,key in ipairs(keys) do
            local x=(i-1)*102
            label(body,x,197+shift,101,16,names[i],13,steel,bold,center)
            label(body,x,213+shift,101,19,base[key].."→"..fit[key]..(key=="hold" and " т" or ""),16,white,bold,center)
        end
        label(body,0,232+shift,408,16,("Лазер: %d→%d (%+d) · Ракеты: %s"):format(base.gun,fit.gun,fit.gun-stats.gun,fit.rockets>0 and tostring(fit.rockets) or "нет слота"),13,white)
        label(body,0,248+shift,408,18,("Скор. %d→%d (%+d) · пов. %.2f→%.2f (%+.2f)"):format(base.speed,fit.speed,fit.speed-stats.speed,base.turn,fit.turn,fit.turn-stats.turn),14,white)
        local defense=selectedHull.defense.."/"..A.bossChallenge.minimumDefense
        local allowed="P4 "..(selectedHull.boss and "допуск" or "нет").." ("..defense..") · "..selectedHull.cargoGoal.."т "..(selectedHull.freight and "да" or "нет")
        label(body,0,267+shift,276,17,allowed,13,selectedHull.boss and ice or steel)
        local blocked=selectedHull.excess>0
        local funds=selectedHull.owned or p.credits>=selectedHull.price
        local active=p.ship==id
        local text=active and "Активен" or blocked and "Разгрузить" or not funds and "Не хватает" or selectedHull.owned and "Выбрать" or "Купить "..selectedHull.price.." кр."
        local cargoText="Груз "..selectedHull.cargo.." / "..selectedHull.capacity.." т"
        if blocked then cargoText..=" · разгрузить "..selectedHull.excess.." т" end
        label(body,0,284+shift,278,20,cargoText,14,blocked and red or white,bold)
        button(body,282,275,126,37,text,function()
            if not active and not blocked and funds then send("ship",id) end
        end,not active and not blocked and funds,blocked and red or steel)
    elseif page==4 then
        local visible=0
        for i,j in ipairs(A.jobs) do
            if p.completed and p.completed[j.id] then continue end
            local y=visible*86
            visible+=1
            local active=p.job==i
            local done=active and p.progress>=j.goal
            label(body,0,y,290,24,j.name,16,active and ice or white,bold)
            label(body,0,y+24,412,21,j.desc,14,steel)
            label(body,0,y+46,408,18,j.faction.."    +"..j.reward.." кр."..(active and "     "..p.progress.."/"..j.goal or ""),13,amber)
            local occupied=job~=nil and not active
            button(body,297,y,111,30,done and "Забрать" or active and "Отменить" or occupied and "Занято" or "Принять",function()
                if not occupied then send(active and not done and "cancel" or "job",i) end
            end,done,occupied and steel or nil)
            line(body,y+74,408)
        end
        if visible==0 then label(body,0,0,410,24,"Все контракты закрыты",17,ice,bold) end
        local hint=job and (p.progress>=job.goal and "Сначала заберите награду." or "Сначала отмените текущий контракт.") or "Выберите один контракт."
        label(body,0,265,410,20,(system.peaceful and "Нейра: " or "")..hint,14,steel)
        button(body,0,290,408,28,"Дерево миссий",function() page=15 treeSection=1 treeSelected=nil dockPage(snap) end,false,ice)
    elseif page==15 then
        missionTree(body,p)
    elseif page==5 then
        label(body,0,0,400,28,"Трюм    "..A.cargo(p).." / "..stats.hold.." т",21,white,bold)
        label(body,0,35,410,22,"Кобальт "..p.ore.."   Батареи "..p.cells.."   Биошёлк "..p.silk..(A.reserved(p)>0 and "   Почта 2 т" or ""),14,steel)
        button(body,0,69,408,38,"Перейти на рынок",function() page=6 dockPage(snap) end,true)
        label(body,0,125,408,22,p.relic and "Призма Корсара   /   +3 урона" or "Реликвия   /   не найдена",15,amber)
        line(body,169,408)
        label(body,0,185,408,22,"РЕПУТАЦИЯ    /    Побед "..p.kills,13,steel,bold)
        for i,key in ipairs({"Дозор","Пепел","Артель","Спектр"}) do
            label(body,(i-1)%2*206,218+math.floor((i-1)/2)*33,200,26,key.."    "..p.rep[key],16,p.rep[key]<0 and red or ice)
        end
    elseif page==7 then
        journal(body,p)
    elseif page==8 then
        local opened=0
        for i=advancedFactions and 5 or 1,advancedFactions and #A.factionContracts or 4 do
            local row=A.factionContracts[i]
            local state=A.factionState(p,row)
            if state=="done" then continue end
            local y=opened*73
            opened+=1
            local count=A.factionProgress(p,row)
            local color=state=="ready" and ice or (state=="rep" or state=="prereq") and red or amber
            label(body,0,y,294,23,row.faction.."  /  "..row.title,16,color,bold)
            label(body,0,y+23,408,20,row.objective,13,white)
            local hint=row.kind=="route" and state~="prereq" and state~="rep" and A.fieldHint(p) or row.hint
            label(body,0,y+44,300,19,"Реп. "..p.rep[row.faction].."/"..row.rep.."  •  "..hint.."  •  "..count.."/"..row.goal,12,steel)
            button(body,300,y+35,108,27,pinTitle(row,i),function() togglePin(row) dockPage(snap) end,false,ice)
            local title=state=="ready" and (row.trophy and "Забрать знак" or "+"..row.reward.." кр.") or (state=="rep" or state=="prereq") and "Закрыто" or state=="port" and "В другой порт" or state=="start" and "Начать" or "Выполните"
            button(body,300,y,108,32,title,function()
                if state=="ready" then send("faction",i)
                elseif state=="start" and row.kind=="route" then send("fieldStart") end
            end,state=="ready" or state=="start",color)
            line(body,y+66,408)
        end
        if opened==0 then label(body,0,0,408,27,"Поручения в разделе закрыты",18,ice,bold) end
        if advancedFactions and p.completed["faction:eliteRune"] then
            label(body,0,246,408,35,"★ Знак защитника Кромки   /   получен",16,amber,bold)
        end
        local _,done=A.archiveNext(p)
        button(body,0,291,206,25,"Архив маршрутов  •  "..done.."/3",function() page=9 dockPage(snap) end,false,ice)
        button(body,211,291,197,25,advancedFactions and "← Основные поручения" or "Дальние поручения →",function()
            advancedFactions=not advancedFactions
            dockPage(snap)
        end,false,ice)
    elseif page==9 then
        local nextRow,done=A.archiveNext(p)
        label(body,0,0,408,26,"Забытые маршруты   /   "..done.." из 3",18,ice,bold)
        for i,row in ipairs(A.archiveTrail) do
            local y=30+(i-1)*73
            local read=p.completed[A.archiveKey(row)]
            local active=nextRow==row
            local color=read and ice or active and amber or steel
            label(body,0,y,296,20,i.."  •  "..row.name.."  /  "..A.systems[row.system].name,14,color,bold)
            if not read then
                button(body,298,y,110,22,pinTitle(row,i),function() togglePin(row) dockPage(snap) end,false,ice)
            end
            local text=read and row.lore or active and row.clue or "Закрыто до предыдущей записи"
            label(body,0,y+21,407,45,text,13,white).TextWrapped=true
            line(body,y+66,408)
        end
        if nextRow then
            button(body,0,255,408,38,"Вылет к следующему архиву",function() send("archiveRoute") end,true)
        else
            label(body,0,255,408,38,"Архив собран  •  свободные маршруты",15,ice,bold)
        end
        local fieldCount=A.fieldProgress(p)
        if fieldCount>0 then
            button(body,0,294,408,20,"Полевые записи  •  "..fieldCount.."/3",function() page=11 dockPage(snap) end,false,ice)
        end
    elseif page==11 then
        label(body,0,0,408,26,"Полевые записи  •  "..A.fieldProgress(p).."/3",18,ice,bold)
        local records=box(body,0,35,408,219,ink,1)
        fieldRecords(records,p,408,73,13)
        button(body,0,265,408,38,"← Архив маршрутов",function() page=9 dockPage(snap) end,false,ice)
    elseif page==10 then
        drawLessons(body,p,408,50,0,12,function() dockPage(snap) end)
        button(body,0,280,198,31,"К контрактам",function() page=4 dockPage(snap) end,false,ice)
        button(body,210,280,198,31,"К модулям",function() page=2 dockPage(snap) end,false,ice)
    else
        market(body,p,stats)
    end
    if page==7 and not p.ending and not (p.sail and p.system=="nacre") then
        local goal=A.destination(p,"dock")
        local text=goal=="port" and "СДАТЬ ОТЧЁТ   /   +"..A.expeditionReward.." кр." or "ВЫЛЕТ   →   "..system.byId[goal].name
        button(panel,23,461,410,48,text.."     /     J",UI.expedition,true)
        return
    end
    local delivery=page==17 and tycoonUI.destination(s)
    if inOutlands(s) and (page==12 or page==17) and A.settlement.walk==true then
        if walkUI.canEnter(s) then
            button(panel,23,461,246,48,"На свою базу  /  F",UI.enterStationWalk,true,ice)
            button(panel,273,461,160,48,"Вылет / Enter",UI.launch,false,ice)
            return
        end
        local owned=(s.station.level or 0)>=1
        label(panel,23,438,410,20,owned and "Вход пока недоступен • завершите текущую операцию" or "Купите личную базу, чтобы войти внутрь",13,steel).TextWrapped=true
    end
    button(panel,23,461,410,48,(page==6 or delivery) and "ВЫЛЕТЕТЬ     /     G  →  "..route(p).name or "ВЫЛЕТЕТЬ      /      ENTER",function() send("launch") end,true)
end

function UI.expedition()
    if not snap or mapOpen or inOutlands(snap) or inRaid(snap) then return end
    if snap.p.ending and Chapter.delivery(snap.p) then UI.ward() return end
    if snap.mode=="dock" and page~=7 then
        page=7
        dockPage(snap)
    elseif snap.p.ending then
        if snap.mode=="dock" then page=1 dockPage(snap) end
    else
        following=true
        send("expedition")
    end
end

function UI.launch()
    if page==7 and not snap.p.ending and not (snap.p.sail and snap.p.system=="nacre") then UI.expedition() else send("launch") end
end

local function progress(region)
    local n,total=A.surveyProgress(snap.p,region)
    return n.."/"..total
end
local function setCourse(site)
    if site.stationProject and activeStationCourse(snap)~=site then return end
    if object and object~=site then
        object=nil
        hud.detail.Visible=false
    end
    selected=site.index
    send("nav",selected)
    UI.toggleMap()
end
local drawMap
local function lengthText(metres)
    if metres<1000 then return math.ceil(metres).." м" end
    return (string.format("%.2f км",metres/1000):gsub("%.",","))
end
local driveNames={cruise="Крейсерский ход",boost="Форсаж",approach="Подход",maneuver="Манёвр"}

local function switchPage(region)
    if mapScroll then mapScroll.CanvasPosition=Vector2.new(0,0) end
    signalsOpen=false
    guideRegion=region
    drawMap()
    layoutPanels()
end

local function openSettlementConfirmation(kind)
    if not settlementEnabled(snap) or snap.mode~="space" or wardOpen then return end
    if not mapOpen then UI.toggleMap() end
    if mapOpen then switchPage(kind) end
end
local function openRaidConfirmation(kind)
    if not raidEnabled(snap) or snap.mode~="space" or wardOpen then return end
    if not mapOpen then UI.toggleMap() end
    if mapOpen then switchPage(kind) end
end
local function drawRaidConfirm(panel,kind)
    local entry=kind=="raidEntry"
    local function ready(s)
        return raidEnabled(s) and s.mode=="space" and
            (entry and s.raidPortal and s.raidEnterReady or not entry and inRaid(s) and s.raid.arenaCanJoin)
    end
    local wasReady=ready(snap)
    local repeatable=repeatRaid(snap)
    label(panel,28,65,880,34,entry and (repeatable and "Пепельная окраина • рейды" or "Пепельная окраина • первый рейд") or "Добровольный рейд • PvP",24,amber,bold)
    label(panel,28,120,880,32,entry and "Вход в систему не включает PvP." or "После согласия другие участники могут атаковать.",19,white)
    label(panel,28,168,880,32,"Крейсер оставляет до четырёх контейнеров.",19,ice)
    label(panel,28,216,880,32,"Контейнеры временные: при гибели или выходе груз теряется.",18,amber)
    label(panel,28,264,880,32,repeatable and "В Шкале сдача по 150 кр. Лимит: 4 резерва/продажи за 150 с." or "В Шкале сдайте груз за 150 кр. Один аккаунт: до 4 продаж.",18,white)
    label(panel,28,310,880,32,repeatable and "Без награды за убийства или ожидание. Сдача груза без таймера." or "Без награды за убийства. Без бесконечного повторения.",17,steel)
    if wasReady then
        button(panel,28,407,422,56,entry and "Подтвердить вход" or "Согласен: участвовать в рейде",function()
            if ready(snap) then send(entry and "raidEnter" or "raidArena",1) UI.toggleMap() end
        end,true,amber)
    else
        label(panel,28,407,422,56,"Остановитесь в точке входа (X)",17,amber)
    end
    button(panel,470,407,422,56,"Отмена / обратно",UI.toggleMap,false,ice)
    refreshMap=function()
        if ready(snap)~=wasReady or repeatRaid(snap)~=repeatable then drawMap() layoutPanels() end
    end
end
local function drawSettlementConfirm(panel,kind)
    local entry=kind=="settlementEntry"
    local function ready(s)
        return settlementEnabled(s) and s.mode=="space" and
            (entry and s.stationPortal and s.stationEnterReady or not entry and arenaEnabled(s) and s.stationArenaCanJoin)
    end
    local wasReady=ready(snap)
    label(panel,28,16,735,38,entry and "ДАЛЬНИЙ ШЛЮЗ  /  УСЛОВИЯ ВХОДА" or "ПОЛИГОН  /  ДОБРОВОЛЬНЫЙ PvP",23,white,bold)
    label(panel,28,100,879,36,entry and "Внешние Верфи: личная станция, проекты и защищённый порт." or "Другие игроки могут атаковать на полигоне.",21,amber,bold)
    label(panel,28,170,879,36,A.settlement.arena.enabled and "PvP только на отдельном полигоне после вашего согласия." or "Полигон PvP отключён.",19,ice)
    label(panel,28,218,879,36,"Станция не теряется; порт и гражданские районы защищены.",19,white)
    label(panel,28,266,879,36,"Обратно: курс к Обратному шлюзу, остановитесь, F.",19,steel)
    label(panel,28,312,879,30,"Выйти из PvP можно в порту или у входа на полигон.",17,steel)
    if wasReady then
        button(panel,28,407,422,56,entry and "Подтвердить вход на Верфи" or "Согласен: войти в PvP",function()
            if ready(snap) then send(entry and "settlementEnter" or "settlementArena",1) UI.toggleMap() end
        end,true,amber)
    else
        label(panel,28,407,422,56,entry and (snap.station.eligible and "Остановитесь у шлюза (X)" or stationReason(snap.station.gateReason)) or "Остановитесь в защищённой зоне",17,amber)
    end
    button(panel,470,407,422,56,"Отмена / обратно",UI.toggleMap,false,ice)
    refreshMap=function()
        if ready(snap)~=wasReady then drawMap() layoutPanels() end
    end
end
local function drawSettlementGuide(panel)
    local q=snap.station
    local project=q.projectId and A.settlement.projects[q.projectId]
    label(panel,28,16,740,38,"ВНЕШНИЕ ВЕРФИ  /  ЛИЧНЫЕ ПРОЕКТЫ",23,white,bold)
    button(panel,562,62,212,36,"Назад к карте",function() switchPage(nil) end)
    label(panel,28,111,879,32,"Личная станция  •  "..tostring(q.level or "?").."/3",23,ice,bold)
    local production=productionState(snap)
    label(panel,28,157,879,30,production and (production.installed and "Ввод модуля завершён" or production.activeTask and production.activeTask.title or "Ввод модуля") or q.projectTitle or (q.level==0 and "Купите участок в порту" or "Нет активного проекта"),19,white)
    if production then
        label(panel,28,196,879,30,"Разовый ввод • "..production.revision.."/3   |   Изолит "..production.isolite.."/1   |   Комплект "..production.kit.."/1",16,ice)
        if productionPending(snap,production) then
            label(panel,28,232,879,30,"Подтверждение сохранения • подождите",17,amber)
        elseif production.installed then
            label(panel,28,232,879,30,"Модуль установлен. Нет пассивного дохода и повторной выплаты.",17,steel)
        elseif production.nextStep then
            label(panel,28,232,879,34,production.activeTask and production.activeTask.objective or "",16,white).TextWrapped=true
            if production.nextStep.action=="craft" then
                label(panel,28,276,870,42,"H — в порт. Соберите комплект в меню станции.",17,ice)
            else
                local course=activeStationCourse(snap)
                if course then
                    button(panel,28,276,720,42,"Курс к точке: "..stationCourseTitle(snap,course),function() setCourse(course) end,true,amber)
                else
                    label(panel,28,276,870,42,"Следуйте точной янтарной метке, остановитесь (X), затем F.",17,ice)
                end
            end
        end
    elseif snap.stationPending then
        label(panel,28,196,879,30,"Подтверждение сохранения • подождите",17,amber)
    elseif q.canProject and project then
        label(panel,28,196,879,30,q.projectObjective,16,steel)
        local course=activeStationCourse(snap)
        if course then
            label(panel,28,232,879,30,"Автопилот остановится у точки проекта. Затем нажмите F.",17,ice)
            button(panel,28,276,510,42,"Курс к проекту: "..q.projectTitle,function() setCourse(course) end,true)
        else
            label(panel,28,232,879,30,"Точная точка проекта пока недоступна.",17,amber)
        end
    end
    label(panel,28,344,879,30,"Обратный шлюз: безопасный выход, остановитесь и нажмите F.",17,steel)
    button(panel,28,389,425,45,"Курс: Обратный шлюз",function() setCourse(system.byId.gate) end,false,ice)
    button(panel,467,389,425,45,"Курс: Порт",function() setCourse(system.byId.port) end,false,ice)
    local pending=snap.stationPending
    local productionStamp=productionKey(snap)
    refreshMap=function()
        local v=snap.station
        if not v or v.level~=q.level or v.projectId~=q.projectId or v.canProject~=q.canProject or pending~=snap.stationPending or productionStamp~=productionKey(snap) then drawMap() layoutPanels() end
    end
end

local function drawRaidGuide(panel)
    label(panel,28,16,650,38,"Рейд • безопасные маршруты",24,white,bold)
    button(panel,598,18,176,32,"К карте",function() switchPage(nil) end,false,ice)
    label(panel,28,78,880,34,"Шкала — безопасный порт: ремонт и сдача контейнеров.",21,ice,bold)
    button(panel,28,132,425,48,"Курс к Шкале",function() setCourse(system.byId.port) end,true,ice)
    button(panel,469,132,425,48,"Курс к обратным вратам",function() setCourse(system.byId.gate) end,false,ice)
    label(panel,28,203,880,32,"H — возвращение в порт; F у обратных врат — домой.",18,white)
    if system.byId.raidStage then
        label(panel,28,263,880,32,"В рейд вступают отдельно: только после согласия на PvP.",18,amber)
        button(panel,28,314,425,48,"Курс к точке входа",function() setCourse(system.byId.raidStage) end,false,amber)
    end
    label(panel,28,405,880,32,"Контейнеры временные. При гибели или выходе груз теряется.",18,amber)
    label(panel,28,455,880,28,"Открытие карты и выбор курса сами по себе не включают PvP.",16,steel)
    refreshMap=function() end
end
local function drawGuide(panel)
    local region=A.systems[guideRegion]
    local guide=A.guides[guideRegion]
    local here=region==system
    local n,total=A.surveyProgress(snap.p)
    label(panel,28,16,340,38,(n==total and "Атлас собран" or "Атлас открытий").."     "..n.."/"..total,24,white,bold)
    local _,done=A.archiveNext(snap.p)
    button(panel,385,18,185,32,"Архив  "..done.."/3",function() switchPage("archive") end,false,amber)
    button(panel,598,18,176,32,"К карте",function() switchPage(nil) end)
    for i,id in ipairs(A.guideOrder) do
        local title=A.systems[id].name.."    "..progress(id)
        button(panel,28+(i-1)*296,70,288,44,title,function() switchPage(id) end,id==guideRegion)
    end
    local zone=region.id=="rune" and "Коридоры защищены  •  P3/P4 PvP" or region.peaceful and "Защищённые маршруты" or "Безопасная зона у порта"
    label(panel,28,128,880,24,A.galaxies[region.galaxy].name.."    /    "..zone.."    /    Порт «"..region.byId.port.name.."»",16,ice,bold)
    local intro=region.id=="rune" and "Ковчег принимает отчёты. Только в P3/P4 игроки могут атаковать друг друга." or guide.intro
    label(panel,28,155,880,30,intro,16,white)
    local distances={}
    for i,place in ipairs(guide.places) do
        local site=region.byId[place.id]
        local visited=snap.p.visits and snap.p.visits[place.id]
        local card=box(panel,28+(i-1)*446,199,434,233,shade)
        local c=visited and ice or amber
        box(card,0,0,434,3,c)
        label(card,18,14,230,24,visited and "ОТКРЫТО" or "НАЙТИ",14,c,bold)
        local distance=label(card,242,14,174,24,region.name,15,white,mono,right)
        if here then distances[site]=distance end
        label(card,18,45,398,32,site.name,24,white,bold)
        label(card,18,80,398,22,place.title,16,ice,bold)
        local clue=visited and place.note or site.desc
        label(card,18,105,398,60,clue,16,white).TextWrapped=true
        if here then
            local go=button(card,18,173,398,44,"Курс  •  "..site.name,function() setCourse(site) end,not visited)
            if visited then go.BackgroundColor3=edge end
        else
            label(card,18,173,398,44,"Система "..region.name.."   /   "..site.tag,15,steel)
        end
    end
    local loom=here and optionalLoom(snap)
    local loomButton
    if here then
        label(panel,28,446,loom and 550 or 880,28,"Подлетите к объекту и замедлитесь до "..A.surveySpeed.." м/с. Автопилот остановится сам.",loom and 14 or 17,white,bold).TextWrapped=loom~=nil
        label(panel,28,478,550,24,"X   Тормозите вручную      /      F   Взаимодействуйте после открытия",15,steel)
        local _,observed=A.neutralNext(snap.p)
        if loom then
            loomButton=button(panel,612,436,296,34,"",function()
                if optionalLoom(snap)==loom then setCourse(loom.site) end
            end,false,amber)
        end
        button(panel,612,474,296,30,"Пыль и следы  "..observed.."/2",function() switchPage("neutralNotes") end,false,amber)
    else
        local leg=A.surveyLeg(snap.p,guideRegion,guide.places[1].id)
        label(panel,28,447,550,26,"Вы в системе "..system.name.."    /    Далее  •  "..leg.name,17,white,bold)
        local action=leg.id=="lab" and "Получить ключ" or leg.id=="jade" and "Изучить облака" or "Перейти в другую систему"
        label(panel,28,477,550,24,"F   "..action.."    /    L   Следующий участок",15,white)
        button(panel,612,453,296,48,"Курс  •  "..leg.name,function() setCourse(leg) end,true)
    end
    refreshMap=function()
        if A.surveyProgress(snap.p)~=n or (here and optionalLoom(snap) or false)~=(loom or false) then switchPage(guideRegion) return end
        if loomButton then loomButton.Text="Архив • "..lengthText((loom.pos-snap.pos).Magnitude).." / "..loom.seconds.." с / +"..loom.reward.." кр." end
        for site,row in pairs(distances) do
            row.Text=lengthText((site.pos-snap.pos).Magnitude)
        end
    end
end

local function drawJobs(panel)
    local p=snap.p
    label(panel,28,16,540,38,"ЖУРНАЛ  /  ПОРУЧЕНИЯ",24,white,bold)
    button(panel,598,18,176,32,"К карте",function() switchPage(nil) end,false,ice)
    local visible=0
    for i,row in ipairs(A.factionContracts) do
        local state=A.factionState(p,row)
        if state=="done" then continue end
        local y=70+visible*45
        visible+=1
        label(panel,28,y,670,24,row.faction.."  /  "..row.title.."  •  "..A.factionProgress(p,row).."/"..row.goal,16,white,bold)
        local hint=state=="rep" and "Реп. "..p.rep[row.faction].."/"..row.rep or state=="prereq" and row.hint
            or row.kind=="route" and A.fieldHint(p) or state=="goal" and row.hint or "К сдаче"
        label(panel,28,y+22,670,19,row.objective.."  •  "..hint,13,steel)
        button(panel,735,y,172,40,pinTitle(row,i),function() togglePin(row) switchPage("jobs") end,false,ice)
        line(panel,y+42,880)
    end
    if visible==0 then label(panel,28,70,880,30,"Все фракционные поручения выполнены",18,ice) end
    local nextRow,done=A.archiveNext(p)
    button(panel,28,440,355,44,"Архив маршрутов  •  "..done.."/3",function() switchPage("archive") end,false,amber)
    label(panel,398,442,300,40,"Закрепление не меняет курс. Сдача — в порту.",14,steel).TextWrapped=true
    button(panel,705,440,202,44,"Помощь пилоту",function() switchPage("help") end,false,ice)
    local seq=snap.seq
    refreshMap=function()
        if snap.seq~=seq then switchPage("jobs") end
    end
end

local function drawHelp(panel)
    local p=snap.p
    label(panel,28,16,530,38,"ПОМОЩЬ ПИЛОТУ",24,white,bold)
    button(panel,598,18,176,32,"К задачам",function() switchPage("jobs") end,false,ice)
    local body=box(panel,28,70,880,430,ink,1)
    drawLessons(body,p,880,76,0,17,function() switchPage("help") end)
    local seq=snap.seq
    refreshMap=function()
        if snap.seq~=seq then switchPage("help") end
    end
end
local function drawArchive(panel)
    local p=snap.p
    local nextRow,done=A.archiveNext(p)
    label(panel,28,16,510,38,"ЗАБЫТЫЕ МАРШРУТЫ     "..done.."/3",24,white,bold)
    button(panel,598,18,176,32,"К атласу",function() switchPage(system.id) end,false,ice)
    for i,row in ipairs(A.archiveTrail) do
        local y=68+(i-1)*114
        local read=p.completed[A.archiveKey(row)]
        local color=read and ice or nextRow==row and amber or steel
        local card=box(panel,28,y,880,98,shade)
        box(card,0,0,3,98,color)
        label(card,17,7,680,28,i.."  •  "..row.name.."   /   "..A.systems[row.system].name,19,color,bold)
        if not read then button(card,704,7,158,28,pinTitle(row,i),function() togglePin(row) switchPage("archive") end,false,ice) end
        label(card,17,37,850,52,read and row.lore or nextRow==row and row.clue or "Раскроется после предыдущей записи",16,white).TextWrapped=true
    end
    local fieldCount=A.fieldProgress(p)
    if p.completed[A.civilRelay.receipt] then
        label(panel,28,405,fieldCount>0 and 675 or 880,23,"✓ Связь с Артелью  •  "..A.civilRelay.log,14,ice)
    end
    if fieldCount>0 then
        button(panel,710,405,198,23,"Полевые записи  •  "..fieldCount.."/3",function() switchPage("fieldNotes") end,false,ice)
    end
    if nextRow then
        local site=A.surveyLeg(p,nextRow.system,nextRow.id)
        local hint=site.id==nextRow.id and "X   остановитесь у метки   /   F сканирование" or "Следующий участок  •  "..site.name
        label(panel,28,440,550,42,hint,15,white,bold).TextWrapped=true
        button(panel,612,438,296,48,"Курс  •  "..site.name,function() send("archiveRoute") UI.toggleMap() end,true)
    else
        label(panel,28,440,880,42,"Архив собран  •  записи доступны в любой момент",18,ice,bold)
    end
    refreshMap=function()
        local _,current=A.archiveNext(snap.p)
        if current~=done or A.fieldProgress(snap.p)~=fieldCount then switchPage("archive") end
    end
end

local function drawFieldNotes(panel)
    local p=snap.p
    local count=A.fieldProgress(p)
    label(panel,28,16,540,38,"ПОЛЕВЫЕ ЗАПИСИ     "..count.."/3",24,white,bold)
    button(panel,598,18,176,32,"← Архив маршрутов",function() switchPage("archive") end,false,ice)
    local records=box(panel,28,70,880,336,ink,1)
    fieldRecords(records,p,880,112,17)
    label(panel,28,440,880,42,"Записи остаются после сдачи Полевого атласа.",18,ice,bold)
    refreshMap=function()
        if A.fieldProgress(snap.p)~=count then switchPage("fieldNotes") end
    end
end

local function drawNeutralNotes(panel)
    local p=snap.p
    local nextRow,done=A.neutralNext(p)
    label(panel,28,16,540,38,"Пыль и следы  "..done.."/2",24,white,bold)
    button(panel,598,18,176,32,"К атласу",function() switchPage(system.id) end,false,ice)
    label(panel,28,58,880,36,"Два образца, одна история: сравните природные камни и обломки. Награда — запись в журнале.",16,white).TextWrapped=true
    for i,row in ipairs(A.neutralNotes) do
        local card=box(panel,28,104+(i-1)*153,880,140,shade)
        local read=p.completed[row.receipt]
        local color=read and ice or nextRow==row and amber or steel
        box(card,0,0,3,140,color)
        label(card,17,7,850,30,row.name.."  /  "..A.systems[row.system].name,20,color,bold)
        label(card,17,44,846,84,read and row.lore or nextRow==row and row.clue or "Откроется после первого наблюдения.",17,white).TextWrapped=true
    end
    if nextRow and nextRow.system==system.id then
        label(panel,28,429,550,64,"Ориентир не ведёт на автопилоте. Подлетите, остановитесь, F — начать наблюдение; после таймера F — записать.",16,white).TextWrapped=true
        button(panel,612,438,296,48,neutralTracking and "Скрыть ориентир" or "Показать ориентир",function()
            neutralTracking=not neutralTracking
            UI.toggleMap()
        end,true,amber)
    elseif nextRow then
        label(panel,28,438,880,48,"Следующая система: "..A.systems[nextRow.system].name..". Перейдите обычным курсом; ориентир доступен на месте.",18,white).TextWrapped=true
    else
        label(panel,28,438,880,48,"Оба наблюдения сохранены. Вывод: обломки каравана отличаются от природного поля Таласа.",18,ice,bold).TextWrapped=true
    end
    refreshMap=function()
        local _,current=A.neutralNext(snap.p)
        if current~=done then switchPage("neutralNotes") end
    end
end

drawMap=function()
    refreshMap=nil
    local prior=mapScroll and mapScroll.CanvasPosition
    overlay:ClearAllChildren()
    mapScroll=nil
    if not mapOpen then return end
    mapScroll=menuViewport(overlay)
    if prior then mapScroll.CanvasPosition=prior end
    local panel=box(mapScroll,0,0,936,528,ink,.025)
    mapPanel=panel
    mapScale=Instance.new("UIScale",panel)
    button(panel,793,18,116,32,"Закрыть  M",function() UI.toggleMap() end)
    if guideRegion then
        if guideRegion=="raidEntry" or guideRegion=="raidArena" then drawRaidConfirm(panel,guideRegion) elseif guideRegion=="settlementEntry" or guideRegion=="settlementArena" then drawSettlementConfirm(panel,guideRegion) elseif guideRegion=="outlands" and inOutlands(snap) then drawSettlementGuide(panel) elseif inRaid(snap) and guideRegion==system.id then drawRaidGuide(panel) elseif guideRegion=="archive" then drawArchive(panel) elseif guideRegion=="fieldNotes" then drawFieldNotes(panel) elseif guideRegion=="neutralNotes" then drawNeutralNotes(panel) elseif guideRegion=="jobs" then drawJobs(panel) elseif guideRegion=="help" then drawHelp(panel) else drawGuide(panel) end
        refreshMap()
        return
    end
    if signalsOpen and system.id=="nacre" then
        label(panel,28,16,490,38,"Сигналы  /  Нейра",23,white,bold)
        button(panel,575,18,200,32,"К карте",function() switchPage(nil) end)
        local q=snap.p.survey
        local now=snap.now
        local fresh=q.window==A.window(now)
        local left=60-(fresh and q.paid or 0)
        label(panel,28,60,870,24,"Лимит находок   "..left.." / 60 кр.     •     Обновление через "..math.ceil((900-now%900)/60).." мин     •     "..(q.coupon and "Скидка 60 кр." or "Образцы  "..q.samples.."/3"),16,ice)
        local rows={}
        for i,row in ipairs(A.signals) do
            local y=90+89*(i-1)
            local done=fresh and q.found[row.id]
            local color=done and steel or i>=3 and red or amber
            label(panel,28,y,670,26,"Риск "..i.."    /    "..row.site.name.."    •    "..row.label,18,color,bold)
            local extra=({"Проход к Гавани","Ремонт брони","Журнал и образец","Запись и два образца"})[i]
            label(panel,28,y+30,660,22,done and row.log or (extra.."     •     "..A.duration(snap.p,row).." с     •     +"..math.min(left,row.credits).." кр."),15,white)
            if A.available(row,now) then
                rows[i]=button(panel,692,y+6,214,44,"",function() setCourse(row.site) end,false,color)
            else
                label(panel,684,y+7,230,38,"Через "..math.ceil((3600-now%3600)/60).." мин",16,steel,bold,center)
            end
            box(panel,28,y+70,880,1,edge)
        end
        label(panel,28,454,879,23,"X   Остановиться     /     F   Сканировать     /     F   Забрать находку",16,white)
        label(panel,28,485,880,22,"Три образца дают скидку на профильный модуль. Риск 0 на защищённых путях.",14,steel)
        refreshMap=function()
            if A.window(now)~=A.window(snap.now) or math.floor(now/60)~=math.floor(snap.now/60) then drawMap() layoutPanels() return end
            for i,control in pairs(rows) do control.Text="Курс  •  "..lengthText((A.signals[i].pos-snap.pos).Magnitude) end
        end
        refreshMap()
        return
    end
    label(panel,28,16,337,38,system.name.."    /    Карта системы",23,white,bold)
    if system.id=="nacre" then
        button(panel,371,18,175,32,"Сигналы  1–4",function() signalsOpen=true drawMap() layoutPanels() end,false,amber)
    elseif system.id==A.bossChallenge.system then
        local done=snap.p.completed[A.bossChallenge.receipt]
        local ready=A.bossEligible(snap.p)
        button(panel,371,18,175,32,done and "Элита закрыта" or ready and "P4: отряд → Арбитр" or "Элита: защита 250+",function()
            if ready and not done then setCourse(A.bossChallenge.site) end
        end,false,ready and red or steel)
    end
    local book=button(panel,562,18,123,32,"",function() switchPage(system.id) end,false,ice)
    if not inOutlands(snap) and not inRaid(snap) then button(panel,690,18,84,32,"Задачи",function() switchPage("jobs") end,false,ice) end
    local shared=label(panel,24,54,405,20,"",13,blue,bold)
    local chart=box(panel,24,78,405,405,shade)
    for i=1,8 do
        box(chart,i*45,0,1,405,edge,.49)
        box(chart,0,i*45,405,1,edge,.49)
    end
    local metresPerPixel=16*A.spacing
    local function project(pos)
        return math.clamp(181+pos.X/metresPerPixel,12,393),math.clamp(256+pos.Z/metresPerPixel,12,393)
    end
    if system.id=="nacre" then
        for i,row in ipairs(A.signals) do
            if A.available(row,snap.now) then
                local x,y=project(row.pos)
                local d=math.max(30,2*A.patrols[row.zone].r/metresPerPixel)
                box(chart,x-d/2,y-d/2,d,d,red,.78)
                if i==2 or i==4 then
                    button(chart,x-13,y-13,27,27,"!"..i,function() setCourse(row.site) end,false,amber)
                end
            end
        end
        if snap.p.survey.pass>snap.now then
            for j=1,7 do
                local x,y=project(A.byId.rift.pos*(j/8))
                box(chart,x-2,y-2,4,4,ice)
            end
        end
    end
    for _,pirates in ipairs(A.patrols) do
        if pirates.optional and pirates.system==system.id then
            local x,y=project(pirates.pos)
            local d=math.max(32,2*pirates.r/metresPerPixel)
            local left,top=math.clamp(x-d/2,0,405-d),math.clamp(y-d/2,0,405-d)
            local threatColor=pirates.risk==2 and amber or red
            box(chart,left,top,d,d,threatColor,pirates.risk==4 and .62 or .82)
            local pvp=system.id=="rune" and pirates.risk>=3
            button(chart,math.clamp(x-16,0,pvp and 347 or 373),math.clamp(y-12,0,381),pvp and 58 or 32,24,pvp and ("P"..pirates.risk.." PvP") or "P"..pirates.risk,function() setCourse(pirates.site) end,false,threatColor)
            label(chart,math.clamp(x-48,0,309),math.clamp(y+13,0,386),96,19,pirates.name,12,threatColor,bold,center)
        end
    end
    local rows={}
    label(panel,26,489,406,20,system.id=="rune" and "P3–4 PvP • игроки могут атаковать • H уход" or "Ромб • вы  /  P3–4: усиленный корабль",14,amber)
    for i,site in ipairs(system.sites) do
        local c=site.to and amber or (site.id=="rift" or site.id=="wreck") and red or ice
        local px,py=project(site.pos)
        if site.id=="settlementGate" then py=math.min(py,372) end
        local function go() setCourse(site) end
        button(chart,px-13,py-13,27,27,tostring(i),go,false,c)
        label(chart,math.clamp(px-47,0,310),py+13,94,19,site.name,13,c,bold,center)
        local rowStep=#system.sites>=10 and 43 or #system.sites>8 and 48 or 54
        local top=62+(i-1)*rowStep
        rows[i]=label(panel,451,top,357,25,"",16,c,bold)
        local unlocked=site.to and snap.p.seen.lab and (not site.key or snap.p.seen[site.key])
        local desc=unlocked and ("Открыт переход  →  "..A.systems[site.to].name) or site.desc
        if site.to=="rune" then desc=unlocked and "Открыто: Руна  •  P3/P4 PvP" or "Нужен Нефрит  •  Руна: P3/P4 PvP" end
        if site.id=="settlementGate" and settlementEnabled(snap) then desc=snap.stationAvailable and "Вход только после подтверждения" or stationReason(snap.station.gateReason) end
        if site.id=="raidGate" and raidEnabled(snap) then desc=snap.raidAvailable and (repeatRaid(snap) and "Рейд • вход с подтверждением" or "Первый рейд • вход с подтверждением") or "Открывается после C10" end
        if (inOutlands(snap) or inRaid(snap)) and site.id=="gate" then desc="Безопасный обратный переход • F" end
        label(panel,451,top+24,360,20,desc,13,steel)
        button(panel,816,top+4,93,36,"Курс",go,i==selected)
        box(panel,451,top+rowStep-3,458,1,edge)
    end
    local rareId,rareStage=snap.rareEvent,snap.rareStage
    local rareRow=A.rareEvents[rareId or 0]
    local rareButton
    local stationCourse=activeStationCourse(snap)
    local commissioning=productionPoint(snap)
    local productionStamp=productionKey(snap)
    if rareRow then
        local dest=rareStage=="return" and system.byId[rareRow.retreat] or rareRow.site
        rareButton=button(panel,450,496,451,24,"",function() setCourse(dest) end,false,amber)
    elseif stationCourse then
        local px,py=project(stationCourse.pos)
        local dot=box(chart,px-4,py-4,8,8,amber)
        dot.Rotation=45
        button(panel,450,496,451,24,(commissioning and "Ввод: " or "Проект: ")..stationCourseTitle(snap,stationCourse).." • курс",function() setCourse(stationCourse) end,true,amber)
    elseif commissioning then
        local px,py=project(commissioning.pos)
        local dot=box(chart,px-4,py-4,8,8,amber)
        dot.Rotation=45
        label(panel,450,496,451,24,"Ввод модуля • следуйте янтарной метке",14,amber)
    else
        label(panel,450,500,451,17,"Автопилот   /   ручное управление отменяет маршрут",13,steel)
    end
    local ship=box(chart,0,0,10,10,amber)
    ship.Rotation=45
    refreshMap=function()
        if rareId~=snap.rareEvent or rareStage~=snap.rareStage or stationCourse~=activeStationCourse(snap) or productionStamp~=productionKey(snap) then drawMap() layoutPanels() return end
        if rareButton then
            rareButton.Text=rareStage=="return" and ("СДАТЬ  •  "..system.byId[rareRow.retreat].name) or (rareRow.name.."  •  курс  /  "..math.ceil((snap.rareSeconds or 0)/60).." мин")
        end
        local x,y=project(snap.pos)
        ship.Position=off(x-5,y-5)
        book.Text=inOutlands(snap) and "L   Проект" or inRaid(snap) and "L   Рейд" or "L   Атлас    "..progress()
        local waypoint=system.byId[snap.waypointSite]
        shared.Text=waypoint and (snap.waypointSeconds or 0)>0 and ("Метка системы: "..waypoint.name.."  •  "..snap.waypointSeconds.." с") or ""
        for i,site in ipairs(system.sites) do
            local check=snap.p.visits and snap.p.visits[site.id] and "   •   открыто" or ""
            rows[i].Text=i.."   "..site.name.."   /   "..lengthText((site.pos-snap.pos).Magnitude)..check
        end
    end
    refreshMap()
end

local function drawPost(panel,back,chronicle)
    local p=snap.p
    local q=p.postal
    local step=q.step
    local row=Chapter.postStop(p)
    local sys=A.systems[row.system]
    local site=sys.byId[row.site]
    local done=step==6
    label(panel,26,12,382,38,"ПОЧТА ОБЛАКОВ     "..step.." / 6",24,white,bold)
    button(panel,411,15,145,36,"Право на проход",chronicle,false,ice)
    button(panel,566,15,192,36,"Архив Палаты 7",back,false,ice)
    button(panel,776,15,134,36,"Закрыть  K",UI.ward)
    line(panel,64,936)
    label(panel,26,83,280,24,"ПАМЯТНЫЕ ВЕЩИ",14,ice,bold)
    if step==0 then label(panel,26,124,290,24,"Пока нет записей",16,steel) end
    for i=1,step do
        local item=Chapter.post[i]
        label(panel,26,119+(i-1)*47,310,30,item.id.."   "..item.unique,15,white)
    end
    label(panel,26,422,301,25,"Баланс   /   "..p.credits.." кр.",17,ice,bold)
    label(panel,26,452,310,25,A.reserved(p)>0 and "Под накладную занято 2 т" or "Свободно   /   "..(A.stats(p).hold-A.cargo(p)).." т",15,steel)
    box(panel,342,83,1,405,edge)
    label(panel,369,82,536,24,sys.name.."    /    "..site.name.."    •    "..(done and "Письмо" or row.id.."    +"..row.reward.." кр."),15,ice,bold)
    label(panel,369,118,540,36,done and (q.branch=="mailbox" and "Доска обмена открытками" or "Личная папка в архиве") or row.title,23,white,bold)
    local cost,income=Chapter.invoice(p)
    local copy={
        "После переклички слышен ещё один звук. Почтальон просит узнать его по записи.\n\n«Десять голосов. Динь. Тишина». Что прозвучало после голосов?",
        "Павильону Прилива нужны две батареи. Своя партия займёт 2 т и обойдётся в "..cost.." кр. При сдаче вы получите "..income.." кр. за товар.\n\nАртель перевезёт груз бесплатно. Выручка останется у перевозчика.",
        "Звон павильона совпадает с записью. Передайте накладную на две батареи. "..(q.mode=="own" and "За груз начислят "..income.." кр. и освободят 2 т." or "За груз получит деньги Артель.").." Награда за поручение начисляется отдельно.",
        "В облаках отразились две строки. В каком порядке их прочитать?\n\n02 — только номер ящика\n01 — не пишите имён",
        "Поселение примет любой из договоров. Артель откроет каталог номеров без имён. Спектр будет доставлять письма по личному приглашению.\n\nПосле подписи договор изменить нельзя.",
        "Совет Ковчега ждёт договор. "..(q.branch=="mailbox" and "В Приливе появится доска обмена открытками." or "В Эхе появится личная папка для писем.").." Передайте печать и получите ответ из поселения.",
    }
    local here=Chapter.here(p,row,snap.mode,snap.pos)
    local body=done and (here and "«"..Chapter.letter(p).."»\n\nПоселение хранит вашу переписку." or "Договор принят. Здесь можно снова прочесть ответ из поселения.") or copy[step+1]
    label(panel,369,162,528,145,body,17,white).TextWrapped=true
    local function act(x,w,text,code,primary)
        button(panel,369+x,392,w,46,text,function() send("postal",(step+1)*10+code) end,primary)
    end
    if not here then
        local nextStop=system.byId[Chapter.nextSite(p,row)]
        if snap.mode=="surface" then
            label(panel,369,353,522,30,"H   Взлетите на орбиту, затем откройте K",16,amber,bold)
        else
            label(panel,369,340,530,27,nextStop.to and "На месте нажмите F, затем снова откройте K" or "В пункте назначения откройте K",16,amber)
            button(panel,369,392,526,46,"Курс  •  "..nextStop.name,function() UI.ward() send("postalRoute",step+1) end,true)
        end
    elseif not done then
        if step==0 then
            act(0,164,"Голос",1) act(178,164,"Звон",2) act(356,164,"Ветер",3)
        elseif step==1 then
            if p.credits>=cost and A.stats(p).hold-A.cargo(p)>=2 then act(0,253,"Своя  /  −"..cost.." кр.",1)
            else label(panel,369,392,253,46,"Нужно 2 т и "..cost.." кр.",16,amber) end
            act(266,260,"Артель  /  бесплатно",2,true)
        elseif step==2 then act(0,526,"Сверить звон и сдать накладную",0,true)
        elseif step==3 then act(0,253,"01  →  02",1) act(266,260,"02  →  01",2)
        elseif step==4 then act(0,253,"Артель  /  Каталог",1) act(266,260,"Спектр  /  Приглашения",2)
        else act(0,526,"Вручить договор совету",0,true) end
    end
    label(panel,369,451,530,57,snap.message or "",15,amber).TextWrapped=true
end

local function drawChronicle(panel,back)
    local p,c=snap.p,A.chronicle
    local stage=A.chronicleStage(p)
    button(panel,566,15,192,36,"К Почте облаков",back,false,ice)
    button(panel,776,15,134,36,"Закрыть  K",UI.ward)
    label(panel,26,12,525,38,"ПРАВО НА ПРОХОД",24,white,bold)
    line(panel,64,936)
    local body={
        "В журнале Ковчега стоит «проход закрыт». В накладной рейса Пепла тот же путь отмечен открытым. Дозор подозревает подлог, Артель — ошибку записи. Кто прав?",
        "В Линзе сохранились две независимые выписки. Технический журнал: предупреждение о погоде, срок 12 часов. Накладная: рейс прошёл позже срока. Сверьте один источник с другим.",
        "Установлено: срок исчез из копии. Запись не доказывает умышленного нарушения этим экипажем. Это не оправдывает другие нападения. Что сделать с исправлением?",
        p.completed[c.amend] and c.finalAmend or c.finalRecord,
    }
    local names={"Расхождение","Сверка источников","Исправление","Архив • завершено"}
    for i,name in ipairs(names) do
        label(panel,26,92+(i-1)*76,300,42,(i<stage and "✓  " or i==stage and "◆  " or "·  ")..name,18,i<=stage and ice or steel,bold).TextWrapped=true
    end
    box(panel,342,83,1,405,edge)
    local row=c.steps[stage]
    label(panel,369,82,536,30,row and (A.systems[row.system].name.." / "..A.systems[row.system].byId[row.site].name) or "Запись сохранена",18,ice,bold)
    label(panel,369,122,530,162,body[stage] or "Завершите Палату 7.",18,white).TextWrapped=true
    label(panel,369,295,530,54,"Без платы и награды. Курс не меняется. Выбор окончателен.",15,steel).TextWrapped=true
    if stage==4 then return end
    if not A.chronicleHere(p,snap.mode,snap.pos,snap.speed or 0,snap.nav) then
        label(panel,369,367,530,68,stage==2 and "Подлетите к Линзе, остановитесь X и вновь откройте K." or "Стыкуйтесь в указанном порту и вновь откройте K.",17,amber).TextWrapped=true
    elseif stage==1 then
        button(panel,369,424,528,50,"Принять поручение",function() send("chronicle",1) end,true)
    elseif stage==2 then
        button(panel,369,424,258,50,"Сверить журнал",function() send("chronicle",2) end,true)
        button(panel,640,424,257,50,"Сверить накладную",function() send("chronicle",3) end,true)
    elseif stage==3 then
        button(panel,369,424,258,50,"Исправить правило",function() send("chronicle",4) end,true)
        button(panel,640,424,257,50,"Сохранить доказательство",function() send("chronicle",5) end,true)
    end
end
local function drawWard()
    local prior=mapScroll and mapScroll.CanvasPosition
    overlay:ClearAllChildren()
    mapScroll=menuViewport(overlay)
    if prior then mapScroll.CanvasPosition=prior end
    local p=snap.p
    local c=p.chapter2
    local panel=box(mapScroll,0,0,936,528,ink,.035)
    mapPanel=panel
    mapScale=Instance.new("UIScale",panel)
    box(panel,0,0,5,66,ice)
    if c.done.C10 then
        if chronicleOpen then
            drawChronicle(panel,function() chronicleOpen=false postOpen=true drawWard() end)
            layoutPanels()
            return
        end
        if postOpen then
            drawPost(panel,function() postOpen=false drawWard() end,function() chronicleOpen=true drawWard() end)
            layoutPanels()
            return
        end
        button(panel,555,15,202,36,"Почта облаков",function() postOpen=true drawWard() end,false,ice)
    end
    label(panel,26,12,370,38,"ПАЛАТА  7",25,white,bold)
    local n=0
    local available={}
    for _,row in ipairs(Chapter.list) do
        if c.done[row.id] then n+=1 end
        if Chapter.active(p,row) then table.insert(available,row) end
    end
    if n==10 then archive=true end
    label(panel,204,16,420,32,(n==10 and "Хранитель имён" or "Архив Ковчега").."    /    "..n.." из 10",15,ice,bold)
    button(panel,776,15,134,36,"Закрыть  K",UI.ward)
    line(panel,64,936)
    button(panel,25,81,146,34,"Активные",function() archive=false chosen=nil drawWard() end,not archive)
    button(panel,179,81,146,34,"Архив",function() archive=true chosen=nil drawWard() end,archive)
    local rows=available
    if archive then
        rows={}
        for _,row in ipairs(Chapter.list) do if c.done[row.id] then table.insert(rows,row) end end
    end
    local selectedRow=rows[1]
    for _,row in ipairs(rows) do if row.id==chosen then selectedRow=row end end
    chosen=selectedRow and selectedRow.id
    for i,row in ipairs(rows) do
        local text=(c.tracked==row.id and "◆  " or "")..row.title
        button(panel,25,126+(i-1)*36,300,32,text,function() chosen=row.id drawWard() end,row==selectedRow)
    end
    box(panel,345,79,1,421,edge)
    local function prose(y,h,txt,col)
        local l=label(panel,372,y,525,h,txt,16,col or white)
        l.TextWrapped=true
        return l
    end
    if not selectedRow then
        prose(105,86,p.sail and "Здесь появятся записи по мере выполнения заданий." or "Установите Гелиопарус в Ковчеге после экспедиции «Три огня». Клавиша J открывает её маршрут.",ice)
        layoutPanels()
        return
    end
    local row=selectedRow
    local id=row.id
    local sys=A.systems[row.system]
    local progress=Chapter.progress(p,row)
    label(panel,372,81,536,28,sys.name.."    /    "..sys.byId[row.site].name..(progress~="" and "    ·    "..progress or ""),15,ice,bold)
    label(panel,372,118,530,36,row.title,25,white,bold)
    prose(157,74,row.objective,steel)
    box(panel,372,239,525,1,edge)
    local reward=row.reward>0 and ("     +"..row.reward.." кр.") or ""
    label(panel,372,248,528,28,row.unique..reward,16,amber,bold)
    local notes={
        C01="В списке наставницы пустует одна койка, а на полях десять разных имён.",
        C02="Вместо помех слышна считалка. Дети называют друг друга именами деревьев.",
        C03="Диспетчер узнал прозвища. В оранжерее Садов так названы десять деревьев.",
        C04="Проверьте все три секции в любом порядке. В трюме не требуется свободное место.",
        C05="В Приливе купите шёлк или соберите его в Садах. Гавань принимает партии любого размера.",
        C06=c.choice and (c.choice=="artel" and "Хранитель списка — Артель. Пакет для приюта получен." or "Хранитель списка — Дозор. Пакет для приюта получен.") or "Свидетельства из Садов и Гавани собраны. Выбор определит способ переписки. Дозор +1.",
        C07="Наставница вывезла целый класс под именем одного пассажира. Палата 7 — их общий позывной.",
        C08=c.choice=="artel" and "Пакет Линзы доставлен. Семьи подписывают лоскуты для общего панно." or "Пакет Линзы доставлен. Дети выбирают псевдонимы для безопасной переписки.",
        C09=c.choice=="artel" and "Открытое письмо без имён. «Наши деревья снова цветут. Теперь у каждого есть адрес»." or "Запечатанное письмо. «Мы узнали ваши голоса. Пишите под старыми прозвищами».",
        C10=c.choice=="artel" and "В Гавани висит общее панно. Десять семей снова могут писать друг другу." or "В Гавани загораются десять окон. Каждое означает, что семья получила письмо.",
    }
    prose(281,85,notes[id],white)
    if archive then
        prose(399,54,"Запись сохранена    /    Награда получена",ice)
    elseif not Chapter.here(p,row,snap.mode,snap.pos) then
        local nextSite=system.byId[Chapter.nextSite(p,row)]
        local hint=snap.mode=="surface" and "Сначала H для взлёта" or (p.system==row.system and "После прибытия снова откройте K" or "У перехода нажмите F, затем K для следующего курса")
        prose(366,44,hint,steel)
        button(panel,372,427,525,50,"Отслеживать   →   "..nextSite.name,function()
            UI.ward()
            send("wardRoute",row.index)
        end,true)
    elseif id=="C05" then
        button(panel,372,427,525,50,"Открыть рынок",function()
            UI.ward()
            page=6
            dockPage(snap)
        end,true)
    else
        local function act(x,w,text,code,done)
            if done then label(panel,x,424,w,50,text.."  ✓",14,ice,bold,center)
            else button(panel,x,424,w,50,text,function() send("ward",row.index*10+code) end,true) end
        end
        if id=="C06" then
            act(372,255,"Артель",1)
            act(642,255,"Дозор",2)
        elseif c.sections[id] then
            local total=id=="C04" and 3 or 2
            local width=math.floor(537/total)
            for i=1,total do
                act(372+(i-1)*width,width-12,(id=="C04" and "Секция " or "Палата ")..i,i,c.sections[id][tostring(i)])
            end
        else
            local actions={C01="Сверить список",C02="Разделить голоса",C03="Передать копию",C07="Сопоставить записи",C09="Прочесть письмо",C10="Передать подтверждение"}
            act(372,525,actions[id],0)
        end
    end
    layoutPanels()
end

function UI.isUpgradeGraph() return upgradeOpen end
function UI.closeUpgradeGraph() closeUpgradeGraph() end
function UI.ward()
    if snap and snap.mode=="walk" then return end
    if upgradeOpen then closeUpgradeGraph() return end
    if inOutlands(snap) or inRaid(snap) then return end
    if not snap or snap.mode=="down" or (mapOpen and not wardOpen) then return end
    wardOpen=not wardOpen
    mapOpen=wardOpen
    dock.Visible=not wardOpen and snap.mode=="dock"
    flight.Visible=not wardOpen and snap.mode~="dock"
    overlay.Visible=wardOpen
    if wardOpen then
        chosen=snap.p.chapter2.tracked
        postOpen=snap.p.chapter2.done.C10==true
        chronicleOpen=false
        archive=false
        drawWard()
    else
        overlay:ClearAllChildren()
        layoutPanels()
    end
end

function UI.toggleMap(guide)
    if not snap or wardOpen or snap.mode~="space" then return end
    signalsOpen=false
    mapOpen=not mapOpen
    guideRegion=mapOpen and guide and system.id or nil
    drawMap()
    overlay.Visible=mapOpen
    flight.Visible=not mapOpen
    layoutPanels()
end
function UI.toggleGuide()
    if wardOpen then return end
    if mapOpen and not guideRegion then switchPage(system.id) else UI.toggleMap(true) end
end
function UI.isMap() return mapOpen or UI.isActivity() end
function UI.isActivity() return UI.activity~=nil and UI.activity.opened end
function UI.closeActivity() if UI.activity then UI.activity:close() end end
function UI.toggleActivity() if UI.activity then UI.activity:toggle() end end
-- This is display-only, not a command, and is invalid outside the visible shipyard.
function UI.shipyardPreview()
    if snap and snap.mode=="dock" and page==3 and dock.Visible and not mapOpen and shipyardChoice~=snap.p.ship then
        return shipyardChoice,shipyardFit
    end
end
-- N previews a site without changing the route. Temporary markers are
-- eligible only while the matching authoritative objective is still active.
local function validObject(site,s)
    if not site or not site.index or system.courses[site.index]~=site then return false end
    if site.stationProject then
        return activeStationCourse(s)==site
    elseif site.archive then
        local row=A.archiveNext(s.p)
        return row~=nil and row.system==system.id and row.site==site
    elseif site.rare then
        local row=A.rareEvents[s.rareEvent or 0]
        return row~=nil and row.system==system.id and row.site==site
            and s.rareStage~="return" and (s.rareSeconds or 0)>0 and not s.p.completed["rare:"..row.id]
    end
    return system.sites[site.index]==site
end
local function courseChoice()
    if object and validObject(object,snap) then return object end
    return system.courses[selected]
end
function UI.go()
    if not snap or mapOpen or snap.mode~="space" then return end
    if object and object.index and not validObject(object,snap) then return end
    local site=courseChoice()
    if site and (not (site.archive or site.rare or site.stationProject) or validObject(site,snap)) then send("nav",site.index) end
end

-- The navigator only sees charted sites and the next surface objective.
local function displayObject()
    hud.detail.Visible=object~=nil
    if not object then return end
    local distance=(snap.pos-object.pos).Magnitude
    hud.objectName.Text=object.name.."   ·   "..lengthText(distance)
    hud.objectTag.Text=object.id=="port" and "СТАНЦИЯ   /   РЫНОК" or object.tag
    if object.index then
        if not snap.pvp and A.sharedWaypoint(snap.p,system,object) then
            hud.objectTag.Text=(object.id=="port" and "ПОРТ" or object.tag).."  •  G Курс  •  Q Метка"
        else
            hud.objectTag.Text..="    •    G   Курс"
        end
    end
    hud.objectUse.Text=distance<=object.radius and (object.id=="settlementGate" and settlementEnabled(snap) and "Условия входа" or object.id=="port" and "Стыковка" or "Взаимодействовать") or "Проложить курс"
    if inOutlands(snap) and object.id=="port" then hud.objectTag.Text="ЛИЧНАЯ СТАНЦИЯ" end
end
-- A chart marker may be distant. Reject off-screen and hidden sites before cycling.
local function projected(cam,site)
    local point,onScreen=cam:WorldToViewportPoint(site.pos)
    if not onScreen or point.Z<=0 then return end
    if snap.mode=="space" then
        local origin=cam.CFrame.Position
        local ray=site.pos-origin
        for _,other in ipairs(system.sites) do
            if other==site or not other.solid then continue end
            local d=other.pos-origin
            local t=math.clamp(d:Dot(ray)/math.max(.001,ray:Dot(ray)),0,1)
            if (d-ray*t).Magnitude<other.solid then return end
        end
        if site.id~="port" and workspace:FindFirstChild("Haven") then
            local params=RaycastParams.new()
            params.FilterType=Enum.RaycastFilterType.Include
            params.FilterDescendantsInstances={workspace.Haven}
            -- On very long lines of sight only the segment near Haven can hit its geometry.
            if ray.Magnitude>12000 then
                local axis=ray.Unit
                local start=math.clamp(-origin:Dot(axis)-500,0,ray.Magnitude-1000)
                origin,ray=origin+axis*start,axis*1000
            end
            if workspace:Raycast(origin,ray,params) then return end
        end
    end
    local screen=Vector2.new(point.X,point.Y)
    return (screen-cam.ViewportSize*.5).Magnitude,screen
end
function UI.shareWaypoint()
    if not snap or mapOpen or snap.mode~="space" or snap.pvp or not A.sharedWaypoint(snap.p,system,object) then return end
    if projected(workspace.CurrentCamera,object) then send("waypoint",object.index) end
end
local objectFocus
function UI.pickObject()
    if not snap or mapOpen or (snap.mode~="space" and snap.mode~="surface") then return end
    local cam=workspace.CurrentCamera
    if snap.mode=="surface" then
        object=nil
        local beacon=A.beacons[snap.p.beacons+1]
        if system.id=="rune" then
            if beacon then object={name=beacon.name,pos=beacon.pos,tag="МАЯК   /   ДО 72 М",radius=72,beacon=true} end
        else
            object={name="Образец",pos=A.surface+A.samples[snap.sample],tag="КРИСТАЛЛ",radius=66,sample=true}
        end
        if object and not projected(cam,object) then object=nil end
    else
        local choices={}
        local function add(site)
            local score,screen=projected(cam,site)
            if score then table.insert(choices,{site=site,score=score,screen=screen}) end
        end
        for _,site in ipairs(system.sites) do
            if site.id~="rift" and site.id~="wreck" then add(site) end
        end
        -- Match the active marker presentation; don't reveal a closed or
        -- distant optional objective merely because it exists in the atlas.
        local function addMarker(row)
            local site=row and row.site
            if validObject(site,snap) and ((site.pos-snap.pos).Magnitude<1300 or selected==site.index) then add(site) end
        end
        addMarker(A.archiveNext(snap.p))
        addMarker(A.rareEvents[snap.rareEvent or 0])
        local stationCourse=activeStationCourse(snap)
        if stationCourse and validObject(stationCourse,snap) then add(stationCourse) end
        table.sort(choices,function(a,b)
            if a.score==b.score then return a.site.index<b.site.index end
            return a.score<b.score
        end)
        local closest=choices[1]
        if closest then
            -- Re-aiming at another marker starts a fresh selection; cycle only its close screen neighbours.
            local cluster={closest}
            local radius=math.max(12,math.min(cam.ViewportSize.X,cam.ViewportSize.Y)*.06)
            for i=2,#choices do
                if (choices[i].screen-closest.screen).Magnitude<=radius then table.insert(cluster,choices[i]) end
            end
            local index=1
            if objectFocus==closest.site then
                for i,v in ipairs(cluster) do if v.site==object then index=i%#cluster+1 break end end
            end
            object,objectFocus=cluster[index].site,closest.site
        else
            object,objectFocus=nil,nil
        end
    end
    displayObject()
    if not object then
        hud.toast.Text=snap.mode=="space" and "Нет видимых объектов   /   M   Открыть карту" or "Поверните камеру к маркеру   /   J   Маршрут"
        toastUntil=os.clock()+3
    end
end
local function useObject()
    if not object or mapOpen then return end
    if object.index and not validObject(object,snap) then
        object=nil
        displayObject()
        return
    end
    if (snap.pos-object.pos).Magnitude<=object.radius then
        if object.id=="raidGate" and raidEnabled(snap) then openRaidConfirmation("raidEntry") elseif object.id=="settlementGate" and settlementEnabled(snap) then openSettlementConfirmation("settlementEntry") else send("use") end
    elseif object.beacon then send("expedition")
    elseif object.sample then send("sample")
    elseif object.index then UI.go() end
end
function UI.steering(enabled)
    mouseMode=enabled
    hud.mouse.Text=enabled and "C  Курсор" or "C  Штурвал"
    hud.mouse.BackgroundColor3=enabled and ice or shade
    hud.mouse.TextColor3=enabled and ink or white
end
local function stationWalk(s)
    return A.settlement and A.settlement.walk==true and s and s.station and s.station.walk or nil
end
local function canWalkEnter(s)
    return walkUI.canEnter(s)
end
-- Local camera selection cannot create a room or move the avatar.
function walkUI.views(q)
    local result={}
    if q and q.active==true and q.phase=="active" and type(q.views)=="table" then
        for _,v in ipairs(q.views) do
            if type(v.id)=="string" and type(v.title)=="string" and typeof(v.eye)=="Vector3"
                and typeof(v.target)=="Vector3" and #result<7 then table.insert(result,v) end
        end
    end
    return result
end
function walkUI.current(views)
    for _,v in ipairs(views) do if v.id==walkUI.viewId then return v end end
    return views[1]
end
function UI.stationWalkView()
    if not snap or snap.mode~="walk" or not (walkUI.manage or upgradeOpen) then return end
    return walkUI.current(walkUI.views(stationWalk(snap)))
end
function UI.toggleStationWalkView()
    if not snap or snap.mode~="walk" then return end
    local list=walkUI.views(stationWalk(snap))
    walkUI.manage=not walkUI.manage and #list>0
    send("stationWalkReview",walkUI.manage and 1 or 2)
    walkUI.viewId=walkUI.manage and walkUI.current(list).id or nil
    walkUI.refresh(stationWalk(snap))
end
function UI.exitStationWalk()
    local q=stationWalk(snap)
    if not snap or snap.mode~="walk" or not q or upgradeOpen or walkUI.manage or q.review or q.remaining then return end
    if q.canExit then send("stationWalkExit",1)
    elseif q.nearFactory and (not q.entitlements or q.entitlements.factory==true) then send("stationWalkOrder",q.revision)
    elseif q.nearConsole and (q.amount or 0)>0 then send("stationWalkLoad",q.revision) end
end
function walkUI.refresh(walking)
    local views=walkUI.views(walking)
    if #views==0 then walkUI.manage=false walkUI.viewId=nil end
    local selected=walkUI.manage and walkUI.current(views)
    walkUI.viewId=selected and selected.id or nil
    walkUI.title.Text=walkUI.manage and "УПРАВЛЕНИЕ СТАНЦИЕЙ" or "ЛИЧНАЯ СТАНЦИЯ"
    walkUI.exit.Visible=not walkUI.manage and walking~=nil and not walking.remaining and
        (walking.canExit==true or walking.nearFactory==true or walking.nearConsole and (walking.amount or 0)>0)
    walkUI.toggle.Visible=#views>0
    walkUI.toggle.Text=walkUI.manage and "От первого лица • Tab" or "Управление • Tab"
    local rows=#views>4 and 2 or 1
    walkUI.panel.Size=off(410,walkUI.manage and (144+(rows-1)*38) or 111)
    local y=walkUI.manage and (101+(rows-1)*38) or 68
    walkUI.toggle.Position=off(6,y)
    walkUI.exit.Position=off(walkUI.toggle.Visible and 210 or 80,y)
    walkUI.exit.Size=off(walkUI.toggle.Visible and 194 or 250,35)
    for i,tab in ipairs(walkUI.tabs) do
        local v=views[i]
        tab.Visible=walkUI.manage and v~=nil
        if v then
            tab.Text=v.title
            tab.BackgroundColor3=selected and selected.id==v.id and ice or shade
            tab.TextColor3=selected and selected.id==v.id and ink or white
        end
    end
    local cargo=snap.station and snap.station.tycoon or {}
    local stock=cargo.stock or 0
    local funds=snap.p.credits
    local tonnes=(cargo.batches or 0)*4
    local info=("Склад %d/2  •  Трюм %d т  •  %d кр."):format(stock,tonnes,funds)
    if walking and walking.phase=="loading" then
        walkUI.hint.Text="Подготовка перехода • подождите"
        walkUI.exit.Text="Отменить переход • F"
    elseif walkUI.manage then
        walkUI.hint.Text=info.."\nТолько обзор   •   T — дерево развития"
    elseif not walking or not walking.active then
        walkUI.hint.Text="Ожидание персонажа"
    else
        walkUI.title.Text=info
        local paid=walking.entitlements
        local prices=walking.prices or {}
        local newFactory=paid and not paid.factory and type(prices.factory)=="number"
        local factoryRoute=paid and not paid.factory and (newFactory and ("Янтарная плита — открыть цех • %d кр."):format(prices.factory) or "Цех доступен только в логистическом районе") or "Янтарная линия — к станку"
        if walking.remaining then
            walkUI.exit.Visible=false
            walkUI.hint.Text=("Сборка  •  %.1f с\nОставайтесь %s до подтверждения"):format(walking.remaining,walking.pad=="factory" and "на плите" or "у станка")
        elseif snap.stationPending or cargo.pending then
            walkUI.exit.Visible=false
            walkUI.hint.Text="Подтверждение сохранения • подождите"
        elseif walking.pad and paid then
            walkUI.exit.Visible=false
            local price=prices[walking.pad]
            local hire=walking.pad=="crew1"
            if hire and paid.crew1 and walking.crew then
                walkUI.hint.Text=(walking.crew.name or "Пилот 01").." нанят • корабль не назначен\nКаюта открыта"
            elseif not hire and paid.factory then
                walkUI.hint.Text="Цех открыт • пройдите внутрь к станку\nЗаказ партии: F у консоли"
            elseif type(price)~="number" then
                walkUI.hint.Text="Покупка пока недоступна"
            elseif funds<price then
                walkUI.hint.Text=("Не хватает %d кр. • %s"):format(price-funds,hire and "найм пилота" or "открытие цеха")
            elseif type(walking.padRemaining)=="number" then
                walkUI.hint.Text=("%s • %.1f с\nОставайтесь на плите • %d кр."):format(hire and "Найм пилота" or "Открытие цеха",walking.padRemaining,price)
            else
                walkUI.hint.Text=("%s • %d кр.\nСойдите с плиты и встаньте снова"):format(hire and "Найм пилота" or "Открытие цеха",price)
            end
        elseif walking.nearDoor then
            walkUI.hint.Text=tonnes>0 and "F — в док • вылет → шлюз → продажа в Гавани" or (factoryRoute.."\nКолёсико — камера  •  T — дерево")
            walkUI.exit.Text=walkUI.toggle.Visible and "На корабль  •  F" or "Вернуться на корабль • F"
        elseif walking.nearFactory and not newFactory then
            local ready=stock<2 and funds>=25 and tonnes==0
            walkUI.exit.Visible=ready
            walkUI.exit.Text=paid and paid.factory and "Заказ 25 кр.  •  F" or cargo.active and "Заказ 25 кр.  •  F" or "Цех + партия  •  F"
            walkUI.hint.Text=tonnes>0 and "Груз на борту. Вернитесь к выходу" or stock>=2 and "Склад полон. Идите к бирюзовой погрузке"
                or funds<25 and ("Не хватает %d кр. на сборку"):format(25-funds)
                or ("1 партия • 4 т • 25 кр. • %d с\nОплата после сборки"):format(A.settlement.workshopSeconds)
        elseif walking.nearConsole then
            walkUI.hint.Text=tonnes>0 and "Груз на борту. Идите к двери «К кораблю»" or stock==0 and (newFactory and factoryRoute or "Сначала закажите партию у станка")
                or walking.free<4 and ("Освободите %d т"):format(4-walking.free) or ("Свободно %d т • погрузка без оплаты"):format(walking.free)
            walkUI.exit.Text=("Загрузить %d т  •  F"):format((walking.amount or 0)*4)
        else
            walkUI.hint.Text=tonnes>0 and "Синяя линия — к двери дока • деньги только после продажи" or stock>0 and "Партия готова • бирюзовая линия к погрузке или снова к станку"
                or ("WASD — ходьба  •  Shift — бег  •  Колёсико — камера\n"..factoryRoute)
        end
    end
end
-- Only explicit clicks from the current catalog row may invoke these existing commands.
function UI.activitySection(row)
    if not snap or mapOpen or upgradeOpen or not UI.activityFresh or not UI.activityFresh() then return end
    local sec=row.section
    if snap.mode=="dock" then
        if sec=="contracts" or sec=="jobs" then
            if inOutlands(snap) or inRaid(snap) then return end
            page=4;dockPage(snap)
        elseif sec=="station" and inOutlands(snap) then page=12;dockPage(snap)
        elseif sec=="station" and snap.p.system=="nacre" and snap.station and snap.station.tycoon and snap.station.tycoon.manualPhase=="arrived" then page=17;dockPage(snap)
        elseif (sec=="ward" or sec=="postal") and not inOutlands(snap) and not inRaid(snap) then UI.ward()
        elseif sec=="guide" and not inOutlands(snap) and not inRaid(snap) then page=7;dockPage(snap) end
    elseif snap.mode=="space" then
        if sec=="ward" or sec=="postal" then UI.ward()
        elseif sec=="map" or sec=="guide" or sec=="station" or sec=="archive" or sec=="jobs" or sec=="contracts" then
            UI.toggleMap()
            if sec=="archive" then switchPage("archive")
            elseif sec=="jobs" or sec=="contracts" then
                if not inOutlands(snap) and not inRaid(snap) then switchPage("jobs") end
            elseif sec=="guide" or sec=="station" then switchPage(system.id) end
        end
    elseif snap.mode=="walk" and sec=="station" and not walkUI.manage then UI.toggleStationWalkView() end
end
function UI.activityLocal(row,s)
    if not s then return false end
    if row.action and row.action~="section" then return true end
    if row.system then return row.system==s.p.system end
    if s.mode=="walk" then return row.section=="station" end
    if s.mode=="dock" then
        if inOutlands(s) then return row.section=="station" end
        if inRaid(s) then return false end
        if row.section=="station" and s.p.system=="nacre" and s.station and s.station.tycoon and s.station.tycoon.manualPhase=="arrived" then return true end
        return row.section=="jobs" or row.section=="contracts" or row.section=="ward" or row.section=="postal" or row.section=="guide"
    end
    return false
end
function UI.activityCanSection(row,s)
    if not s or not row.section then return false end
    if s.mode=="walk" then return row.section=="station" end
    if s.mode=="dock" then return UI.activityLocal(row,s) and row.section~="map" and row.section~="archive" end
    if s.mode=="space" then return (row.section~="ward" and row.section~="postal") or not inOutlands(s) and not inRaid(s) end
    return false
end
function UI.activityAction(row)
    if not snap or mapOpen or upgradeOpen or UI.isActivity() or not UI.activityFresh or not UI.activityFresh() then return end
    local a=row.action
    if a=="section" then UI.activitySection(row)
    elseif a=="launch" and snap.mode=="dock" then send("launch")
    elseif a=="oreCourse" and snap.mode=="space" and snap.p.system=="nacre" and not snap.nav and system.byId.belt then
        selected=system.byId.belt.index;object=nil;send("nav",selected)
    elseif a=="stop" and snap.mode=="space" and UI.activityBrake then UI.activityBrake()
    elseif a=="use" and snap.mode=="space" then send("use")
    elseif a=="home" and snap.mode=="space" then send("home")
    elseif a=="claim" and snap.mode=="dock" and snap.p.job==A.jobIndex.ore and not inOutlands(snap) and not inRaid(snap) then send("job",A.jobIndex.ore)
    elseif a=="stationEnter" then UI.enterStationWalk()
    elseif (a=="stationOrder" or a=="stationLoad" or a=="stationExit") and snap.mode=="walk" then UI.exitStationWalk() end
end
function UI.activityChatBounds()
    local first,last,top,bottom=math.huge,0,math.huge,0
    local function include(region)
        if not region or not region.AbsoluteSize or not region.AbsolutePosition or region.AbsoluteSize.X<=0 or region.AbsoluteSize.Y<=0 then return end
        local p,size=region.AbsolutePosition,region.AbsoluteSize
        first,last,top,bottom=math.min(first,p.X),math.max(last,p.X+size.X),math.min(top,p.Y),math.max(bottom,p.Y+size.Y)
    end
    local window=textChat:FindFirstChildOfClass("ChatWindowConfiguration")
    local bar=textChat:FindFirstChildOfClass("ChatInputBarConfiguration")
    if window and window.Enabled then include(window) end
    if bar and bar.Enabled then include(bar) end
    local old=Players.LocalPlayer.PlayerGui:FindFirstChild("Chat")
    if last==0 and old and old:IsA("ScreenGui") and old.Enabled then
        for _,frame in ipairs(old:GetChildren()) do if frame:IsA("GuiObject") and frame.Visible then include(frame) end end
    end
    if last==0 then return 0,0,0,0 end
    return first,last,top,bottom
end
-- AbsolutePosition/Size include the scale applied by the flight HUD.
function UI.activityHudRects()
    local rects={}
    if not flight or not flight.Visible or not hud then return rects end
    for _,v in ipairs({hud.radar,hud.zone and hud.zone.Parent,hud.tasks,hud.controls}) do
        if v.Visible and (v.Parent~=hud.side or hud.side.Visible) and v.AbsolutePosition and v.AbsoluteSize then
            local p,z=v.AbsolutePosition,v.AbsoluteSize
            if z.X>0 and z.Y>0 then table.insert(rects,{p.X,p.X+z.X,p.Y,p.Y+z.Y}) end
        end
    end
    return rects
end
function UI.activityChat(open)
    pcall(function()
        local starter=game:GetService("StarterGui")
        if open and UI.activityChatPrior==nil then
            local prior=starter:GetCoreGuiEnabled(Enum.CoreGuiType.Chat)
            if type(prior)=="boolean" then starter:SetCoreGuiEnabled(Enum.CoreGuiType.Chat,false);UI.activityChatPrior=prior end
        elseif not open and UI.activityChatPrior~=nil then
            starter:SetCoreGuiEnabled(Enum.CoreGuiType.Chat,UI.activityChatPrior);UI.activityChatPrior=nil
        end
    end)
end
function UI.activityUpdate(s)
    -- Existing transient status text wins over the new top strip, but never closes the journal.
    if UI.activity then UI.activity:update(s,mapOpen or wardOpen or upgradeOpen or walkUI.manage,notices and notices.Visible==true) end
end
function UI.build(action,toggleSteering,touchStop)
    send=action
    local screen=Instance.new("ScreenGui")
    screen.Name="PerigeeHUD"
    screen.IgnoreGuiInset=true
    screen.ResetOnSpawn=false
    screen.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
    screen.Parent=Players.LocalPlayer:WaitForChild("PlayerGui")
    UI.activity=require(script.Parent:WaitForChild("ActivityUI")).new(screen.Parent,{
        fresh=function() return UI.activityFresh and UI.activityFresh() end,
        modal=function(open) UI.activityChat(open);if UI.activityModal then UI.activityModal(open) end end,
        act=UI.activityAction, section=UI.activitySection, localRow=UI.activityLocal, canSection=UI.activityCanSection,chatBounds=UI.activityChatBounds,hudRects=UI.activityHudRects,
    })
    root=group(screen)
    scale=Instance.new("UIScale")
    scale.Parent=root
    dock=group(root)
    menuScroll=menuViewport(dock)
    menu=box(menuScroll,0,0,456,530,ink,1)
    menuScale=Instance.new("UIScale",menu)
    local caption=anchor(box(dock,0,0,356,68,ink,.18),1,1,-42,-37)
    box(caption,0,0,3,68,amber)
    hud={save=label(caption,18,34,331,24,"",14,steel)}
    hud.galaxy=label(caption,18,6,320,28,"",15,white,bold)
    flight=group(root)
    local top=anchor(box(flight,0,0,482,58,ink,.14),.5,0,0,17)
    hud.zone=label(top,5,5,472,23,"",15,ice,bold,center)
    hud.job=label(top,5,29,472,21,"",14,white,normal,center)
    hud.scan=box(top,0,55,0,3,amber)
    local info=anchor(box(flight,0,0,306,154,ink,.12),0,1,26,-30)
    hud.info=info
    hud.status=label(info,16,8,280,23,"",15,white,bold)
    for i,key in ipairs({"shield","armor","hp","energy"}) do
        local y=36+(i-1)*27
        label(info,16,y,75,20,({"ЩИТ","БРОНЯ","КОРПУС","ЭНЕРГИЯ"})[i],12,steel,bold)
        local track=box(info,100,y+7,138,6,edge)
        bars[key]={fill=box(track,0,0,138,6,({ice,blue,white,amber})[i]),num=label(info,241,y,48,20,"",15,white,mono,right)}
    end
    local nav=anchor(box(flight,0,0,315,154,ink,.12),1,1,-26,-30)
    hud.nav=nav
    hud.speed=label(nav,17,7,157,36,"",19,white,bold)
    hud.power=button(nav,177,10,119,30,"",function() send("power") end,false,ice)
    hud.course=label(nav,17,48,291,22,"",16,ice,bold)
    hud.near=label(nav,17,75,290,23,"",15,amber,bold)
    local function primaryAction()
        if canWalkEnter(snap) or hud.action.Text=="На станцию" then UI.enterStationWalk()
        elseif snap.mode=="surface" then send("use")
        elseif raidEnabled(snap) and snap.raidPortal then openRaidConfirmation("raidEntry")
        elseif inRaid(snap) and snap.raid.arenaCanJoin and not snap.raid.pending and not raidFrozen(snap.raid) then openRaidConfirmation("raidArena")
        elseif inRaid(snap) and snap.raid.arenaCanLeave and not snap.raid.pending and not raidFrozen(snap.raid) then send("raidArena",2)
        elseif inRaid(snap) then
            local marker,d=closestRaidLoot(snap)
            if marker and d<=A.raid.loot.pickupRadius and snap.speed<=A.raid.loot.speed then send("raidPick",marker.index)
            else UI.toggleMap() end
        elseif settlementEnabled(snap) and snap.stationPortal then openSettlementConfirmation("settlementEntry")
        elseif arenaEnabled(snap) and snap.stationArenaCanJoin then openSettlementConfirmation("settlementArena")
        elseif arenaEnabled(snap) and snap.stationArenaCanLeave then send("settlementArena",2)
        else UI.toggleMap() end
    end
    hud.action=button(nav,16,107,135,32,"M   Карта",primaryAction)
    hud.returnToPort=button(nav,161,107,135,32,"H   Возврат",function() send("home") end)
    local radar=anchor(box(flight,0,0,148,148,ink,.24),1,0,-26,68)
    box(radar,74,7,1,134,edge)
    box(radar,7,74,134,1,edge)
    box(radar,71,71,7,7,white).Rotation=45
    radar.Name="FlightRadar";hud.radar=radar
    hud.side=anchor(box(flight,0,0,254,245,ink,1),1,0,-26,227)
    hud.sideZoom=Instance.new("UIScale",hud.side)
    local tasks=box(hud.side,0,0,254,103,ink,.42)
    tasks.Name="ActiveJobs"
    local outline=Instance.new("UIStroke",tasks)
    outline.Color,outline.Thickness,outline.Transparency=ice,1,.56
    box(tasks,0,0,2,103,ice).Size=UDim2.new(0,2,1,0)
    hud.tasks=tasks
    hud.head=label(tasks,8,2,155,20,"АКТИВНЫЕ ЗАДАНИЯ",12,ice,bold)
    hud.ward=button(tasks,7,1,154,22,"K    ПАЛАТА 7",UI.ward,false,ice)
    hud.jobsOpen=button(tasks,166,1,81,22,"Журнал",function()
        UI.toggleActivity()
    end,false,ice)
    hud.rows={}
    -- One contract, the return letter and C02/C04/C05 may be open together.
    for i=1,5 do hud.rows[i]=label(tasks,11,23+(i-1)*16,240,16,"",13,i<=2 and white or amber) end
    hud.liveTasks={}
    for i=1,5 do
        local row=label(tasks,11,103+(i-1)*18,238,18,"",12,ice)
        row.Name="LiveTask"..i
        row.Visible=false
        hud.liveTasks[i]=row
    end
    local pin=box(tasks,0,103,254,36,shade,.35)
    pin.Name="PinnedJob"
    pin.Visible=false
    hud.pin=pin
    hud.pinName=label(pin,8,0,238,18,"",13,ice,bold)
    hud.pinProgress=label(pin,8,18,238,16,"",12,steel)
    local controls=box(hud.side,0,109,254,32,ink,1)
    hud.controls=controls
    hud.pick=button(controls,0,0,124,32,"N  Объект",UI.pickObject,false,ice)
    hud.mouse=button(controls,130,0,124,32,"C  Штурвал",function() if toggleSteering then toggleSteering() end end)
    local detail=box(hud.side,0,147,254,98,ink,.22)
    hud.detail=detail
    detail.Visible=false
    hud.objectName=label(detail,12,4,192,25,"",15,white,bold)
    hud.objectTag=label(detail,12,30,227,22,"",12,ice,bold)
    button(detail,218,3,32,30,"×",function() object=nil displayObject() end)
    hud.objectUse=button(detail,11,57,232,34,"",useObject,true)
    local cross=anchor(box(flight,0,0,2,2,ice),.5,.5,0,0)
    for i=-1,1,2 do
        box(cross,i*18-4,0,9,2,white,.24)
        box(cross,0,i*18-4,2,9,white,.24)
    end
    hud.cross=cross
    local aim=anchor(box(flight,0,0,426,65,ink,.15),.5,1,0,-106)
    hud.focus=label(aim,4,4,418,26,"",16,red,bold,center)
    hud.range=label(aim,4,31,418,26,"",14,white,normal,center)
    hud.aim=aim
    local tip=anchor(box(flight,0,0,426,67,ink,.16),.5,1,0,-30)
    hud.tip=tip
    hud.keys=label(tip,3,3,420,22,"",13,white,normal,center)
    hud.tips=label(tip,3,24,420,19,"",13,steel,normal,center)
    hud.extra=label(tip,3,44,420,19,"",13,steel,normal,center)
    if touchStop then
        -- A keyboard-free navigation strip; real-pixel size set in render.
        -- It complements the existing server-validated course/use/home
        -- commands, and never invokes an action on a snapshot update.
        local t=anchor(box(flight,0,0,360,128,ink,.1),.5,1,0,-8)
        t.Name="TouchNavigation"
        local tc={frame=t,scale=Instance.new("UIScale",t)}
        hud.touch=tc
        tc.goal=label(t,6,2,348,28,"",15,white,bold,center) tc.goal.TextWrapped=true
        local function available()
            return snap and not mapOpen and (snap.mode=="space" or snap.mode=="surface")
        end
        tc.course=button(t,5,32,112,44,"Курс",function()
            if available() then if snap.mode=="surface" then UI.expedition() else UI.go() end end
        end,true,ice)
        tc.map=button(t,123,32,112,44,"Карта",function()
            if available() and snap.mode=="space" then UI.toggleMap() end
        end,false,ice)
        tc.home=button(t,241,32,114,44,"Домой",function() if available() then send("home") end end,false,ice)
        tc.action=button(t,5,80,172,46,"Действие",function()
            if available() then
                if hud.action.Text~="M   Карта" then primaryAction() else send("use") end
            end
        end,true,ice)
        tc.stop=button(t,183,80,172,46,"Стоп",function() if available() then touchStop() end end,false,amber)
        for _,btn in ipairs({tc.course,tc.map,tc.home,tc.action,tc.stop}) do btn.TextSize=17 end
        t.Visible=false
    end
    overlay=group(root)
    overlay.Visible=false
    notices=anchor(box(root,0,0,510,37,ink,.055),.5,0,0,87)
    hud.toast=label(notices,2,0,506,37,"Запуск бортовой системы…",15,amber,bold,center)
    walkUI.panel=anchor(box(root,0,0,410,111,ink,.12),.5,1,0,-18)
    walkUI.panel.Name="StationWalkHUD"
    walkUI.scale=Instance.new("UIScale",walkUI.panel)
    walkUI.title=label(walkUI.panel,8,2,394,24,"ЛИЧНАЯ СТАНЦИЯ",16,ice,bold,center)
    walkUI.hint=label(walkUI.panel,8,27,394,34,"",14,white,normal,center)
    walkUI.hint.TextWrapped=true
    walkUI.exit=button(walkUI.panel,80,68,250,35,"Вернуться на корабль • F",UI.exitStationWalk,false,ice)
    walkUI.toggle=button(walkUI.panel,6,68,198,35,"Управление • Tab",UI.toggleStationWalkView,true,ice)
    for i=1,7 do
        walkUI.tabs[i]=button(walkUI.panel,6+((i-1)%4)*101,62+math.floor((i-1)/4)*38,97,32,"",function()
            if walkUI.manage and snap and snap.mode=="walk" then
                local q=stationWalk(snap)
                local v=walkUI.views(q)[i]
                if v then walkUI.viewId=v.id walkUI.refresh(q) end
            end
        end,false,ice)
        walkUI.tabs[i].TextSize=13
        walkUI.tabs[i].TextWrapped=true
    end
    walkUI.panel.Visible=false
    dock.Visible=false
    flight.Visible=false
end

function UI.update(s)
    snap=s
    local walking=stationWalk(s)
    walkUI.panel.Visible=s.mode=="walk"
    if walkUI.panel.Visible then
        if hud.touch then hud.touch.frame.Visible=false end
        if upgradeOpen and lastMode=="walk" and walking and walking.active then
            walkUI.panel.Visible=false;flight.Visible=false;UI.activityUpdate(s)
            return
        end
        overlay.BackgroundTransparency=1
        dock.Visible=false flight.Visible=false overlay.Visible=false notices.Visible=false
        UI.graphChat(false)
        mapOpen,wardOpen,upgradeOpen=false,false,false
        graphScroll=nil guideRegion,refreshMap=nil,nil
        object=nil lastMode="walk"
        walkUI.refresh(walking);UI.activityUpdate(s)
        return
    end
    walkUI.manage=false walkUI.viewId=nil
    local radio=transitRadio(s)
    if s.mode=="space" then
        learned.flight=true
        if s.nav then learned.course=true end
    elseif s.mode=="dock" and lastMode=="space" then
        learned.returned=true
    end
    -- A newly confirmed route (e.g. H or a quest) supersedes an unrelated preview.
    -- Repeated snapshots of the same route must not close a new card.
    if s.mode=="space" and s.nav and s.nav~=lastNav and object and object.id~=s.nav then
        object=nil
    end
    lastNav=s.nav
    local p=s.p
    local pinName,pinProgress=pinInfo(p,s)
    -- Started optional work is active even if the player has not pinned it.
    -- An open radio window alone is not a quest; only scan/return qualify.
    local active={}
    if s.mode=="space" then
        local rare=A.rareEvents[s.rareEvent or 0]
        if rare and not p.completed["rare:"..rare.id] then
            if s.rareStage=="return" then
                table.insert(active,"Радио: "..A.systems[p.system].byId[rare.retreat].name.."  •  Сдать")
            elseif s.rareStage=="scan" then
                table.insert(active,"Радио: "..math.floor((s.rareProgress or 0)*100).."%  •  "..((s.rareProgress or 0)>=1 and "F принять" or "Связь"))
            end
        end
        local archive=A.archiveAt(p,s.mode,s.pos)
        if archive and s.archiveProgress~=nil and pinnedJob~=A.archiveKey(archive) then
            table.insert(active,"Архив: "..math.floor(s.archiveProgress*100).."%  •  "..(s.archiveProgress>=1 and "F сохранить" or "Расшифровка"))
        end
    end
    if p.completed[A.fieldStart] and not p.completed[A.factionKey(A.fieldContract)] and pinnedJob~=A.factionKey(A.fieldContract) then
        table.insert(active,"Поле "..A.fieldProgress(p).."/3  •  "..A.fieldHint(p))
    end
    local chronicle=A.chronicleStage(p)
    if chronicle==2 then table.insert(active,"Право на проход • Линза / K")
    elseif chronicle==3 then table.insert(active,"Право на проход • Прилив / K") end
    local neutral,observed=A.neutralNext(p)
    if not neutral then neutralTracking=false end
    if neutral and (neutralTracking or observed>0 or s.neutralProgress~=nil) then
        table.insert(active,"Пыль и следы "..observed.."/2  •  "..A.systems[neutral.system].name)
    end
    for i,row in ipairs(hud.liveTasks) do
        row.Text=active[i] or ""
        row.Visible=active[i]~=nil
    end
    local liveHeight=#active*18
    local extension=liveHeight+(pinName and 36 or 0)
    hud.pin.Position=off(0,103+liveHeight)
    hud.sideHeight=245+extension
    hud.pin.Visible=pinName~=nil
    hud.pinName.Text=pinName and ("◆ "..pinName) or ""
    hud.pinProgress.Text=pinProgress or ""
    hud.side.Size=off(254,245+extension)
    hud.tasks.Size=off(254,103+extension)
    hud.controls.Position=off(0,109+extension)
    hud.detail.Position=off(0,147+extension)
    hud.jobsOpen.Visible=s.mode=="space"
    if system~=A.systems[p.system] then
        system=A.systems[p.system]
        compare=nil
        selected=route(p,true).index
        suggestedCourse=nil
        hud.galaxy.Text=A.galaxies[system.galaxy].name.."    /    Система "..system.name
        lastMode=nil
    end
    if lastMode~=s.mode then
        object=nil
        hud.detail.Visible=false
        UI.graphChat(false)
        mapOpen,wardOpen,upgradeOpen=false,false,false
        graphScroll=nil
        guideRegion,refreshMap=nil,nil
        overlay.Visible=false overlay.BackgroundTransparency=1
        dock.Visible=s.mode=="dock"
        flight.Visible=not dock.Visible
        local window=textChat:FindFirstChildOfClass("ChatWindowConfiguration")
        if window then
            window.HorizontalAlignment=dock.Visible and Enum.HorizontalAlignment.Right or Enum.HorizontalAlignment.Left
        end
        if dock.Visible then
            page=inRaid(s) and 14 or inOutlands(s) and 12 or (A.destination(p,"dock")=="port" and 7 or 1)
            local factory=tycoonUI.state(s)
            if s.p.system=="nacre" and factory and factory.manualPhase~="empty" then page=17 end
            stationChoice=nil
            following=false
        end
        if s.mode=="space" and lastMode=="dock" then selected=route(p).index end
        lastMode=s.mode
    end
    if s.mode=="space" then
        local recommended=route(p,true)
        if recommended then
            if not s.nav and not object and page~=6 and suggestedCourse and selected==suggestedCourse and recommended.index~=suggestedCourse then
                selected=recommended.index
            end
            suggestedCourse=recommended.index
        end
    else suggestedCourse=nil end
    if s.seq~=lastSeq then
        if s.message then
            toastUntil=os.clock()+3.4
            hud.toast.Text=s.message
        end
        if s.mode=="dock" then dockPage(s) end
        if wardOpen then drawWard() end
        lastSeq=s.seq
    elseif s.mode=="dock" and inRaid(s) and lastRaidDockKey~=raidDockKey(s) then
        dockPage(s)
    elseif s.mode=="dock" and inOutlands(s) and (lastStationPending~=s.stationPending or lastProductionKey~=productionKey(s) or walkUI.lastCanEnter~=walkUI.canEnter(s)) then
        dockPage(s)
    elseif s.mode=="dock" and (page==17 or page==18) and tycoonUI.lastKey~=tycoonUI.key(s) then
        dockPage(s)
    elseif s.mode=="dock" and page==1 and lastStarterChoice~=starterChoiceKey(s) then
        dockPage(s)
    elseif s.mode=="dock" and page==6 and lastMarketQuote~=A.marketQuote(p,1,s.now) then
        dockPage(s)
    end
    tycoonUI.lastKey=tycoonUI.key(s)
    lastStationPending=s.stationPending
    walkUI.lastCanEnter=walkUI.canEnter(s)
    lastProductionKey=productionKey(s)
    lastRaidDockKey=raidDockKey(s)
    if mapOpen and refreshMap then refreshMap() end
    layoutPanels()
    notices.Visible=not mapOpen and toastUntil~=nil and toastUntil>os.clock()
    if s.mode=="dock" then
        UI.activityUpdate(s)
        anchor(notices,1,1,-42,-116)
        hud.save.Text=s.storage=="cloud" and "Облачный профиль  /  автосохранение" or "Studio  /  прогресс до остановки теста"
        return
    end
    anchor(notices,.5,0,0,87)
    local stats=A.stats(p)
    for k,item in pairs(bars) do
        local maximum=stats[k] or 100
        local charge=maximum>0 and math.clamp(s[k]/maximum,0,1) or 0
        item.fill.Size=off(138*charge,6)
        item.num.Text=tostring(math.ceil(s[k]))
    end
    local surface=s.mode=="surface"
    local job=A.jobs[p.job]
    local site=A.near(s.pos,system)
    local onAmber=surface and system.id=="rune"
    hud.action.Text=surface and (onAmber and "F   Настроить" or "F   Сбор") or "M   Карта"
    hud.returnToPort.Text=surface and "H   Взлёт" or "H   Возврат"
    local zone=surface and (onAmber and "ЯНТАРЬ   /   КАЛЬДЕРА" or "ИНЕЯ   /   ПОВЕРХНОСТЬ") or system.name..(s.safe and "   /   РИСК 0  •  ЗАЩИТА" or "   /   СВОБОДНЫЙ КОСМОС")
    if s.zone then
        zone="Риск "..s.risk.."  /  "..s.zone..(s.danger and "  •  ОПАСНО" or (s.etaRisk and "  •  "..s.etaRisk.." с" or "").."  /  H  уход")
    end
    if s.pvp then
        zone=(s.risk and ("P"..s.risk.." ") or "").."PvP  •  "..s.pvp.."  /  P игрок  •  H уход"
    elseif s.mode=="space" and system.id=="rune" and s.zone and (s.risk or 0)>=3 then
        zone="P"..s.risk.." PvP впереди  •  "..s.zone..(s.etaRisk and ("  •  "..s.etaRisk.." с") or "").."  /  H уход"
    end
    if s.mode=="space" and s.safe and not s.danger and not s.pvp and s.speedRelayLeft~=nil then
        zone..=("  •  Реле %.1f с  •  X отмена"):format(s.speedRelayLeft)
    end
    if radio then zone..="  •  "..radio end
    hud.zone.TextColor3=(s.pvp or s.danger) and red or s.zone and amber or ice
    hud.zone.Text=s.mode=="down" and "АВАРИЙНОЕ ВОЗВРАЩЕНИЕ" or zone
    hud.tip.Visible=s.mode~="down"
    hud.nav.Visible=hud.tip.Visible
    hud.cross.Visible=hud.tip.Visible
    hud.job.Text=job and job.desc or "Свободный полёт   /   задания в порту"
    local goal=A.destination(p,s.mode)
    local count=0
    if job and not p.completed[job.id] then
        count+=1
        hud.rows[count].Text=job.name.."   "..(p.progress>=job.goal and "• Сдать" or p.progress.." / "..job.goal)
    end
    -- Reading Echo is not the end of the expedition: the report in port
    -- still grants the sail. Atlas.destination becomes nil only when done.
    if goal then
        count+=1
        local nextStep=if surface then (onAmber and not p.sail and ("Маяки  "..p.beacons.."/3") or "На орбиту") else system.byId[goal].name
        if not surface and not p.sail and p.seen.echo and goal=="port" then nextStep="Сдать отчёт: "..nextStep end
        hud.rows[count].Text=(p.sail and "Запись   /   " or "Три огня   /   ")..nextStep
    end
    hud.head.Visible=not p.sail
    hud.ward.Visible=p.sail
    local delivery=Chapter.delivery(p)
    hud.ward.Text=delivery and "K    ПОЧТА    "..p.postal.step.." / 6" or "K    ПАЛАТА 7"
    if delivery then
        count+=1
        hud.rows[count].Text=delivery.id.."   "..delivery.title
    end
    for _,entry in ipairs(Chapter.list) do
        if Chapter.active(p,entry) then
            count+=1
            hud.rows[count].Text=(p.chapter2.tracked==entry.id and "◆ " or "")..entry.title.."  "..Chapter.progress(p,entry)
        end
    end
    for i,row in ipairs(hud.rows) do row.Visible=i<=count end
    hud.tasks.Visible=(count>0 or #active>0 or pinName~=nil) and s.mode~="down"
    hud.controls.Visible=s.mode~="down"
    hud.pick.Visible=not onAmber or p.beacons<#A.beacons
    if object and object.index and not validObject(object,s) then object=nil end
    if object and surface then
        local nextObject=onAmber and A.beacons[p.beacons+1]
        if (object.beacon and (not nextObject or object.pos~=nextObject.pos)) or (object.sample and object.pos~=A.surface+A.samples[s.sample]) then object=nil end
    end
    displayObject()
    if system.peaceful then hud.job.Text=A.galaxies[system.galaxy].name.."   /   H порт «"..system.byId.port.name.."»" end
    if not surface and goal and (following or system.peaceful) then
        hud.job.Text=(p.sail and "Запись" or "Три огня").."    /    J   "..system.byId[goal].name.."    •    F   Действие"
    end
    if delivery and not surface and not goal then
        hud.job.Text="Почта облаков    /    J   "..system.byId[Chapter.nextSite(p,delivery)].name.."    •    K   Журнал"
    end
    hud.scan.Size=off(482*(s.scan or 0),3)
    hud.status.Text=stats.name.."    /    "..p.credits.." кр.    /    "..A.cargo(p).."/"..stats.hold.." т"
    hud.power.Visible=not surface
    local power=A.power[s.power or 1]
    hud.power.Text="V  "..power.name..((s.switchIn or 0)>0 and "  "..s.switchIn or "")
    hud.speed.Text=math.floor(s.speed).." м/с"..(not surface and stats.rockets>0 and "   R "..s.ammo or "")
    if s.nav and system.byId[s.nav] then selected=system.byId[s.nav].index end
    local selectedSite=system.courses[selected]
    if not s.nav and selectedSite and (selectedSite.rare or selectedSite.archive or selectedSite.stationProject) and not validObject(selectedSite,s) then selected=1 end
    local dest=s.nav and system.courses[selected] or courseChoice()
    local remaining,phase,eta,zoneHint=A.transit(s,stats)
    local distance=remaining or (dest.pos-s.pos).Magnitude
    hud.course.Text=surface and "H    Взлёт на орбиту" or (s.nav and "АВТО    " or "G    ")..dest.name.."   "..lengthText(distance)
    if not surface and not s.nav and site and site.landmark then
        if not (p.visits and p.visits[site.id]) then
            hud.course.Text="X   Для атласа до "..A.surveySpeed.." м/с"
        elseif site==dest then
            hud.course.Text=site.name.."    /    L   Атлас  "..progress()
        end
    end
    local prompt={port="F    Стыковка",rift="TAB    Выбрать противника",belt=s.mine>0 and "Бур  /  "..math.ceil(s.mine).." с" or "F    Добыть кобальт",ice="F    Спуск на Инею",gas="F    Отбор проб",wreck="F    Вскрыть груз",lab="F    Изучить сигнал"}
    prompt.gate=p.seen.lab and "F    Переход → "..A.systems[system.byId.gate.to].name or "Закрыто   /   изучите Линзу"
    prompt.arch=p.seen.jade and "F    Кромка → Руна" or "Закрыто   /   J к Нефриту"
    prompt.amber="F    Спуск на Янтарь"
    prompt.echo=p.seen.echo and "Сигнал прочитан   /   H в порт" or "F    Расшифровать сигнал"
    prompt.garden=s.mine>0 and "До сбора  "..math.ceil(s.mine).." с" or "F    Сбор биошёлка"
    prompt.jade=p.seen.jade and "Планета изучена" or "F    Анализ облаков"
    prompt.lab=p.seen.lab and "Ключ получен   /   M → Врата" or "F    Ключ к вратам Таласа"
    hud.near.Text=surface and "F    Взять образец до 66 м" or site and prompt[site.id] or "M   Карта      L   Атлас  "..progress()
    hud.keys.Text=surface and "W S   Тяга     A D   Поворот     X   Тормоз" or "Z  Цель   T  Авто   ЛКМ / B  Огонь"..(stats.rockets>0 and "   R  Ракета" or "")
    hud.tips.Text=surface and "Летите к маркеру образца" or "W S   Тяга     A D   Поворот     ↑ ↓   Тангаж     X   Стоп"
    hud.extra.Text=surface and "F   Сбор     H   Взлёт" or "C   Штурвал     N   Объект     Shift   Форсаж     M   Карта"
    if phase then
        local hint=site==dest and hud.near.Text or "X   Стоп"
        local waiting=s.nav and remaining and remaining>0 and not s.zone and not s.danger and not s.pvp and not s.rocketAlert and not s.elitePhase
        hud.near.Text=driveNames[phase]..(eta and ("    •    ≈ "..eta.." с") or waiting and " • время уточняется" or "")
        local context=zoneHint=="belt" and "Пояс астероидов" or "Автопилот"
        if s.cooling then context="Заряд форсажа"
        elseif mouseMode and phase=="cruise" then context="Shift   Форсаж" end
        hud.tips.Text=context.."     /     "..hint
    end
    if not surface and s.mode=="space" then
        local row=A.surveyAt(system,s.pos)
        if row and not phase then
            local q=p.survey
            if q.window==A.window(s.now) and q.found[row.id] then hud.near.Text="Изучено  •  "..row.site.name
            elseif not A.available(row,s.now) then hud.near.Text="Сигнал недоступен"
            elseif s.research then hud.near.Text=s.research>=1 and "F   Забрать находку" or "Сканирование   "..math.floor(s.research*100).."%"
            else hud.near.Text=s.speed>A.surveySpeed and "X   Остановитесь у сигнала" or "F   Исследовать  •  "..A.duration(p,row).." с" end
        end
        local rare=A.rareEvents[s.rareEvent or 0]
        if rare then
            local retreat=system.byId[rare.retreat]
            if s.rareStage=="return" then
                hud.job.Text="Радиосигнал принят   /   "..retreat.name.."  •  M карта"
                if not phase then hud.near.Text=rare.retreat=="port" and "H   Сдать в порту" or ((s.pos-retreat.pos).Magnitude<=retreat.radius and "F   Передать сигнал" or "M   Курс к ретранслятору") end
            elseif (s.pos-rare.pos).Magnitude<=1300 then
                hud.job.Text=rare.name.."   /   "..math.ceil((s.rareSeconds or 0)/60).." мин  •  M карта"
                if not phase and (s.pos-rare.pos).Magnitude<=rare.radius then
                    hud.near.Text=s.rareProgress and (s.rareProgress>=1 and "F   Принять сигнал" or "Связь  "..math.floor(s.rareProgress*100).."%") or (s.speed>A.surveySpeed and "X   Остановитесь у сигнала" or "F   "..rare.action)
                end
            end
        end
        local archive=A.archiveAt(p,s.mode,s.pos)
        if archive and not phase then
            hud.job.Text="Архив  /  "..archive.name.."  •  L журнал"
            hud.near.Text=s.archiveProgress and (s.archiveProgress>=1 and "F   Сохранить запись" or "Расшифровка  "..math.floor(s.archiveProgress*100).."%") or (s.speed>A.surveySpeed and "X   Остановитесь у метки" or "F   Исследовать архив")
        end
        local note=A.neutralAt(p,s.mode,s.pos)
        if note and not phase then
            hud.job.Text="Пыль и следы  /  "..note.name
            hud.near.Text=s.neutralProgress and (s.neutralProgress>=1 and "F   Сохранить наблюдение" or "Наблюдение   "..math.floor(s.neutralProgress*100).."%")
                or (s.speed>A.surveySpeed and "X   Остановитесь у точки" or "F   Начать наблюдение")
        end
        if (s.switchIn or 0)>4 then hud.tips.Text="Щит / тяга / огонь     "..power.split end
    end
    if onAmber then
        local b=A.beacons[p.beacons+1]
        hud.job.Text="Три огня    /    Маяки   "..p.beacons.." из 3"
        hud.course.Text=b and ("J   "..b.name.."   "..math.floor((b.pos-s.pos).Magnitude).." м") or "H   Взлёт на орбиту"
        hud.action.Visible=b~=nil
        hud.near.Text=b and "F    Настроить маяк до 72 м" or "Затем J к архиву Эхо"
        hud.tips.Text=b and "J   К маяку     F   Синхронизация     H   Взлёт" or "Сигнал собран     /     H   На орбиту"
        hud.extra.Text=b and "При настройке не двигайтесь 3 с" or "На орбите нажмите J для курса к Эху"
        if s.scan then hud.job.Text="Синхронизация    /    "..math.floor(s.scan*100).."%" end
    else
        hud.action.Visible=true
    end
    if mouseMode then hud.extra.Text="Мышь   Поворот     C   Вернуть курсор     X   Тормоз" end
    if job and p.progress>=job.goal and not s.scan then hud.job.Text="Контракт выполнен   /   Заберите награду в порту" end
    if s.mode=="space" and s.elitePhase then
        local phase=s.elitePhase
        local left=math.ceil(s.eliteTimer or 0)
        hud.job.Text=phase=="inbound" and "АРБИТР  /  на подходе  •  H уход" or phase=="shield" and ("ЩИТ  •  "..left.." с  /  ждите") or phase=="recover" and ("РАЗРЯД  •  "..left.." с  /  дальше 520 м") or ("УЯЗВИМОСТЬ  •  "..left.." с  /  ближе 380 м")
        hud.tips.Text="Арбитр  /  щит → разряд → уязвимость"
    elseif s.mode=="space" and A.bossAt(p,s.mode,s.pos) then
        hud.job.Text=p.completed[A.bossChallenge.receipt] and "Арбитр повержен  /  Ковчег" or "P4  •  добровольное испытание Арбитра"
        hud.near.Text=not A.bossEligible(p) and "Допуск: не Стриж • защита 250+" or "F   после зачистки отряда P4"
    elseif s.mode=="space" and s.rocketAlert then
        hud.job.Text="РАКЕТНАЯ ТРЕВОГА  •  "..math.ceil(s.rocketAlert).." с  /  H уход"
    elseif s.mode=="space" and s.danger and (s.risk or 0)>=3 and p.ship==1 then
        hud.tips.Text="Высокий риск  /  Стриж: нужны улучшения"
    end
    if s.mode=="space" and settlementEnabled(s) then
        if s.stationPortal then
            hud.action.Text="Шлюз / вход"
            hud.near.Text=s.station.eligible and "Остановитесь (X) • Шлюз" or stationReason(s.station.gateReason)
        elseif inOutlands(s) then
            local q=s.station
            local project=q.canProject and q.projectId and A.settlement.projects[q.projectId]
            local course=activeStationCourse(s)
            hud.returnToPort.Text="H   Порт"
            if site and site.id=="gate" then hud.near.Text="F   Обратно: "..A.systems[system.byId.gate.to].name end
            if q.canProject and course and s.nav==course.id then
                hud.job.Text=stationCourseTitle(s,course).." • курс к точке"
            elseif not s.nav and project and (s.pos-project.pos).Magnitude<=project.radius then
                hud.job.Text=q.projectTitle
                hud.near.Text=s.stationPending and "Сохранение • подождите" or s.speed>A.surveySpeed and "X   Остановитесь у проекта"
                    or s.stationProject==q.projectId and s.stationProgress~=nil and (s.stationProgress>=1 and "F   Завершить проект" or "Работа  "..math.floor(s.stationProgress*100).."%")
                    or "F   Начать проект"
            elseif q.canProject and course and not s.nav and selected==course.index then
                hud.job.Text=stationCourseTitle(s,course)
                if not site or site.id~="port" and site.id~="gate" then
                    hud.near.Text="К точке проекта • "..lengthText((s.pos-course.pos).Magnitude)
                end
            end
            local production=productionState(s)
            local point=productionPoint(s)
            if production and not production.installed and not s.danger and not s.pvp and not s.rocketAlert and not s.elitePhase then
                if productionPending(s,production) then
                    hud.job.Text="Ввод модуля • подтверждение"
                    if not s.nav and point and (s.pos-point.pos).Magnitude<=point.radius then hud.near.Text="Сохранение • подождите" end
                elseif production.nextStep and production.nextStep.action=="craft" then
                    hud.job.Text="Ввод модуля • сборка комплекта в порту"
                    if not s.nav and (not site or site.id~="port" and site.id~="gate") then hud.near.Text="H   В порт" end
                elseif point and production.activeTask then
                    hud.job.Text=production.activeTask.title
                    if course and (s.nav==course.id or not s.nav and selected==course.index) then
                        hud.course.Text=(s.nav and "АВТО    " or "G    ")..production.activeTask.title.."   "..lengthText(distance)
                    end
                    if not s.nav and (s.pos-point.pos).Magnitude<=point.radius then
                        hud.near.Text=production.canAct and (production.nextStep.action=="collect" and "F   Собрать изолит" or "F   Установить комплект") or "X   Остановитесь у метки"
                    elseif not s.nav and (not site or site.id~="port" and site.id~="gate") then
                        hud.near.Text="К точке ввода • "..lengthText((s.pos-point.pos).Magnitude)
                    end
                end
            end
            if arenaEnabled(s) and s.stationArenaCanJoin then hud.action.Text="PvP / вход"
            elseif arenaEnabled(s) and s.stationArenaCanLeave then hud.action.Text="PvP / выход" end
        end
    end
    if s.mode=="space" and raidEnabled(s) then
        if s.raidPortal then
            hud.action.Text="Рейд / вход"
            hud.near.Text=s.raidAvailable and "X — стоп • вход" or "Требуется C10"
        elseif inRaid(s) then
            local q=s.raid
            local held=#(q.held or {})
            hud.status.Text=stats.name.."  /  "..p.credits.." кр.  /  рейд: "..held
            if q.repeatable==true then
                hud.returnToPort.Text="H   Шкала"
                hud.job.Text=q.optIn and ("Рейд • груз "..held.." • свободно "..q.remaining.."/"..q.cap) or "Рейд • PvP выключен"
            else
                hud.job.Text=q.optIn and ("Первый рейд • груз "..held.." • продано "..q.sold.."/"..q.cap) or "Первый рейд • PvP выключен"
            end
            if q.pending or raidFrozen(q) then
                hud.near.Text=q.repeatable==true and "Груз: сверка сохранения" or "Продажа подтверждается"
            elseif site and site.id=="gate" then hud.near.Text="F   Обратные врата"
            elseif q.arenaCanJoin then hud.action.Text="Рейд / согласие"
            elseif q.arenaCanLeave then hud.action.Text="Рейд / выход"
            elseif not s.nav then
                local marker,d=closestRaidLoot(s)
                if marker then
                    hud.near.Text=d>A.raid.loot.pickupRadius and ("Груз "..lengthText(d)) or s.speed>A.raid.loot.speed and "X   Стоп у груза" or "F   Забрать контейнер"
                    if d<=A.raid.loot.pickupRadius and s.speed<=A.raid.loot.speed then hud.action.Text="Забрать груз" end
                elseif held>0 then hud.near.Text="H   В Шкалу • продажа"
                elseif q.repeatable==true then hud.near.Text=raidAvailability(q)
                elseif q.npc and q.npc.active then hud.near.Text="Крейсер • первый рейд"
                end
            end
        end
    end
    if s.mode=="down" then hud.job.Text=system.byId.port.name.."   /   Возвращение через "..(s.recoverIn or 0).." с" end
    hud.aim.Visible=s.mode=="space" and (s.target~=nil or s.pvpTarget~=nil)
    if s.mode=="space" and s.pvp then hud.extra.Text="P  Игрок PvP  •  Z  NPC  •  H  Уход" end
    -- During autopilot, keep the near line's phase/ETA and use the quiet
    -- existing job line for this optional server-authorised radio contact.
    if s.mode=="space" and s.civilRelay and s.safe and not s.zone and not s.danger and not s.pvp
        and not s.rocketAlert and not s.elitePhase and not s.target and not s.pvpTarget and not site
        and not s.scan and not s.research and not s.rareStage and not s.archiveProgress and not s.neutralProgress
        and s.speedRelayLeft==nil and not inOutlands(s) and not inRaid(s)
        and not A.bossAt(p,s.mode,s.pos) and not A.archiveAt(p,s.mode,s.pos) and not A.neutralAt(p,s.mode,s.pos)
        and not A.surveyAt(system,s.pos) then
        local rare=A.rareEvents[s.rareEvent or 0]
        if not rare or (s.pos-rare.pos).Magnitude>1300 then
            if s.nav then hud.job.Text="F   Радио: "..s.civilRelay.."  •  курс сохранится"
            else hud.near.Text="F   Связь: "..s.civilRelay end
        end
    end
    -- The primary goal occupies the existing job line only in quiet
    -- ordinary space; combat, local interactions and chosen specialist
    -- activities keep their original, more specific messages.
    if s.mode=="space" and not s.zone and not s.danger and not s.pvp and not s.rocketAlert and not s.elitePhase
        and not s.target and not s.pvpTarget and not s.scan and not s.research and not s.rareStage
        and not s.archiveProgress and not s.neutralProgress and not s.civilRelay and s.speedRelayLeft==nil
        and not inOutlands(s) and not inRaid(s) and not s.stationPortal and not s.raidPortal
        and not A.bossAt(p,s.mode,s.pos) and not A.archiveAt(p,s.mode,s.pos) and not A.neutralAt(p,s.mode,s.pos) then
        local rare=A.rareEvents[s.rareEvent or 0]
        if not rare or (s.pos-rare.pos).Magnitude>1300 then
            local main=currentGoal(s,site,dest,goal,job,stats)
            if main then hud.job.Text=main end
        end
    end
    local loom=firstTips and not object and optionalLoom(s)
    if loom then
        hud.extra.Text="Необязательно: L Архив Линзы • "..loom.seconds.." с / +"..loom.reward.." кр."
    end
    local factory=tycoonUI.state(s)
    if s.mode=="space" and factory and factory.manualPhase~="empty" and s.safe and not s.danger and not s.pvp
        and not s.target and not s.pvpTarget and not s.rocketAlert and not s.elitePhase and not s.rareStage
        and not s.archiveProgress and not s.research and not s.stationProject and not s.stationProgress
        and not s.neutralProgress and not s.civilRelay and s.speedRelayLeft==nil and not mouseMode then
        local dest=tycoonUI.destination(s)
        if factory.pending then hud.extra.Text="Груз: подтверждение • подождите"
        elseif dest then hud.extra.Text="Груз: "..dest.name.." • "..(selected==dest.index and "G курс" or "M карта") end
    end
    if canWalkEnter(s) then
        hud.action.Text="На станцию"
        hud.extra.Text="Грузовой причал  •  F — выйти из корабля"
    end
    -- Replace just the existing third control line, never any combat/context alert.
    if s.mode=="space" and firstFlightEligible(p) and s.safe and not s.zone and not s.danger and not s.pvp
        and not s.target and not s.pvpTarget and not s.rocketAlert and not s.elitePhase
        and not s.nav and not mouseMode and not object and not s.rareStage and not s.archiveProgress
        and not s.research and not s.neutralProgress and not s.civilRelay and s.speedRelayLeft==nil
        and (not site or site.id=="port" or site.id=="belt") then
        local hint
        if p.progress>=A.jobs[p.job].goal or A.cargo(p)>=stats.hold then
            hint="H — вернитесь в порт"
        elseif site and site.id=="belt" then
            hint=s.speed>10 and "X — остановитесь у Россыпи"
                or s.mine>0 and "Бур остывает — подождите"
                or "F — добыть руду ("..p.progress.."/"..A.jobs[p.job].goal.." т)"
        elseif dest and dest.id=="belt" then
            hint="G — курс к Россыпи"
        else
            hint="M — найдите Россыпь на карте"
        end
        hud.extra.Text="Первый полёт: "..hint
    end
    if hud.touch then
        local t=hud.touch
        t.frame.Visible=s.mode=="space" or surface
        local warning=s.danger or s.pvp or s.rocketAlert or s.elitePhase
        t.goal.Text=(warning and hud.zone.Text.." • "..hud.job.Text or hud.job.Text.."\n"..hud.near.Text)
        if not warning and s.mode=="space" and firstFlightEligible(p) and job and job.id=="ore" then
            local goalText="Руда "..p.progress.."/"..job.goal.." т • "
            if p.progress>=job.goal or A.cargo(p)>=stats.hold then goalText..="Домой, затем сдайте контракт"
            elseif s.nav=="belt" then goalText..="Автопилот к Россыпи"
            elseif site and site.id=="belt" then
                goalText..=s.speed>10 and "Стоп у Россыпи" or (s.mine or 0)>0 and "Дождитесь бура" or "Нажмите Добыть"
            else goalText..="Курс к Россыпи" end
            t.goal.Text=goalText
        end
        t.map.Visible=not surface
        t.course.Text=surface and "К точке" or "Курс"
        t.home.Text=surface and "Взлёт" or "Домой"
        local special=hud.action.Text~="M   Карта" and not surface
        t.action.Text=special and hud.action.Text or surface and "Действие" or site and site.id=="belt" and ((s.mine or 0)>0 and ("Бур "..math.ceil(s.mine).." с") or "Добыть") or "Действие"
        t.action.Visible=hud.action.Visible
        hud.action.Visible=false hud.returnToPort.Visible=false
        hud.mouse.Visible=false hud.tip.Visible=false
    end
    if UI.activity and UI.activity.enabled then
        for _,r in ipairs(hud.rows) do r.Visible=false end
        for _,r in ipairs(hud.liveTasks) do r.Visible=false end
        hud.pin.Visible=false
        hud.tasks.Visible=s.mode=="space"
        hud.tasks.Size=off(254,28)
        hud.controls.Position=off(0,34)
        hud.detail.Position=off(0,72)
        hud.sideHeight=170
        hud.side.Size=off(254,170)
    end
    UI.activityUpdate(s)
end

-- Existing contact information gets a non-colour cue even while the name
-- is intentionally hidden by a selected target. No extra GUI instances.
local contactShapes={
    site={w=10,h=10,rotation=45,dw=6,dh=6,drot=0},
    npc={w=10,h=10,rotation=45,dw=5,dh=5,drot=45},
    player={w=12,h=12,rotation=0,dw=7,dh=7,drot=0},
    courier={w=15,h=8,rotation=0,dw=9,dh=4,drot=0},
    freight={w=18,h=10,rotation=0,dw=11,dh=5,drot=0},
    escort={w=8,h=16,rotation=45,dw=4,dh=9,drot=45},
}
-- Server-issued public rental contacts are neither players nor combat objects.
local function convoyRole(e)
    local cfg=A.settlement
    if not (cfg and cfg.enabled==true and cfg.tycoon==true and cfg.tycoonRental==true and cfg.rentalEscortsReady==true
        and e.freight==true and e.rental==true and e.visualOnly==true and not e.courier and not e.service and not e.raid
        and e.mode=="space" and type(e.id)=="string" and #e.id<=80) then return nil end
    if e.escort==true then
        local parent=e.parentId
        if e.ship==2 and e.hull==2 and type(parent)=="string" and parent:match("^freight:[%w_:%-]+$")
            and (e.id==parent..":escort:1" or e.id==parent..":escort:2") then return "escort" end
    elseif e.ship==4 and e.hull==4 and e.id:match("^freight:[%w_%-]+$") then
        return "freight"
    end
end
local function contactRole(e,convoy)
    if convoy then return convoy end
    if e.courier then return "courier" end
    return e.ship and "player" or "npc"
end
local function contactIcon(m,role)
    role=role or "site"
    if m.role==role then return end
    local shape=contactShapes[role]
    m.icon.Size=off(shape.w,shape.h)
    m.icon.Position=off(-shape.w*.5,-shape.h*.5)
    m.icon.Rotation=shape.rotation
    m.role=role
end
local function contactDot(id,dot,role)
    role=role or "site"
    local shape=contactShapes[role]
    if dotRoles[id]~=role then
        dot.Size=off(shape.dw,shape.dh)
        dot.Rotation=shape.drot
        dotRoles[id]=role
    end
    -- Preserve the original six-pixel blip centre for all three shapes.
    return (6-shape.dw)*.5,(6-shape.dh)*.5
end
local function mark(id,pos,txt,color,showOffscreen,cam,width,height,role)
    local m=markers[id]
    if not m then
        local f=box(flight,0,0,2,2,ink,1)
        f.Visible=false -- an offscreen early return must never flash at the default origin
        local icon=box(f,-5,-5,10,10,color,1)
        icon.Rotation=45
        local stroke=Instance.new("UIStroke")
        stroke.Thickness=2
        stroke.Parent=icon
        local name=label(f,-113,12,226,20,"",14,color,bold,center)
        name.TextStrokeTransparency=.4
        m={f=f,icon=icon,stroke=stroke,name=name}
        markers[id]=m
    end
    contactIcon(m,role)
    local p=cam:WorldToViewportPoint(pos)
    local x,y=p.X/scale.Scale-width*.5,p.Y/scale.Scale-height*.5
    if p.Z<0 then x,y=-x,-y end
    local k=math.max(math.abs(x)/(width*.5-108),math.abs(y)/(height*.5-146),1)
    if p.Z<0 then
        if math.abs(x)+math.abs(y)<1 then x=1 end
        k=math.max(math.abs(x)/(width*.5-108),math.abs(y)/(height*.5-146))
    end
    if not showOffscreen and (k>1 or p.Z<0) then return end
    m.f.Visible=true
    m.f.Position=off(width*.5+x/k,height*.5+y/k)
    m.name.Position=off(-113,color==ice and -38 or 15)
    m.stroke.Color=color
    m.name.TextColor3=color
    m.name.Text=txt
end

-- Rental IDs are unique per trip, unlike the fixed ordinary contact IDs.
-- Dispose their old dots/labels on disappearance, or an endless session
-- would keep a hidden instance for every past rental and escort.
local convoyMarks={}
local function pruneConvoyMarks(all)
    for id in pairs(convoyMarks) do
        if all or not (dots[id] and dots[id].Visible) then
            if markers[id] then markers[id].f:Destroy();markers[id]=nil end
            if dots[id] then dots[id]:Destroy();dots[id]=nil end
            dotRoles[id]=nil;convoyMarks[id]=nil
        end
    end
end

-- Fixed chart/NPC keys are a small reusable cache. Player IDs and
-- repeating raid event IDs are session-unbounded, so release only those
-- no longer present in the authoritative packet (not merely out of view).
local hudMarkerPacket={}
local function pruneHudMarkers(s,contacts)
    if hudMarkerPacket.snapshot==s and hudMarkerPacket.contacts==contacts then return end
    hudMarkerPacket.snapshot,hudMarkerPacket.contacts=s,contacts
    local live={}
    for _,e in ipairs(contacts) do live[e.id]=true end
    if s.mode=="space" and inRaid(s) and s.raid.optIn then
        for _,m in ipairs(s.raid.markers or {}) do live["raidLoot:"..m.id]=true end
    end
    local function expired(id)
        return type(id)=="string" and not live[id] and (string.match(id,"^p%-?%d+$") or string.sub(id,1,9)=="raidLoot:")
    end
    for id,m in pairs(markers) do
        if expired(id) then m.f:Destroy();markers[id]=nil end
    end
    for id,dot in pairs(dots) do
        if expired(id) then dot:Destroy();dots[id]=nil;dotRoles[id]=nil end
    end
end

function UI.render(cam,contacts)
    local size=cam.ViewportSize
    if size~=lastView then
        scale.Scale=math.max(.1,math.min(size.X/1160,size.Y/660))
        root.Size=off(size.X/scale.Scale,size.Y/scale.Scale)
        lastView=size
        -- Native walking HUD remains readable even when flight HUD is scaled.
        walkUI.scale.Scale=math.min(math.max(1,.9/scale.Scale),size.X/(434*scale.Scale))
    end
    if hud.touch then
        local t=hud.touch
        local factor=scale.Scale
        local tl,br=guiService:GetGuiInset()
        local safeLeft,safeRight=tl.X,br and br.X or 0
        local safeBottom=br and br.Y or 0
        local width=math.max(1,math.min(380,size.X-safeLeft-safeRight-16))
        local x=(size.X-width+safeLeft-safeRight)*.5
        local y=size.Y-safeBottom-136
        -- Chat usually occupies the upper left. On short landscape screens
        -- with bottom inset, put the tray beside it rather than cover it.
        local left,right=size.X,0
        local function include(region)
            if not region or region.AbsoluteSize.Y<=0 or region.AbsoluteSize.X<=0 then return end
            local px,py=region.AbsolutePosition.X,region.AbsolutePosition.Y
            if py<y+128 and py+region.AbsoluteSize.Y>y then
                left=math.min(left,px) right=math.max(right,px+region.AbsoluteSize.X)
            end
        end
        local window=textChat:FindFirstChildOfClass("ChatWindowConfiguration")
        local bar=textChat:FindFirstChildOfClass("ChatInputBarConfiguration")
        if window and window.Enabled then include(window) end
        if bar and bar.Enabled then include(bar) end
        if right>left and x<right and x+width>left then
            if right+8+width<=size.X-safeRight-8 then x=right+8
            elseif left-8-width>=safeLeft+8 then x=left-8-width end
        end
        local stamp=table.concat({size.X,size.Y,factor,width,x,safeBottom},":")
        if stamp~=t.layoutStamp then
            t.layoutStamp=stamp
            t.scale.Scale=1/factor
            t.frame.Size=off(width,128)
            t.frame.Position=UDim2.new(.5,(x+width*.5-size.X*.5)/factor,1,-(safeBottom+8)/factor)
            t.goal.Size=off(width-12,28)
            local a=(width-22)/3
            local b=(width-16)/2
            t.course.Position=off(5,32) t.course.Size=off(a,44)
            t.map.Position=off(11+a,32) t.map.Size=off(a,44)
            t.home.Position=off(17+2*a,32) t.home.Size=off(a,44)
            t.action.Position=off(5,80) t.action.Size=off(b,46)
            t.stop.Position=off(11+b,80) t.stop.Size=off(b,46)
            local bottom=(safeBottom+146)/factor
            hud.info.Position=UDim2.new(0,26,1,-bottom)
            hud.nav.Position=UDim2.new(1,-26,1,-bottom)
            hud.aim.Position=UDim2.new(.5,0,1,-bottom-58)
        end
    end
    if upgradeOpen and refreshMap then refreshMap() end
    if snap then pruneHudMarkers(snap,contacts) end
    if not snap or not flight.Visible then pruneConvoyMarks(true);return end
    local s=snap
    local w,h=size.X/scale.Scale,size.Y/scale.Scale
    for _,m in pairs(markers) do m.f.Visible=false end
    for _,dot in pairs(dots) do dot.Visible=false end
    if s.mode=="down" then pruneConvoyMarks(true);return end
    local flat=Vector3.new(s.dir.X,0,s.dir.Z).Unit
    local function blip(id,pos,color,role)
        if not dots[id] then dots[id]=box(hud.radar,0,0,6,6,color) end
        local dx,dy=contactDot(id,dots[id],role)
        local d=pos-s.pos
        local v=Vector2.new(d:Dot(flat:Cross(Vector3.yAxis)),-d:Dot(flat))/29
        -- Leave nearby contacts legible, compress distant bearings into the outer band.
        if v.Magnitude>30 then
            v=v.Unit*math.min(65,30+(v.Magnitude-30)/6)
        end
        dots[id].BackgroundColor3=color
        dots[id].Position=off(71+v.X+dx,71+v.Y+dy)
        dots[id].Visible=true
    end
    if s.mode=="surface" and system.id=="rune" then
        local b=A.beacons[s.p.beacons+1]
        if b then
            mark("beacon",b.pos,b.name.."  "..math.floor((b.pos-s.pos).Magnitude).." м",amber,true,cam,w,h)
            blip("beacon",b.pos,amber)
        end
    elseif s.mode=="surface" then
        local pos=A.surface+A.samples[s.sample]
        mark("sample",pos,"Образец  "..math.floor((pos-s.pos).Magnitude).." м",amber,true,cam,w,h)
        blip("sample",pos,amber)
    elseif s.mode=="space" then
        local stationCourse=activeStationCourse(s)
        if stationCourse and (not s.nav or s.nav==stationCourse.id) then
            local id=stationCourse.id
            blip(id,stationCourse.pos,amber)
            mark(id,stationCourse.pos,stationCourseTitle(s,stationCourse).."  "..lengthText((stationCourse.pos-s.pos).Magnitude),amber,true,cam,w,h)
        end
        local point=productionPoint(s)
        local production=productionState(s)
        if point and production and production.activeTask and not s.nav and not stationCourse then
            local id="stationCommission:"..production.nextStep.action
            blip(id,point.pos,amber)
            mark(id,point.pos,production.activeTask.title.."  "..lengthText((point.pos-s.pos).Magnitude),amber,true,cam,w,h)
        end
        if inRaid(s) and s.raid.optIn then
            for _,m in ipairs(s.raid.markers or {}) do
                local id="raidLoot:"..m.id
                local d=(m.pos-s.pos).Magnitude
                blip(id,m.pos,amber)
                mark(id,m.pos,"Контейнер "..m.index.."  "..lengthText(d),amber,false,cam,w,h)
            end
        end
        local note=A.neutralNext(s.p)
        if note and note.system==system.id and not s.nav then
            local dist=(note.pos-s.pos).Magnitude
            if neutralTracking or dist<850 then
                blip(note.id,note.pos,ice)
                mark(note.id,note.pos,"Наблюдение  "..lengthText(dist),ice,neutralTracking,cam,w,h)
            end
        end
        local signal=system.courses[selected]
        local rare=A.rareEvents[s.rareEvent or 0]
        if rare and validObject(rare.site,s) and (not signal or signal.id~=rare.id) and (s.pos-rare.pos).Magnitude<1300 then
            blip(rare.id,rare.pos,amber)
            mark(rare.id,rare.pos,rare.name.."  "..lengthText((rare.pos-s.pos).Magnitude),amber,false,cam,w,h)
        end
        local archive=A.archiveNext(s.p)
        if archive and validObject(archive.site,s) and (not signal or signal.id~=archive.id) and (s.pos-archive.pos).Magnitude<1300 then
            blip(archive.id,archive.pos,ice)
            mark(archive.id,archive.pos,archive.name.."  "..lengthText((archive.pos-s.pos).Magnitude),ice,false,cam,w,h)
        end
        if signal and signal.index>100 and not signal.stationProject and (not (signal.archive or signal.rare) or validObject(signal,s)) then
            blip(signal.id,signal.pos,amber)
            mark(signal.id,signal.pos,signal.name.."  "..lengthText((signal.pos-s.pos).Magnitude),amber,true,cam,w,h)
        end
        for i,v in ipairs(system.sites) do
            local dist=(v.pos-s.pos).Magnitude
            local main=s.nav==v.id or object==v or (not s.nav and not object and selected==i)
            -- A passive dot colour must not replace the active route or selection.
            blip(v.id,v.pos,not main and s.waypointSite==v.id and blue or ice)
            if (not s.target or s.nav) and (main or dist<950) and dist>70 and not (v.id=="rift" and dist<800) then
                mark(v.id,v.pos,v.name.."  "..lengthText(dist),ice,main,cam,w,h)
            end
        end
    end
    for _,e in ipairs(contacts) do
        local dist=(e.pos-s.pos).Magnitude
        if dist>2000 or e.id=="p"..Players.LocalPlayer.UserId or (e.mode or "space")~=s.mode then continue end
        local convoy=convoyRole(e)
        if (e.freight or e.rental or e.escort) and not convoy then continue end
        if convoy then convoyMarks[e.id]=true end
        local active=not convoy and (e.id==s.target or e.id==s.pvpTarget)
        local color=convoy and (convoy=="escort" and blue or ice) or (e.ship and (active and s.pvpTarget and red or ice) or red)
        local role=contactRole(e,convoy)
        blip(e.id,e.pos,color,role)
        dots[e.id].BackgroundTransparency=math.clamp((dist-1550)/450,0,1)
        if dist<950 or active then
            local name=convoy=="freight" and "Фрахт" or convoy=="escort" and ("Эскорт "..string.sub(e.id,-1)) or e.name or A.enemies[e.id].name
            local shown=e.ship and not e.courier and not convoy and ("Игрок: "..name) or name
            local txt=(active and "[ "..shown.." ]" or shown).."  "..math.floor(dist).." м"
            if (s.target or s.pvpTarget) and not active then txt="" end
            mark(e.id,e.pos,txt,color,active,cam,w,h,role)
            local fade=active and 0 or math.clamp((dist-650)/300,0,1)
            markers[e.id].stroke.Transparency=fade
            markers[e.id].name.TextTransparency=fade
            markers[e.id].name.TextStrokeTransparency=.4+.6*fade
            if active then
                hud.aim.Visible=true
                hud.focus.Text=name.."   /   "..e.state.."   /   "..math.ceil(e.shield+e.armor+e.hp).." HP"
                hud.range.Text=s.pvpTarget and "PvP  •  B / ЛКМ  •  Z отмена" or (s.track and "АВТО" or "РУЧНОЕ").."    "..(dist>A.range and "Вне дальности лазера" or "Лазер в зоне")..(A.ships[s.p.ship].rockets>0 and "    R  "..math.floor(s.lock*100).."%" or "")
            end
        end
    end
    pruneConvoyMarks(false)
end
return UI
