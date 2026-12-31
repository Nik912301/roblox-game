-- Local layout harness. Only mock UI primitives and invoke the game's UI functions.
local baseline=false
                local camera={}
                local workspace={CurrentCamera=camera}
                function camera:WorldToViewportPoint(p)
                    return {X=self.ViewportSize.X/2+p.X*.01,Y=self.ViewportSize.Y/2+p.Y*.01,Z=2},true
                end
local op={}
                local function vec(x,y) return setmetatable({X=x,Y=y},op) end
                function op.__mul(a,b) return vec(a.X*b,a.Y*b) end
                function op.__sub(a,b) return {Magnitude=math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2)} end
local v3
local function sub(a,b) return v3(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
v3=function(x,y,z)
    return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},{
        __sub=sub,__add=function(a,b) return v3(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end,
        __mul=function(a,n) return v3(a.X*n,a.Y*n,a.Z*n) end,
        __eq=function(a,b) return (a-b).Magnitude==0 end,
        __index=function(a,k)
            if k=="Unit" then local m=a.Magnitude; return m==0 and v3(0,0,0) or v3(a.X/m,a.Y/m,a.Z/m) end
        end
    })
end
local Vector2={new=vec}
local Vector3={new=v3,zero=v3(0,0,0)}
--POSTALCAMERA--
local Color3={fromRGB=function(...) return {...} end}
local UDim2={
    new=function(a,b,c,d) return {a,b,c,d} end,
    fromOffset=function(x,y) return {0,x,0,y} end,
    fromScale=function(x,y) return {x,0,y,0} end,
}
local Enum={ApplyStrokeMode={Border="Border"},CoreGuiType={Chat="Chat"},TextXAlignment={},TextYAlignment={Top="Top"},Font={},ZIndexBehavior={},HorizontalAlignment={Left="Left",Right="Right"},ScrollingDirection={XY="XY"}}
local Instance={}
local methods={}
function methods:GetChildren() return table.clone(self.children) end
function methods:ClearAllChildren() self.children={} end
function methods:Destroy() table.remove(self.Parent.children,table.find(self.Parent.children,self)) end
function methods:FindFirstChild(name) return self[name] end
function methods:WaitForChild(name) return assert(self[name]) end
function methods:IsA(name) return self.class==name or (name=="GuiObject" and self.class=="Frame") end
function Instance.new(class,parent)
    local self=setmetatable({class=class,children={},Scale=1,Visible=true,Enabled=true,AnchorPoint=vec(0,0),Position={0,0,0,0},
        Activated={Connect=function(s,fn) s.fn=fn end}},{
        __index=methods,__newindex=function(t,k,v)
            if k=="Parent" and v then table.insert(v.children,t) end
            rawset(t,k,v)
        end})
    if parent then self.Parent=parent end
    return self
end
local gui=Instance.new("PlayerGui")
local player=Instance.new("Player")
player.PlayerGui=gui
local window={Enabled=true}
local bar={Enabled=true}
local chat={FindFirstChildOfClass=function(_,k)
    return (k=="ChatWindowConfiguration" and window) or bar
end}
local coreChat=true
local starterGui={GetCoreGuiEnabled=function(_,kind) assert(kind==Enum.CoreGuiType.Chat) return coreChat end,SetCoreGuiEnabled=function(_,kind,enabled) assert(kind==Enum.CoreGuiType.Chat) coreChat=enabled end}
local services={Players={LocalPlayer=player},TextChatService=chat,StarterGui=starterGui,GuiService={GetGuiInset=function() return vec(0,58) end}}
local game={GetService=function(_,k) return services[k] end,ReplicatedStorage={Perigee={}}}
local A=(function()
--ATLAS--
end)()
local Chapter=(function()
               local A=A
               --CHAPTER--
            end)()
            game.ReplicatedStorage.Perigee.Chapter=Chapter
            local function require(x) return x or A end
-- Legacy layout fixtures exercise existing screens, not the separate activity modal.
-- The dedicated activity fixture supplies the real module instead of this stub.
game.ReplicatedStorage.Perigee.ActivityUI={new=function()
    local view={opened=false}
    function view:update() end
    function view:close() self.opened=false end
    function view:toggle() self.opened=not self.opened end
    return view
end}
local script={Parent={WaitForChild=function(_,name) return game.ReplicatedStorage.Perigee[name] or {click=function() end} end}}
--TREE_MODULES--
local UI=(function()
--UI--
end)()
local profile={system="SYSTEM_ID",cells=3,silk=2,completed={},seen={lab=true,jade=true},beacons=1,level={gun=0,hp=0,shield=0,speed=0,hold=0},ship=1,owned={["1"]=true},credits=100,job=1,progress=0,ore=0,kills=0,
rep={["Артель"]=0,["Дозор"]=0,["Пепел"]=0,["Спектр"]=0}}
profile.survey={window=4,paid=0,samples=0,pass=0,found={}}
profile.lots={cells={{origin="nacre",cost=10,count=3}},silk={},ore={}}
Chapter.restore(profile) local s={now=3600,power=1,p=profile,mode="dock",seq=0,pos=Vector3.zero,storage="session",hp=110,shield=90,armor=55,energy=100,speed=0,ammo=6,mine=0,reload=0}
local function none() error("Unexpected game action") end
local issued,index,turned=nil,nil,0 UI.build(function(cmd,n) issued,index=cmd,n end,function() turned+=1 end)
local root=gui.children[1].children[1]
local X,Y,left,top,right,bottom
local seen,pages,cases=0,0,0
local function verify()
    local buttons={}
    local navs={}
    local function walk(t,x,y,w,h,scale,viewport)
        if not t.Visible or t.class=="UIScale" or t.class=="UIStroke" then return end
        local parentScale=scale
        for _,child in ipairs(t.children) do
            if child.class=="UIScale" then scale*=child.Scale end
        end
        local p,size=t.Position,t.Size
        local a,b=w*size[1]+size[2]*scale,h*size[3]+size[4]*scale
        x+=p[1]*w+p[2]*parentScale-t.AnchorPoint.X*a
        y+=p[3]*h+p[4]*parentScale-t.AnchorPoint.Y*b
        if t.class=="ScrollingFrame" and t.ScrollingEnabled then
            if viewport then
                -- Nested graph viewport is reachable via its parent's bounded canvas.
                assert(x>=viewport.x-.05 and y>=viewport.y-.05 and x+a<=viewport.x+viewport.cw+.05 and y+b<=viewport.y+viewport.ch+.05,"nested viewport outside canvas")
            else
                assert(x>=0 and x+a<=X+.05 and y>=57 and y+b<=Y+.05,"scroll viewport offscreen")
                if coreChat and right>left then assert(x>=right or x+a<=left or y>=bottom or y+b<=top,"scroll viewport overlaps chat") end
            end
            local visibleW,visibleH=viewport and math.min(viewport.w,a) or a,viewport and math.min(viewport.h,b) or b
            viewport={x=x,y=y,w=visibleW,h=visibleH,cw=t.CanvasSize[2]*scale,ch=t.CanvasSize[4]*scale}
            assert(viewport.w>=22 and viewport.h>=22,"scroll viewport unusable")
        end
        if t.class=="TextButton" then
            if viewport then
                -- A scrollable target is reachable anywhere in its canvas.
                assert(x>=viewport.x-.05 and y>=viewport.y-.05 and x+a<=viewport.x+viewport.cw+.05 and y+b<=viewport.y+viewport.ch+.05,t.Text.." outside scroll canvas")
                assert(math.min(a,viewport.w)>=10 and math.min(b,viewport.h)>=10,t.Text.." unreachable in viewport")
            else
                assert(x>=0 and x+a<=X+.02 and y>=57 and y+b<=Y+.02,t.Text.." offscreen "..x.." "..y)
                if coreChat and right>left then
                    assert(x>=right or x+a<=left or y>=bottom or y+b<=top,string.format("%s overlap at %dx%d (%.1f,%.1f + %.1fx%.1f) chat %.1f..%.1f %.1f..%.1f page %d",t.Text,X,Y,x,y,a,b,left,right,top,bottom,pages))
                end
            end
            -- New two-row navigation must have readable targets and no sibling collisions.
            if t.Text=="Полёт" or t.Text=="Корабль" or t.Text=="Торговля" or t.Text=="Задания"
                or t.Text=="База" or t.Text=="Модули" or t.Text=="Верфь" or t.Text=="Контракты" or t.Text=="Трюм" or t.Text=="Рынок" or t.Text=="Фракции" or t.Text=="Назад" or t.Text=="K  Палата 7" then
                if s.mode=="dock" then
                    assert(t.TextSize*scale>=10 and math.min(a,viewport and viewport.w or X)>=22 and math.min(b,viewport and viewport.h or Y)>=22,t.Text.." small menu target")
                    for _,q in ipairs(navs) do
                        if q.parent==t.Parent then assert(x+a<=q.x+.05 or q.x+q.w<=x+.05 or y+b<=q.y+.05 or q.y+q.h<=y+.05,t.Text.." overlaps "..q.text) end
                    end
                    table.insert(navs,{parent=t.Parent,x=x,y=y,w=a,h=b,text=t.Text})
                end
            end
            buttons[t.Text]=t.Activated.fn
            seen+=1
        end
        for _,v in ipairs(t.children) do walk(v,x,y,a,b,scale,viewport) end
    end
    walk(root,0,0,X,Y,1)
    assert(next(buttons))
    pages+=1
    return buttons
end

local function dockTab(name)
    local group=({["База"]="Полёт",["Помощь пилоту"]="Полёт",["Модули"]="Корабль",["Верфь"]="Корабль",
        ["Рынок"]="Торговля",["Трюм"]="Торговля",["Фракции"]="Задания",["Журнал"]="Задания",["K  Палата 7"]="Задания"})[name]
    local buttons=verify()
    if not buttons[name] and group then
        local before,prior=issued,index
        assert(buttons[group],group)()
        assert(issued==before and index==prior,"group navigation sent command")
        buttons=verify()
    end
    assert(buttons[name],name)()
end
for _,size in ipairs({{1455,805},{1920,1080},{1280,720},{1024,576},{800,600},{640,360},{390,844},{844,390},{1366,768}}) do
    X,Y=unpack(size)
    root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0)
    camera.ViewportSize=vec(X,Y)
    for _,kind in ipairs(baseline and {"legacy"} or {"none","modern","legacy","wide","input"}) do
        cases+=1
        local function setChat(onRight)
            local w=kind=="none" and 0 or math.min(kind=="wide" and 520 or 412,X*(kind=="wide" and .85 or .45))
            left,top=onRight and X-w or 0,58
            right,bottom=left+w,math.min(305,Y*.61)
            window.Enabled=kind=="modern" or kind=="wide"
            bar.Enabled=window.Enabled or kind=="input"
            window.AbsoluteSize=vec(w,bottom-top-42)
            window.AbsolutePosition=vec(left,top)
            bar.AbsoluteSize=vec(w,42)
            bar.AbsolutePosition=vec(left,bottom-42)
            gui.Chat=nil
            if kind=="legacy" then
                gui.Chat=Instance.new("ScreenGui")
                local frame=Instance.new("Frame",gui.Chat)
                frame.AbsoluteSize=vec(w,bottom-top)
                frame.AbsolutePosition=vec(left,top)
            end
        end
        setChat(kind~="legacy")
        s.mode="dock"
        s.seq+=1
        UI.update(s)
        UI.render(camera,{})
        UI.update(s)
        if not baseline then assert(window.HorizontalAlignment=="Right") end
        local buttons=verify()
        issued,index=nil,nil
        if cases==1 then
            -- Real shared helper is required, not the generic Atlas fallback.
            assert(game.ReplicatedStorage.Perigee.UpgradeTree and game.ReplicatedStorage.Perigee.SettlementRules)
            buttons["Корабль"]() verify()["Развитие"]()
            assert(verify()[A.ships[1].name.." • Готово"] and not issued,"upgrade tree missing in generic layout")
            verify()["× Закрыть"]()
            dockTab("База")
        end
        dockTab("Помощь пилоту")
        local help=verify()
        assert(help["Назад"] and help["Полёт"] and help["Корабль"] and help["Торговля"] and help["Задания"])
        assert(not help["Верфь"] and not help["Рынок"],"unrelated options clutter the group")
        help["Назад"]() assert(verify()["База"] and not issued)
        dockTab("Помощь пилоту")
        help=verify()
        assert(help["К контрактам"] and help["К модулям"] and not issued,"opening help sent command")
        local function hasLesson(item,text)
            if not item.Visible then return false end
            if item.class=="TextLabel" and item.Text==text then return true end
            for _,child in ipairs(item.children) do if hasLesson(child,text) then return true end end
            return false
        end
        if cases==1 then assert(hasLesson(root,"ПЕРВЫЕ ШАГИ  •  0/5"),"unearned lessons") end
        help["К модулям"]()
        dockTab("Помощь пилоту")
        verify()["К контрактам"]()
        if (profile.system=="thalas" or profile.system=="rune") and X==640 and Y==360 and kind=="none" then
            local sys=A.systems[profile.system]
            local dest=profile.system=="thalas" and "arch" or "echo"
            local text=profile.system=="thalas" and "Артель: Арка свободна" or "Спектр: архивный канал свободен"
            local old={}
            local keys={"mode","nav","pos","safe","zone","danger","pvp","speedRelayLeft","rareStage","archiveProgress","research","now"}
            for _,k in ipairs(keys) do old[k]=s[k] end
            local a,b=sys.byId.gate.pos,sys.byId[dest].pos
            local function has(item)
                if not item.Visible then return false end
                if item.class=="TextLabel" and string.find(item.Text,text,1,true) then return true end
                for _,child in ipairs(item.children) do if has(child) then return true end end
                return false
            end
            for i=0,100 do assert(A.safeLane(sys,a+(b-a)*(i/100)) and A.protected(sys,a+(b-a)*(i/100))) end
            s.mode="space" s.safe=true s.zone=nil s.danger=false s.pvp=nil s.speedRelayLeft=nil s.rareStage=nil s.archiveProgress=nil s.research=nil
            s.now=1000000 s.nav=dest s.pos=a s.seq+=1 UI.update(s)
            s.pos=a+(b-a)*.4 UI.update(s) assert(has(root) and not issued,"radio absent or command issued")
            verify()
            s.now+=5 UI.update(s) assert(not has(root))
            s.pos=a+(b-a)*.5 s.now+=90 UI.update(s) assert(not has(root),"repeat same leg")
            s.nav=nil UI.update(s) s.nav=dest UI.update(s) assert(not has(root),"mid-route rearm")
            s.mode="dock" UI.update(s) s.mode="space" s.pos=a+(b-a)*.4 UI.update(s) assert(not has(root),"rejoin mid-leg")
            s.nav=nil UI.update(s) s.pos=a s.nav=dest s.now+=90 UI.update(s)
            s.pos=a+(b-a)*.4 s.danger=true UI.update(s) assert(not has(root),"danger radio")
            s.danger=false UI.update(s) assert(not has(root),"unsafe leg rearmed")
            s.nav=nil UI.update(s) s.pos=a s.nav=dest s.now+=90 UI.update(s)
            s.pos=a+(b-a)*.4 UI.update(s) assert(has(root),"new safe leg")
            s.nav=nil UI.update(s) assert(not has(root),"cancelled leg radio")
            s.pos=a s.nav=dest UI.update(s) s.pos=a+(b-a)*.4 UI.update(s) assert(not has(root),"cooldown ignored")
            for _,k in ipairs(keys) do s[k]=old[k] end
            s.seq+=1 UI.update(s)
        end
        if profile.system=="thalas" and (cases==1 or (X==640 and Y==360 and kind=="none")) then
            local priorCompleted,priorSail,priorEnding,priorChapter,priorPostal=profile.completed,profile.sail,profile.ending,profile.chapter2,profile.postal
            local priorJade=profile.seen.jade
            profile.completed={} profile.sail=false profile.ending=nil profile.seen.jade=true
            s.seq+=1 UI.update(s)
            dockTab("Журнал")
            assert(not issued,"opening the relay journal starts flight")
            assert(verify()["Связь Арки ≤13.5 с  •  Начать"])()
            assert(issued=="speedRelay")
            issued,index=nil,nil
            -- Late postal routing must not hide this optional journal entry.
            profile.sail=true profile.ending="public"
            profile.chapter2=table.clone(priorChapter) profile.chapter2.done={C10=true}
            profile.postal={step=0}
            s.seq+=1 UI.update(s)
            dockTab("Журнал")
            assert(verify()["Связь Арки ≤13.5 с  •  Начать"] and not issued)
            profile.completed[A.speedRelay.receipt]=true
            s.seq+=1 UI.update(s)
            assert(hasLesson(root,"✓ "..A.speedRelay.title.."  /  проверка Арки"))
            assert(not verify()["Связь Арки ≤13.5 с  •  Начать"])
            local safe,danger,zone,risk,pvp=s.safe,s.danger,s.zone,s.risk,s.pvp
            local function hasPart(item,part)
                if not item.Visible then return false end
                if item.class=="TextLabel" and string.find(item.Text,part,1,true) then return true end
                for _,child in ipairs(item.children) do if hasPart(child,part) then return true end end
                return false
            end
            profile.completed[A.speedRelay.receipt]=nil
            s.mode="space" s.safe=true s.danger=false s.zone=nil s.pvp=nil
            s.speedRelayLeft=12.4 s.seq+=1 UI.update(s)
            assert(hasPart(root,"Реле 12.4 с"))
            s.speedRelayLeft=8 UI.update(s)
            assert(hasPart(root,"Реле 8.0 с") and not hasPart(root,"Реле 12.4 с"))
            s.safe=false s.danger=true s.zone="Опасность" s.risk=3 UI.update(s)
            assert(not hasPart(root,"Реле 8.0 с"),"timer hid the danger cue")
            s.speedRelayLeft=nil s.mode="dock" s.safe,s.danger,s.zone,s.risk,s.pvp=safe,danger,zone,risk,pvp
            profile.completed,profile.sail,profile.ending,profile.chapter2,profile.postal=priorCompleted,priorSail,priorEnding,priorChapter,priorPostal
            profile.seen.jade=priorJade
            s.seq+=1 UI.update(s)
            assert(verify()["Задания"])()
            assert(not issued)
        end
        if X==640 and Y==360 and kind=="none" then
            local sys=A.systems[profile.system]
            local old={}
            local keys={"mode","nav","pos","speed","vel","drive","safe","zone","danger","pvp","risk","rocketAlert","elitePhase"}
            for _,k in ipairs(keys) do old[k]=s[k] end
            s.mode="space" s.nav="gate" s.pos=Vector3.zero s.safe=true s.zone=nil s.danger=false s.pvp=nil s.rocketAlert=nil s.elitePhase=nil
            s.speed=0 s.vel=nil s.drive="maneuver" s.seq+=1 UI.update(s)
            assert(hasLesson(root,"Манёвр • время уточняется"),"unexplained pending ETA") verify()
            s.drive="cruise" s.speed=200 s.vel={Dot=function() return 200 end} UI.update(s)
            local _,_,eta=A.transit(s,A.stats(profile))
            assert(eta and hasLesson(root,"Крейсерский ход    •    ≈ "..eta.." с"),"valid ETA changed")
            s.vel=nil s.zone="Тревога" s.risk=3 s.danger=true UI.update(s)
            assert(hasLesson(root,"Крейсерский ход"),"danger pending ETA overlaid")
            s.zone=nil s.danger=false s.pvp="PVP" UI.update(s)
            assert(hasLesson(root,"Крейсерский ход"),"PvP pending ETA overlaid")
            s.pvp=nil s.rocketAlert=2 UI.update(s) assert(hasLesson(root,"Крейсерский ход"))
            s.rocketAlert=nil s.pos=sys.byId.gate.pos s.drive="approach" UI.update(s)
            assert(hasLesson(root,"Подход"),"arrival reported waiting ETA")
            s.nav=nil UI.update(s) assert(not hasLesson(root,"Подход • время уточняется"))
            for _,k in ipairs(keys) do s[k]=old[k] end
            s.seq+=1 UI.update(s) assert(not issued)
        end
        if cases==1 and profile.system=="nacre" then
            local contracts=verify()
            assert(contracts["Занято"] and not contracts["Принять"],"other contracts look available")
            contracts["Занято"]()
            assert(not issued,"busy contract sent rejected request")
            contracts["Отменить"]()
            assert(issued=="cancel" and index==1)
            issued,index=nil,nil
            profile.job=0 profile.progress=0
            s.seq+=1 UI.update(s)
            local function oreButton(t)
                if not t.Visible then return end
                if t.class=="TextButton" and t.Text=="Принять" and t.Position[4]==86 then return t.Activated.fn end
                for _,child in ipairs(t.children) do
                    local result=oreButton(child)
                    if result then return result end
                end
            end
            assert(oreButton(root))()
            assert(issued=="job" and index==2,"starter could not select ore")
            issued,index=nil,nil
            -- A cancelled job leaves no stale dangerous default course.
            s.mode="space"
            s.seq+=1 UI.update(s)
            UI.go()
            assert(issued=="nav" and index==A.byId[A.destination(profile,"space")].index and index~=A.byId.rift.index,"free flight default rift")
            issued,index=nil,nil
            s.mode="dock" profile.job=2
            s.seq+=1 UI.update(s)
            dockTab("Помощь пилоту")
            assert(hasLesson(root,"«Сырьё» уже принято. Вылет, G → Россыпь, F до 6 т, H домой — награда."),"new starter was told to cancel ore")
            dockTab("База")
            s.mode="space"
            s.seq+=1 UI.update(s)
            UI.go()
            assert(issued=="nav" and index==A.byId.belt.index,"accepted ore course lost")
            issued,index=nil,nil
            s.mode="dock" profile.job=1
            s.seq+=1 UI.update(s)
        end
        dockTab("База")
        assert(not issued,"help navigation sent command")
        buttons=verify()
        for _,tab in ipairs({"Модули","Верфь","Задания","Трюм","Рынок","Фракции","База"}) do
            dockTab(tab)
            buttons=verify()
        end
        if cases==1 or (X==640 and Y==360 and kind=="none") then
            -- A live preview uses a cloned profile, current fitting and server
            -- admission, while selection itself never requests a purchase.
            local priorSpecial,priorCredits=profile.special,profile.credits
            local priorShip,priorCells,priorSilk=profile.ship,profile.cells,profile.silk
            local priorBarge,priorHeavy=profile.owned["4"],profile.owned["5"]
            profile.ship=4 profile.owned["4"]=true profile.owned["5"]=nil
            profile.special={["4"]=2} profile.cells,profile.silk=20,0 profile.credits=6000
            s.seq+=1 UI.update(s)
            local barge=A.shipPreview(profile,4)
            assert(barge.owned and barge.boss and barge.freight and barge.capacity==58 and barge.stats.speed==68)
            local starter=A.shipPreview(profile,1)
            assert(starter.excess==8 and not starter.boss and not starter.freight and starter.stats.armor==0)
            local q=table.clone(profile) q.ship=5 q.legacyHold=nil
            local heavy=A.shipPreview(profile,5)
            assert(heavy.boss==A.bossEligible(q) and heavy.stats.armor==A.stats(q).armor)
            assert(profile.ship==4 and profile.cells==20 and profile.special["4"]==2 and profile.credits==6000)
            dockTab("Верфь")
            local priorGun,priorRelic=profile.level.gun,profile.relic
            profile.level.gun,profile.relic=3,nil
            s.seq+=1 UI.update(s)
            issued,index=nil,nil
            for i,expected in ipairs({"Лазер: 10→15 (-1) · Ракеты: нет слота", "Лазер: 20→35 (+19) · Ракеты: 4", "Лазер: 16→26 (+10) · Ракеты: 2", "Лазер: 11→16 (+0) · Ракеты: нет слота", "Лазер: 30→45 (+29) · Ракеты: 6"}) do
                assert(verify()[A.ships[i].name])()
                assert(hasLesson(root,expected),"Wrong candidate weapon preview: "..expected)
                assert(not issued and profile.ship==4 and profile.credits==6000,"Weapon preview changed active loadout")
            end
            profile.level.gun,profile.relic=priorGun,priorRelic
            s.seq+=1 UI.update(s)
            local list=verify()
            issued,index=nil,nil
            assert(list["Стриж"])()
            assert(not issued,"Preview initiated a ship command")
            local model,fit=UI.shipyardPreview()
            local starterProfile=table.clone(profile) starterProfile.ship=1
            assert(model==1 and fit==A.loadout(starterProfile),"wrong preview appearance")
            assert(profile.ship==4,"preview changed real hull")
            assert(verify()["Разгрузить"])()
            assert(not issued,"Overfull hull initiated a ship command")
            assert(verify()["Баржа"])()
            assert(not UI.shipyardPreview(),"active ship should use its existing model")
            assert(verify()["Активен"])()
            assert(not issued,"Active hull initiated duplicate purchase")
            profile.cells=0 s.seq+=1 UI.update(s)
            assert(verify()["Оплот"])()
            assert(UI.shipyardPreview()==5)
            assert(not issued,"Selection initiated purchase")
            assert(verify()["Купить 4900 кр."])()
            assert(issued=="ship" and index==5)
            issued,index=nil,nil
            -- The same authoritative first-purchase price is shown at 640x360.
            local priorCompleted,priorSail,priorScout=profile.completed,profile.sail,profile.owned["3"]
            profile.completed={} profile.sail=false profile.owned["3"]=nil profile.credits=1430
            s.seq+=1 UI.update(s)
            assert(verify()["Лоцман"])()
            assert(not issued and hasLesson(root,"Грант исследователя: 2200→1430 кр. · 0/5"))
            assert(hasLesson(root,"Нужно: Атлас Кромки, 3 архива, Полевой атлас, Экспедиция, Маяк P3"))
            assert(verify()["Не хватает"])()
            assert(not issued,"incomplete grant attempted purchase")
            profile.completed["faction:spectrumAtlas"]=true
            profile.completed["faction:spectrumDeepAtlas"]=true
            profile.completed["faction:fieldAtlas"]=true
            profile.completed[A.fieldStart]=true
            for _,row in ipairs(A.archiveTrail) do profile.completed[A.archiveKey(row)]=true end
            for _,row in ipairs(A.fieldRoute) do profile.completed[A.fieldKey(row)]=true end
            profile.sail=true
            s.seq+=1 UI.update(s)
            assert(hasLesson(root,"Нужно: Маяк P3") and verify()["Не хватает"])
            profile.completed["rare:rareBeacon"]=true
            s.seq+=1 UI.update(s)
            assert(hasLesson(root,"Грант исследователя: 2200→1430 кр. · 5/5") and hasLesson(root,"2200→1430 кр."))
            assert(verify()["Купить 1430 кр."])()
            assert(issued=="ship" and index==3 and profile.credits==1430,"preview grant and command price disagree")
            issued,index=nil,nil
            profile.owned["3"]=true
            s.seq+=1 UI.update(s)
            assert(not hasLesson(root,"Грант исследователя: 2200→1430 кр. · 5/5") and verify()["Выбрать"])
            profile.completed,profile.sail,profile.owned["3"]=priorCompleted,priorSail,priorScout
            profile.ship,profile.cells,profile.silk=priorShip,priorCells,priorSilk
            profile.special,profile.credits=priorSpecial,priorCredits
            profile.owned["4"],profile.owned["5"]=priorBarge,priorHeavy
            s.seq+=1 UI.update(s)
            dockTab("База")
            assert(not UI.shipyardPreview(),"preview outside shipyard")
            buttons=verify()
        end
        if cases==1 then
            -- Rare equipment: three visible states and distinct client command.
            local priorSpecial,priorCredits=profile.special,profile.credits
            profile.ship=3 profile.owned["3"]=true profile.special={["3"]=true}
            profile.credits=5000
            s.seq+=1 UI.update(s)
            dockTab("Модули")
            local lockedModule=assert(verify()["Закрыт"])
            issued,index=nil,nil
            lockedModule()
            assert(not issued,"locked rare module sent purchase")
            profile.completed["faction:spectrumAtlas"]=true
            profile.rep["Спектр"]=3
            s.seq+=1 UI.update(s)
            assert(verify()["480 кр."])()
            assert(issued=="specialRare" and index==3)
            profile.special["3"]=2
            s.seq+=1 UI.update(s)
            issued,index=nil,nil
            assert(verify()["Установлен"])()
            assert(not issued,"rare module sent duplicate purchase")
            profile.ship=1 profile.owned["3"]=nil profile.special=priorSpecial
            profile.credits=priorCredits profile.rep["Спектр"]=0
            profile.completed["faction:spectrumAtlas"]=nil
            s.seq+=1 UI.update(s)
            dockTab("База")
            buttons=verify()
        end
        -- Faction board: client displays locks and only sends a claim if ready at the right port.
        dockTab("Фракции")
        local locked=verify()
        assert(locked["Закрыто"])
        issued,index=nil,nil
        locked["Закрыто"]()
        assert(not issued,"locked faction button sent action")
        if profile.system=="thalas" then
            profile.rep["Артель"]=1
            s.seq+=1 UI.update(s)
            local ready=assert(verify()["+90 кр."])
            ready()
            assert(issued=="faction" and index==1)
            profile.completed[A.factionKey(A.factionContracts[1])]=true
            s.seq+=1 UI.update(s)
            assert(not verify()["+90 кр."],"claimed faction contract retained")
            profile.completed[A.factionKey(A.factionContracts[1])]=nil
            profile.rep["Артель"]=0
        end
        s.seq+=1 UI.update(s)
        buttons=verify()
        if cases==1 then
            assert(buttons["Дальние поручения →"])()
            local advanced=verify()
            issued,index=nil,nil
            assert(advanced["Закрыто"])()
            assert(not issued,"Advanced prerequisite gate sent action")
            -- Field atlas is voluntary; prior atlas visits never start it.
            for _,entry in ipairs(A.archiveTrail) do profile.completed[A.archiveKey(entry)]=true end
            profile.rep["Спектр"]=3
            s.seq+=1 UI.update(s)
            local field=verify()
            assert(field["Начать"] and not issued)
            field["Начать"]()
            assert(issued=="fieldStart")
            issued,index=nil,nil
            profile.completed[A.fieldStart]=true
            s.seq+=1 UI.update(s)
            assert(verify()["Закрепить 8"])()
            assert(verify()["Снять 8"] and not issued)
            verify()["Снять 8"]()
            if profile.system=="rune" then
                for _,entry in ipairs(A.fieldRoute) do profile.completed[A.fieldKey(entry)]=true end
                s.seq+=1 UI.update(s)
                assert(verify()["+80 кр."])()
                assert(issued=="faction" and index==8)
                profile.completed[A.factionKey(A.fieldContract)]=true
                s.seq+=1 UI.update(s)
                assert(not verify()["Закрепить 8"] and not verify()["+80 кр."])
                profile.completed[A.factionKey(A.fieldContract)]=nil
                for _,entry in ipairs(A.fieldRoute) do profile.completed[A.fieldKey(entry)]=nil end
            end
            issued,index=nil,nil
            profile.completed[A.fieldStart]=nil
            profile.rep["Спектр"]=0
            for _,entry in ipairs(A.archiveTrail) do profile.completed[A.archiveKey(entry)]=nil end
            s.seq+=1 UI.update(s)
            if profile.system=="rune" then
                profile.completed["faction:watchRescue"]=true
                profile.completed["boss:runeDen"]=true
                profile.rep["Дозор"]=3
                s.seq+=1 UI.update(s)
                local trophy=assert(verify()["Забрать знак"])
                trophy()
                assert(issued=="faction" and index==7)
                profile.completed["faction:eliteRune"]=true
                s.seq+=1 UI.update(s)
                assert(not verify()["Забрать знак"])
                profile.completed["faction:watchRescue"]=nil
                profile.completed["boss:runeDen"]=nil
                profile.completed["faction:eliteRune"]=nil
                profile.rep["Дозор"]=0
                s.seq+=1 UI.update(s)
            end
            assert(verify()["← Основные поручения"])()
            buttons=verify()
            assert(buttons["Архив маршрутов  •  0/3"])()
            local archives=verify()
            issued,index=nil,nil
            assert(archives["Вылет к следующему архиву"])()
            assert(issued=="archiveRoute","archive must be voluntary")
            for _,row in ipairs(A.archiveTrail) do profile.completed[A.archiveKey(row)]=true end
            s.seq+=1 UI.update(s)
            assert(not verify()["Вылет к следующему архиву"],"completed archive kept course")
            issued,index=nil,nil
            profile.completed[A.fieldStart]=true
            profile.completed[A.fieldKey(A.fieldRoute[1])]=true
            s.seq+=1 UI.update(s)
            verify()["Полевые записи  •  1/3"]()
            assert(hasLesson(root,A.fieldRoute[1].note) and not hasLesson(root,A.fieldRoute[2].note),"dock revealed unreceived note")
            for _,row in ipairs(A.fieldRoute) do profile.completed[A.fieldKey(row)]=true end
            profile.completed[A.factionKey(A.fieldContract)]=true
            s.seq+=1 UI.update(s)
            for _,row in ipairs(A.fieldRoute) do assert(hasLesson(root,row.note),"completed field note missing in dock") end
            assert(not issued,"read-only notes sent command")
            verify()["← Архив маршрутов"]()
            assert(verify()["Полевые записи  •  3/3"])
            profile.completed[A.fieldStart]=nil
            profile.completed[A.factionKey(A.fieldContract)]=nil
            for _,row in ipairs(A.fieldRoute) do profile.completed[A.fieldKey(row)]=nil end
            for _,row in ipairs(A.archiveTrail) do profile.completed[A.archiveKey(row)]=nil end
            s.seq+=1 UI.update(s)
            dockTab("База")
            buttons=verify()
        end
        dockTab("Рынок")
        if cases==1 then
            -- Re-price on the server snapshot boundary, without a new action/seq.
            local priorNow,priorRep=s.now,profile.rep["Артель"]
            profile.rep["Артель"]=8 s.now=A.marketPeriod-1
            s.seq+=1 UI.update(s)
            local now=s.now
            local price=A.prices(profile,"cells",nil,now)
            local quote=A.marketQuote(profile,2,now)
            assert(verify()["Купить 1 • "..price])()
            assert(issued=="buy" and index==quote,"UI displayed quote mismatch")
            issued,index=nil,nil
            s.now=now+1 UI.update(s)
            local nextPrice=A.prices(profile,"cells",nil,s.now)
            local nextQuote=A.marketQuote(profile,2,s.now)
            assert(nextQuote~=quote and verify()["Купить 1 • "..nextPrice])()
            assert(issued=="buy" and index==nextQuote,"UI stale market after phase boundary")
            issued,index=nil,nil
            -- Exactly the same quote and tariff appear on the existing
            -- bulk button; without sufficient funds it shows the retail price.
            local oldShip,oldCredits=profile.ship,profile.credits
            profile.ship,profile.credits=4,5000
            s.seq+=1 UI.update(s)
            local unit,count,discount=A.purchase(profile,"cells",true,s.now)
            local retail=A.prices(profile,"cells",nil,s.now)
            assert(discount>0 and count>=A.freightThreshold and unit<retail)
            local discountedQuote=A.marketQuote(profile,2,s.now)
            assert(verify()["Купить 1 • "..retail] and verify()[count.."т • "..unit*count])()
            assert(issued=="fill" and index==discountedQuote)
            issued,index=nil,nil
            profile.credits=unit*(A.freightThreshold-1)
            s.seq+=1 UI.update(s)
            assert(A.marketQuote(profile,2,s.now)~=discountedQuote)
            local actualUnit,actualCount=A.purchase(profile,"cells",true,s.now)
            assert(verify()[actualCount.."т • "..actualUnit*actualCount])()
            assert(issued=="fill" and index==A.marketQuote(profile,2,s.now))
            issued,index=nil,nil
            -- Whole sale displays the real grouped total and the explicit
            -- markdown, not the listed price times all stock.
            local oldCells,oldLots=profile.cells,profile.lots
            profile.cells=30 profile.lots=table.clone(oldLots)
            profile.lots.cells={{origin=profile.system=="nacre" and "thalas" or "nacre",cost=1,count=30}}
            s.seq+=1 UI.update(s)
            local total,markdown=A.saleQuote(profile,"cells",s.now)
            assert(markdown==24)
            local function hasPart(item,part)
                if not item.Visible then return false end
                if item.class=="TextLabel" and string.find(item.Text,part,1,true) then return true end
                for _,child in ipairs(item.children) do if hasPart(child,part) then return true end end
                return false
            end
            assert(hasPart(root,"опт −24 кр."))
            assert(verify()["Продать "..total])()
            assert(issued=="sellGoods" and index==A.saleArgument(profile,2,s.now))
            issued,index=nil,nil
            profile.cells,profile.lots=oldCells,oldLots
            profile.ship,profile.credits=oldShip,oldCredits
            profile.rep["Артель"],s.now=priorRep,priorNow
            s.seq+=1 UI.update(s)
        end
                local flipped=false
                for text,action in pairs(verify()) do
                    if string.find(text,"↻") then action() flipped=true break end
                end
                assert(flipped)
                verify()
                UI.expedition() verify()
                profile.sail=true profile.seen.echo=true
                s.seq+=1 UI.update(s)
                local archive=verify()
                dockTab("K  Палата 7")
                local ward=verify()
                if profile.system=="rune" then
                    ward["Сверить список"]()
                    assert(issued=="ward" and index==10)
                end
                ward["Закрыть  K"]()
                profile.chapter2.done={C01=true,C03=true}
                UI.ward()
                local open=verify()
                assert(open["Два голоса"] and open["Дышащий сад"] and open["Цена нити"])
                open["Архив"]()
                local history=verify()
                assert(history["Лишняя койка"] and history["Невручённое"])
                history["Закрыть  K"]()
                Chapter.restore(profile)
                archive=verify()
                if profile.system=="nacre" then
                    archive["Открыть  /  Артель +2"]() assert(issued=="record" and index==1)
                    archive["Закрыть  /  Дозор +2"]() assert(issued=="record" and index==2)
                end
                profile.ending="private" s.seq+=1 UI.update(s) verify()
                profile.ending=nil profile.sail=false profile.seen.echo=false
                s.mode="space"
        s.seq+=1
        setChat(false)
        UI.update(s)
        if not baseline then assert(window.HorizontalAlignment=="Left") end
        local b=verify()
                local tasks
                local function find(t)
                    if t.Name=="ActiveJobs" then tasks=t end
                    for _,c in ipairs(t.children) do find(c) end
                end
                find(root)
                assert(tasks and tasks.Visible)
                profile.sail=true profile.seen.echo=true profile.chapter2.done={C01=true,C03=true}
                UI.update(s)
                local active=0
                for _,label in ipairs(tasks.children) do
                    if label.class=="TextLabel" and label.Visible then active+=1 end
                end
                assert(active==5,"simultaneous jobs")
                -- Optional tracker is local, independent, and preserves every old HUD row.
                issued,index=nil,nil
                assert(verify()["Журнал"])()
                dockTab("Помощь пилоту")
                assert(hasLesson(root,"✓  Первый вылет") and not issued)
                if cases==1 then
                    assert(not hasLesson(root,"✓  Выбор объекта и курс"),"map browsing counted as course")
                    s.nav="port" s.seq+=1 UI.update(s)
                    assert(hasLesson(root,"✓  Выбор объекта и курс"),"server course not recognized")
                    s.nav=nil s.seq+=1 UI.update(s)
                end
                verify()["К задачам"]()
                assert(verify()["Закрепить 1"])()
                assert(not issued,"pin changed route")
                assert(verify()["Снять 1"])
                verify()["Закрыть  M"]()
                UI.update(s)
                local pin
                for _,item in ipairs(tasks.children) do
                    if item.Name=="PinnedJob" then pin=item end
                end
                assert(pin and pin.Visible and pin.children[1].Text=="◆ Поставка каравану")
                assert(string.find(pin.children[2].Text,"2/2",1,true) and string.find(pin.children[2].Text,"Прилив",1,true))
                local stillActive=0
                for _,item in ipairs(tasks.children) do
                    if item.class=="TextLabel" and item.Visible then stillActive+=1 end
                end
                assert(stillActive==5,"pin hid existing jobs")
                assert(verify()["Журнал"])()
                assert(verify()["Закрепить 5"])()
                assert(verify()["Снять 5"] and verify()["Закрепить 1"])
                assert(verify()["Снять 5"])()
                assert(verify()["Закрепить 5"])
                assert(verify()["Архив маршрутов  •  0/3"])()
                assert(verify()["Закрепить 1"])()
                assert(verify()["Снять 1"])
                verify()["Закрыть  M"]()
                UI.update(s)
                assert(not issued and pin.Visible and string.find(pin.children[1].Text,"Старый буфер Линзы",1,true))
                profile.completed[A.archiveKey(A.archiveTrail[1])]=true
                s.seq+=1 UI.update(s)
                assert(not pin.Visible,"completed archive remained pinned")
                profile.completed[A.archiveKey(A.archiveTrail[1])]=nil
                s.seq+=1 UI.update(s)
                assert(verify()["Журнал"])()
                assert(verify()["Закрепить 1"])()
                verify()["Закрыть  M"]()
                UI.update(s)
                profile.completed[A.factionKey(A.factionContracts[1])]=true
                s.seq+=1 UI.update(s)
                assert(not pin.Visible,"claimed faction remained pinned")
                profile.completed[A.factionKey(A.factionContracts[1])]=nil
                s.seq+=1 UI.update(s)
                verify()
                if cases==1 or (X==640 and Y==360) then
                    local function live(i)
                        for _,item in ipairs(tasks.children) do
                            if item.Name=="LiveTask"..i then return item end
                        end
                    end
                    local rare=A.rareBySystem[profile.system]
                    s.rareEvent,s.rareStage,s.rareProgress=rare.index,"open",nil
                    UI.update(s)
                    assert(not live(1).Visible,"unaccepted radio window became task")
                    s.rareStage,s.rareProgress="scan",.42
                    UI.update(s)
                    assert(live(1).Visible and string.find(live(1).Text,"42%",1,true),"radio scan missing")
                    for _,entry in ipairs(A.archiveTrail) do profile.completed[A.archiveKey(entry)]=true end
                    profile.completed[A.fieldStart]=true
                    s.rareStage,s.rareProgress="return",nil
                    UI.update(s)
                    assert(string.find(live(1).Text,"Сдать",1,true) and live(2).Visible and string.find(live(2).Text,"Поле 0/3",1,true))
                    verify()
                    assert(tasks.Parent.Position[4]>=227,"expanded active jobs crossed radar")
                    issued,index=nil,nil
                    verify()["Журнал"]()
                    verify()["Закрепить 8"]()
                    verify()["Закрыть  M"]()
                    UI.update(s)
                    assert(pin.Visible and live(1).Visible and not live(2).Visible,"pinned field duplicated or hid radio")
                    verify()
                    assert(not issued,"tracking changed course")
                    profile.completed[A.factionKey(A.fieldContract)]=true
                    s.seq+=1 UI.update(s)
                    assert(not pin.Visible and not live(2).Visible)
                    profile.completed[A.factionKey(A.fieldContract)]=nil
                    profile.completed[A.fieldStart]=nil
                    for _,entry in ipairs(A.archiveTrail) do profile.completed[A.archiveKey(entry)]=nil end
                    profile.completed["rare:"..rare.id]=true
                    UI.update(s)
                    assert(not live(1).Visible,"completed radio remained")
                    profile.completed["rare:"..rare.id]=nil
                    s.rareEvent,s.rareStage,s.rareProgress=nil,nil,nil
                    if profile.system=="nacre" then
                        local prior=s.pos
                        s.pos=A.archiveTrail[1].pos s.archiveProgress=.5
                        UI.update(s)
                        assert(live(1).Visible and string.find(live(1).Text,"50%",1,true),"archive scan missing")
                        verify()["Журнал"]()
                        verify()["Архив маршрутов  •  0/3"]()
                        verify()["Закрепить 1"]()
                        verify()["Закрыть  M"]()
                        UI.update(s)
                        assert(pin.Visible and not live(1).Visible,"pinned archive duplicated")
                        profile.completed[A.archiveKey(A.archiveTrail[1])]=true
                        s.seq+=1 UI.update(s)
                        assert(not pin.Visible and not live(1).Visible,"completed archive remained")
                        profile.completed[A.archiveKey(A.archiveTrail[1])]=nil
                        s.pos=prior s.archiveProgress=nil
                    end
                    UI.update(s)
                    verify()
                end
                if cases==1 and profile.system=="thalas" then
                    -- Real civilRelay is served only in protected open space.
                    local radio=table.clone(s)
                    radio.mode,radio.pos,radio.nav,radio.drive,radio.speed,radio.vel="space",Vector3.new(0,0,1200),nil,nil,0,Vector3.zero
                    radio.safe,radio.zone,radio.danger,radio.pvp=true,nil,false,nil
                    radio.rocketAlert,radio.elitePhase,radio.target,radio.pvpTarget=nil,nil,nil,nil
                    radio.scan,radio.research,radio.rareEvent,radio.rareStage,radio.archiveProgress,radio.neutralProgress,radio.speedRelayLeft=nil,nil,nil,nil,nil,nil,nil
                    radio.civilRelay="Артель 01"
                    UI.update(radio)
                    assert(hasLesson(root,"F   Связь: Артель 01"),"civil prompt absent")
                    radio.nav="gate" UI.update(radio)
                    assert(hasLesson(root,"F   Радио: Артель 01  •  курс сохранится"),"civil radio prompt absent on allowed nav")
                    assert(not hasLesson(root,"F   Связь: Артель 01"),"manual prompt leaked")
                    UI.update(s)
                    profile.completed[A.civilRelay.receipt]=true
                    s.seq+=1 UI.update(s)
                    verify()["Журнал"]()
                    verify()["Архив маршрутов  •  0/3"]()
                    assert(hasLesson(root,"✓ Связь с Артелью  •  "..A.civilRelay.log))
                    verify()["Закрыть  M"]()
                    profile.completed[A.civilRelay.receipt]=nil
                    s.seq+=1 UI.update(s)
                end
                if cases==1 or (X==640 and Y==360 and kind=="none") then
                    local prior=table.clone(profile.completed)
                    for _,row in ipairs(A.archiveTrail) do profile.completed[A.archiveKey(row)]=true end
                    profile.completed[A.civilRelay.receipt]=true
                    profile.completed[A.fieldStart]=true
                    profile.completed[A.fieldKey(A.fieldRoute[1])]=true
                    issued,index=nil,nil
                    s.seq+=1 UI.update(s)
                    verify()["Журнал"]()
                    verify()["Архив маршрутов  •  3/3"]()
                    assert(hasLesson(root,"✓ Связь с Артелью  •  "..A.civilRelay.log))
                    verify()["Полевые записи  •  1/3"]()
                    assert(hasLesson(root,A.fieldRoute[1].note) and not hasLesson(root,A.fieldRoute[2].note),"map revealed unreceived note")
                    for _,row in ipairs(A.fieldRoute) do profile.completed[A.fieldKey(row)]=true end
                    profile.completed[A.factionKey(A.fieldContract)]=true
                    s.seq+=1 UI.update(s)
                    for _,row in ipairs(A.fieldRoute) do assert(hasLesson(root,row.note),"completed field note missing in map") end
                    verify()["← Архив маршрутов"]()
                    assert(verify()["Полевые записи  •  3/3"] and hasLesson(root,"✓ Связь с Артелью  •  "..A.civilRelay.log))
                    verify()["Закрыть  M"]()
                    UI.update(s)
                    assert(not issued,"archive reading sent command")
                    for _,item in ipairs(tasks.children) do
                        if item.class=="TextLabel" and item.Visible then assert(not string.find(item.Text,"Поле 3/3",1,true),"completed field returned to active HUD") end
                    end
                    profile.completed=prior
                    s.seq+=1 UI.update(s)
                    verify()
                end
                UI.ward() verify()["Закрыть  K"]()
                profile.progress=2 profile.seen.echo=true profile.sail=true profile.ending="public" profile.chapter2.done={C01=true,C02=true,C03=true,C04=true,C05=true,C06=true,C07=true,C08=true,C09=true,C10=true}
                UI.update(s)
                assert(tasks.Visible,"D1 missing after C10")
                if X==640 and Y==360 and kind=="none" then
                    local c=A.chronicle
                    issued,index=nil,nil
                    UI.ward() assert(verify()["Право на проход"])()
                    assert(not issued,"reading chapter changes progress")
                    verify()["Закрыть  K"]()
                    profile.completed[c.accepted]=true
                    s.seq+=1 UI.update(s)
                    assert(hasLesson(root,"Право на проход • Линза / K"))
                    profile.completed[c.verified]=true
                    s.seq+=1 UI.update(s)
                    assert(hasLesson(root,"Право на проход • Прилив / K"))
                    profile.completed[c.record]=true
                    s.seq+=1 UI.update(s)
                    assert(not hasLesson(root,"Право на проход • Прилив / K"))
                    UI.ward() verify()["Право на проход"]()
                    assert(hasLesson(root,c.finalRecord) and not issued)
                    verify()["К Почте облаков"]() verify()["Закрыть  K"]()
                    profile.completed[c.accepted],profile.completed[c.verified],profile.completed[c.record]=nil,nil,nil
                    s.seq+=1 UI.update(s)
                end
                profile.postal={step=6,mode="sealed",branch="relay"}
                UI.update(s)
                assert(tasks.Visible,"pending job payout hidden")
                local pending=false
                for _,item in ipairs(tasks.children) do
                    if item.class=="TextLabel" and item.Visible and string.find(item.Text,"Сдать",1,true) then pending=true end
                end
                assert(pending,"pending job payout unmarked")
                profile.completed.hunt=true profile.job=0
                UI.update(s) assert(not tasks.Visible,"completed jobs retained")
                profile.completed.hunt=nil profile.job=1
                profile.progress=0 profile.seen.echo=false profile.sail=false profile.ending=nil Chapter.restore(profile)
                UI.update(s) assert(tasks.Visible)
                if profile.system=="nacre" then
                    UI.toggleMap()
                    verify()["Сигналы  1–4"]()
                    verify()["К карте"]()
                    UI.toggleMap()
                    verify()["V  Баланс"]()
                    assert(issued=="power")
                end
                b["C  Штурвал"]() assert(turned==cases)
                UI.steering(true) assert(verify()["C  Курсор"]) UI.steering(false)
                issued=nil
                b["N  Объект"]()
                assert(not issued,"select must not send")
                if cases==1 or (X==640 and Y==360 and kind=="none") then
                    assert(hasLesson(root,"ПОРТ  •  G Курс  •  Q Метка"),"Q hint missing")
                    UI.shareWaypoint()
                    assert(issued=="waypoint" and index==1 and not s.nav,"Q changed route or wrong site")
                    issued,index=nil,nil
                    local prior=camera.WorldToViewportPoint
                    camera.WorldToViewportPoint=function() return {X=0,Y=0,Z=-1},false end
                    UI.shareWaypoint()
                    assert(not issued,"hidden object pinged")
                    camera.WorldToViewportPoint=prior
                end
                verify()["Стыковка"]()
                assert(issued=="use")
                issued=nil
                -- Turn toward another marker instead of cycling across a whole screen.
                local priorView=camera.WorldToViewportPoint
                local sys=A.systems[profile.system]
                camera.WorldToViewportPoint=function(self,pos)
                    return {X=self.ViewportSize.X*(pos==sys.byId.gate.pos and .5 or .8),Y=self.ViewportSize.Y/2,Z=2},pos==sys.byId.gate.pos or pos==sys.byId.port.pos
                end
                b["N  Объект"]()
                camera.WorldToViewportPoint=priorView
                assert(not issued)
                verify()["Проложить курс"]()
                local site=A.systems[profile.system].sites[index]
                assert(issued=="nav" and site and site.id~="rift" and site.id~="wreck")
                verify()["×"]()
                if cases==1 then
                    local priorPos,priorNav,priorSystem=s.pos,s.nav,profile.system
                    local priorCamera,priorEye=camera.WorldToViewportPoint,camera.CFrame.Position
                    local priorCompleted=table.clone(profile.completed)
                    local function look(site,distance)
                        s.pos=site.pos+Vector3.new(0,0,-distance)
                        camera.CFrame.Position=s.pos
                        camera.WorldToViewportPoint=function(self,pos)
                            return {X=self.ViewportSize.X/2,Y=self.ViewportSize.Y/2,Z=2},pos==site.pos
                        end
                        s.seq+=1 UI.update(s)
                    end
                    local function choose(site,distance)
                        look(site,distance)
                        issued,index=nil,nil
                        UI.pickObject()
                        assert(not issued,"N changed authoritative course")
                        assert(verify()["×"],"visible marker not selectable")
                        UI.go()
                        assert(issued=="nav" and index==site.index,"G sent unrelated route")
                    end
                    -- A fixed view can cycle overlapping markers, but never a distant screen neighbour.
                    local sys=A.systems[profile.system]
                    local port,gate,third=sys.byId.port,sys.byId.gate,sys.byId.belt or sys.byId.garden or sys.byId.echo
                    s.pos=port.pos camera.CFrame.Position=port.pos+Vector3.new(0,0,100)
                    s.nav="port" s.seq+=1 UI.update(s)
                    local function aim(a,b,c)
                        camera.WorldToViewportPoint=function(self,pos)
                            local offset=pos==port.pos and a or pos==gate.pos and b or pos==third.pos and c
                            return {X=self.ViewportSize.X/2+(offset or 0)*math.min(self.ViewportSize.X,self.ViewportSize.Y),Y=self.ViewportSize.Y/2,Z=2},offset~=false and offset~=nil
                        end
                    end
                    local function pick(site)
                        issued,index=nil,nil UI.pickObject()
                        assert(not issued and s.nav=="port","N changed the active route")
                        UI.go()
                        assert(issued=="nav" and index==site.index,"G did not use aimed marker "..site.name)
                    end
                    aim(0,.01,.3)
                    pick(port) pick(gate) pick(port)
                    aim(.3,.25,0)
                    pick(third) pick(third)
                    -- Retarget inside a cluster; the closest must win before cycling resumes.
                    aim(.02,0,.01)
                    pick(gate) pick(third) pick(port) pick(gate)
                    verify()["×"]()
                    pick(gate)
                    camera.WorldToViewportPoint=function() return {X=0,Y=0,Z=-1},false end
                    issued,index=nil,nil UI.pickObject()
                    assert(not verify()["×"] and not issued and s.nav=="port","empty view changed route")
                    local archive
                    for _,row in ipairs(A.archiveTrail) do
                        if row.system==profile.system then archive=row break end
                        profile.completed[A.archiveKey(row)]=true
                    end
                    s.nav="port"
                    choose(archive.site,500)
                    assert(s.nav=="port","preview replaced current nav without server acknowledgement")
                    profile.completed[A.archiveKey(archive)]=true
                    s.seq+=1 UI.update(s)
                    assert(not verify()["×"],"completed archive card remained")
                    issued,index=nil,nil
                    UI.pickObject()
                    assert(not verify()["×"] and not issued,"completed archive could be selected")
                    profile.completed=table.clone(priorCompleted)
                    local rare=A.rareBySystem[profile.system]
                    s.rareEvent,s.rareStage,s.rareSeconds=rare.index,"open",180
                    choose(rare.site,500)
                    s.rareStage="return"
                    s.seq+=1 UI.update(s)
                    assert(not verify()["×"],"return-state signal remained selectable")
                    issued,index=nil,nil
                    UI.pickObject()
                    assert(not verify()["×"] and not issued)
                    s.rareStage,s.rareSeconds="open",180
                    choose(rare.site,500)
                    s.rareSeconds=0
                    s.seq+=1 UI.update(s)
                    assert(not verify()["×"],"expired signal card remained")
                    issued,index=nil,nil
                    UI.pickObject()
                    assert(not verify()["×"] and not issued)
                    s.rareEvent,s.rareStage,s.rareSeconds=nil,nil,nil
                    -- Existing Field Atlas stops are normal sites, not temporary markers.
                    local field
                    for _,row in ipairs(A.fieldRoute) do if row.system==profile.system then field=row break end end
                    choose(A.systems[field.system].byId[field.id],500)
                    profile.system=priorSystem=="nacre" and "thalas" or "nacre"
                    s.nav=nil s.pos=Vector3.zero
                    s.seq+=1 UI.update(s)
                    assert(not verify()["×"],"object leaked across systems")
                    profile.system=priorSystem
                    s.pos,s.nav=priorPos,priorNav
                    camera.WorldToViewportPoint,camera.CFrame.Position=priorCamera,priorEye
                    profile.completed=priorCompleted
                    s.seq+=1 UI.update(s)
                    verify()
                end
                if profile.system~="thalas" then
                    s.mode="surface" s.sample=1 s.pos=A.surface
                    UI.update(s)
                    verify()["N  Объект"]()
                    verify()["Проложить курс"]()
                    assert(issued==(profile.system=="rune" and "expedition" or "sample"))
                    s.pos=profile.system=="rune" and A.beacons[2].pos or A.surface+A.samples[1]
                    UI.update(s)
                    verify()["Взаимодействовать"]()
                    assert(issued=="use")
                    s.mode="space" s.pos=Vector3.zero UI.update(s)
                end
        if cases==1 or (X==640 and Y==360 and kind=="none") then
            s.zone,s.risk,s.etaRisk,s.danger="Дальний дозор",3,4,false
            s.pvp=nil
            UI.update(s)
            if profile.system=="rune" then
                assert(hasLesson(root,"P3 PvP впереди  •  Дальний дозор  •  4 с  /  H уход"),"PvP approach lost risk/ETA")
                s.pvp,s.zone,s.risk,s.etaRisk,s.danger="Логово мародёров","Логово мародёров",4,nil,true
                UI.update(s)
                assert(hasLesson(root,"P4 PvP  •  Логово мародёров  /  P игрок  •  H уход"),"active PvP lost risk")
            else
                assert(hasLesson(root,"Риск 3  /  Дальний дозор  •  4 с  /  H  уход"),"cooperative warning changed")
            end
            s.zone,s.risk,s.etaRisk,s.danger,s.pvp=nil,nil,nil,nil,nil
            UI.update(s)
        end
        assert(b["M   Карта"])()
        UI.update(s)
        if cases==1 or (X==640 and Y==360 and kind=="none") then
            s.waypointSite,s.waypointSeconds="port",8
            UI.update(s)
            assert(hasLesson(root,"Метка системы: "..A.systems[profile.system].byId.port.name.."  •  8 с"))
            s.waypointSeconds=7
            UI.update(s)
            assert(hasLesson(root,"Метка системы: "..A.systems[profile.system].byId.port.name.."  •  7 с"),"marker timer stale")
            s.waypointSite,s.waypointSeconds=nil,nil
            UI.update(s)
            assert(not hasLesson(root,"Метка системы: "..A.systems[profile.system].byId.port.name.."  •  7 с"))
            verify()
        end
        if profile.system=="thalas" and (cases==1 or (X==640 and Y==360 and kind=="none")) then
            assert(hasLesson(root,"Открыто: Руна  •  P3/P4 PvP"),"unlocked arch not warned")
            local prior=profile.seen.jade
            profile.seen.jade=nil
            UI.toggleMap()
            UI.toggleMap()
            assert(hasLesson(root,"Нужен Нефрит  •  Руна: P3/P4 PvP"),"locked arch not warned")
            profile.seen.jade=prior
            UI.toggleGuide()
            local count,total=A.surveyProgress(profile,"rune")
            assert(verify()["Руна    "..count.."/"..total])()
            assert(hasLesson(root,"Ковчег принимает отчёты. Только в P3/P4 игроки могут атаковать друг друга."),"remote Rune guide not warned")
            assert(hasLesson(root,"Кромка    /    Коридоры защищены  •  P3/P4 PvP    /    Порт «Ковчег»"),"protected corridors not distinguished")
            verify()["К карте"]()
        end
        if profile.system=="rune" then
            local pvpMap=verify()
            assert(pvpMap["P3 PvP"] and pvpMap["P4 PvP"],"Rune map missing PvP warning")
        else
            local pvpMap=verify()
            assert(not pvpMap["P3 PvP"] and not pvpMap["P4 PvP"],"PvP warning on cooperative map")
        end
        if cases==1 and profile.system=="rune" then
            local lockedBoss=assert(verify()["Элита: защита 250+"])
            issued,index=nil,nil
            lockedBoss()
            assert(not issued,"starter should not take elite course")
            UI.toggleMap()
            profile.ship=5 profile.owned["5"]=true
            s.seq+=1 UI.update(s)
            UI.toggleMap()
            assert(verify()["P4: отряд → Арбитр"])()
            assert(issued=="nav" and index==128,"wrong elite course")
            if UI.isMap() then UI.toggleMap() end
            profile.completed[A.bossChallenge.receipt]=true
            s.seq+=1 UI.update(s)
            UI.toggleMap()
            issued,index=nil,nil
            assert(verify()["Элита закрыта"])()
            assert(not issued,"completed elite allowed navigation")
            UI.toggleMap()
            profile.completed[A.bossChallenge.receipt]=nil
            profile.ship=1 profile.owned["5"]=nil
            s.seq+=1 UI.update(s)
            UI.toggleMap()
        end
        -- Rare-event map is optional; a course is sent only after clicking.
        local rare=A.rareBySystem[profile.system]
        s.rareEvent,s.rareStage,s.rareSeconds=rare.index,"open",180
        issued,index=nil,nil
        UI.update(s)
        local encounter=verify()
        local choice=encounter[rare.name.."  •  курс  /  3 мин"]
        assert(choice and not issued,"radio cue must not start navigation")
        choice()
        assert(issued=="nav" and index==rare.site.index,"wrong radio course")
        if not UI.isMap() then UI.toggleMap() end
        s.rareStage="return"
        issued,index=nil,nil
        UI.update(s)
        local retreat=A.systems[profile.system].byId[rare.retreat]
        local returnChoice=verify()["СДАТЬ  •  "..retreat.name]
        assert(returnChoice and not issued,"radio return not shown")
        returnChoice()
        assert(issued=="nav" and index==retreat.index,"wrong radio return")
        if not UI.isMap() then UI.toggleMap() end
        s.rareEvent,s.rareStage,s.rareSeconds=nil,nil,nil
        UI.update(s)
        assert(not verify()[rare.name.."  •  курс  /  3 мин"],"expired radio button")
        --SURVEYUI--
        assert(verify()["Закрыть  M"])()
        --POSTALUI--
        assert(not UI.isMap())
    end
end
if profile.system=="nacre" then
    -- First flight runs through the actual dock and ship HUD at both requested sizes.
    profile.ship,profile.job,profile.progress,profile.kills=1,A.jobIndex.ore,0,0
    profile.completed,profile.seen,profile.level={}, {}, {gun=0,hp=0,shield=0,speed=0,hold=0}
    profile.cells,profile.silk,profile.ore=0,0,0
    profile.beacons,profile.sail=0,false
    profile.lots={cells={},silk={},ore={}}
    profile.postal=nil
    Chapter.restore(profile)
    local function visibleText(t,text)
        if not t.Visible then return false end
        if t.class=="TextLabel" and t.Text==text then return true end
        for _,child in ipairs(t.children) do if visibleText(child,text) then return true end end
        return false
    end
    local function has(text) return visibleText(root,text) end
    local sys=A.systems.nacre
    for _,size in ipairs({{640,360},{1455,805}}) do
        X,Y=unpack(size)
        root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0)
        camera.ViewportSize=vec(X,Y)
        left,right,top,bottom=0,0,58,58
        window.Enabled,bar.Enabled=false,false
        gui.Chat=nil
        s.mode,s.pos,s.nav,s.speed,s.mine="dock",sys.byId.port.pos,nil,0,0
        s.safe,s.zone,s.danger,s.pvp=true,nil,false,nil
        s.target,s.pvpTarget,s.rocketAlert,s.elitePhase=nil,nil,nil,nil
        s.rareStage,s.archiveProgress,s.research,s.neutralProgress,s.civilRelay,s.speedRelayLeft=nil,nil,nil,nil,nil,nil
        profile.progress=0
        issued=nil
        s.seq+=1 UI.update(s) UI.render(camera,{}) UI.update(s)
        assert(has("Первый полёт: Enter — вылет") and not issued)
        dockTab("Помощь пилоту")
        verify()["Скрыть подсказку"]()
        verify()["К контрактам"]()
        dockTab("База")
        assert(not has("Первый полёт: Enter — вылет") and not issued)
        dockTab("Помощь пилоту")
        verify()["Вернуть подсказку"]()
        verify()["К контрактам"]()
        dockTab("База")
        assert(has("Первый полёт: Enter — вылет") and not issued)
        s.mode="space" s.seq+=1 UI.update(s) UI.update(s)
        assert(has("Первый полёт: G — курс к Россыпи") and not issued)
        s.pos=sys.byId.belt.pos s.speed=50 UI.update(s)
        assert(has("Первый полёт: X — остановитесь у Россыпи"))
        s.speed=0 UI.update(s)
        assert(has("Первый полёт: F — добыть руду (0/6 т)"))
        s.mine=5 UI.update(s)
        assert(has("Первый полёт: Бур остывает — подождите"))
        s.mine=0 profile.progress=6 UI.update(s)
        assert(has("Первый полёт: H — вернитесь в порт") and not issued)
        s.rocketAlert=3 UI.update(s)
        assert(not has("Первый полёт: H — вернитесь в порт") and has("РАКЕТНАЯ ТРЕВОГА  •  3 с  /  H уход"))
        s.rocketAlert=nil s.safe=false UI.update(s)
        assert(not has("Первый полёт: H — вернитесь в порт"))
        s.safe=true UI.update(s)
        verify()["Журнал"]() verify()["Помощь пилоту"]()
        verify()["Скрыть подсказку"]()
        verify()["Закрыть  M"]()
        UI.update(s) assert(not has("Первый полёт: H — вернитесь в порт") and not issued)
        verify()["Журнал"]() verify()["Помощь пилоту"]()
        verify()["Вернуть подсказку"]()
        verify()["Закрыть  M"]()
        UI.update(s) assert(has("Первый полёт: H — вернитесь в порт") and not issued)
        profile.completed[A.jobs[profile.job].id]=true UI.update(s)
        assert(not has("Первый полёт: H — вернитесь в порт"))
        profile.completed={}
        verify()
    end
end
return "PASS UI layout",cases,"scenarios",pages,"views",seen,"button bounds"
