local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local Flight=require(script.Parent.Flight)
local Obstacles=require(script.Parent.Obstacles)
local Collisions=require(script.Parent.Collisions)
local Combat=require(script.Parent.Combat)
local Chapter=require(game.ReplicatedStorage.Perigee.Chapter)
local World={}
World.__index=World

function World.new(id,network)
    local system=A.systems[id or A.active]
    local w=setmetatable({time=0,system=system,network=network,enemies={},players={},missiles={},effects={}},World)
    w.zones,w.haulers=Obstacles.forSystem(system),{}
    if system.peaceful then
        Collisions.traffic(w)
    else
        for i in ipairs(A.enemies) do w.enemies[i]=Combat.spawn(i,0) end
    end
    return w
end

function World.network()
    local network={}
    for id in pairs(A.systems) do network[id]=World.new(id,network) end
    return network
end

function World:add(id,name,p,storage)
    local s={id=id,name=name,p=p,world=self,storage=storage,nextScan=0,nextJump=0,sample=1,seq=0}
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
    local paid=Profile.repair(s)
    Flight.reset(s)
    self:note(s,paid>0 and ("Ремонт  −"..paid.." кр.  /  корабль готов") or "В доке  /  корабль готов")
end

local function axis(n)
    return if typeof(n)=="number" and n==n then math.clamp(n,-1,1) else 0
end

function World:input(s,u)
    if typeof(u)~="table" or (s.mode~="space" and s.mode~="surface") then return end
    s.input={time=self.time,thrust=axis(u[1]),yaw=axis(u[2]),pitch=axis(u[3]),
        brake=u[5]==true,boost=u[6]==true,fire=u[7]==true}
end

local function jump(w,s,gate)
    if not s.p.seen.lab then w:note(s,"Сначала изучите Линзу  /  M → Линза → F") return end
    if gate.key and not s.p.seen[gate.key] then
        w:note(s,"Нужны координаты Кромки  /  J к Нефриту → F")
        return
    end
    if s.nextJump>w.time then w:note(s,"Врата заряжаются  /  "..math.ceil(s.nextJump-w.time).." с") return end
    local dest=w.network and w.network[gate.to]
    if not dest or w.players[s.id]~=s then return end
    local arrival=dest.system.byId[gate.arrival or "gate"]
    w.players[s.id]=nil
    dest.players[s.id]=s
    s.world,s.p.system=dest,gate.to
    s.p.crossed=true
    s.nextJump=dest.time+3
    s.vel,s.dir=Vector3.zero,-arrival.pos.Unit
    s.pos=arrival.pos+s.dir*arrival.stop
    s.nav,s.bank,s.input=nil,0,{}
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
    local site=A.near(s.pos,self.system)
    if not site then self:note(s,"Нет объектов рядом  /  M откроет карту") return end
    local id=site.id
    if id=="port" then self:dock(s)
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
    elseif id=="rift" then
        self:note(s,"TAB захват  /  ЛКМ огонь  /  R ракета")
    elseif p.seen[id] then self:note(s,"Объект уже изучен")
    elseif id=="wreck" and self.enemies[3].hp>0 then self:note(s,"Уничтожьте Корсара, чтобы вскрыть трюм")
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
        elseif id=="wreck" then
            p.relic=true
            s.stats=A.stats(p)
            self:note(s,"Установлена призма  /  +3 урона  •  +85 кр.")
        else self:note(s,"Спектр записан  /  +"..reward.." кр.") end
    end
end

local function account(s,cmd,arg)
    if not s.port then
        if cmd=="postal" then return Chapter.deliver(s.p,s.mode,s.pos,arg) end
        if cmd=="ward" then return Chapter.perform(s.p,s.mode,s.pos,arg) end
        return Profile.port(s.p,cmd,arg)
    end
    s.saving=true
    local ok,result=pcall(s.port,cmd,arg)
    s.saving=nil
    return if ok then result else "Не удалось обработать заявку"
end

function World:command(s,cmd,arg)
    if type(cmd)~="string" or s.mode=="down" or s.saving then return end
    if typeof(arg)~="number" or arg~=arg or arg%1~=0 or arg<1 or arg>128 then arg=0 end
    if cmd=="ward" or cmd=="postal" then
        local msg=account(s,cmd,arg)
        if msg then self:note(s,msg) end
        return
    elseif cmd=="postalRoute" then
        local row=Chapter.postStop(s.p)
        if not row or arg~=s.p.postal.step+1 then return end
        if s.mode=="surface" then self:note(s,"H   Взлетите на орбиту") return end
        if Chapter.here(s.p,row,s.mode,s.pos) then self:note(s,"На месте  /  K   Почта облаков") return end
        if s.mode=="dock" then Flight.launch(s) end
        self:command(s,"nav",self.system.byId[Chapter.nextSite(s.p,row)].index)
        return
    elseif cmd=="wardRoute" then
        local row=Chapter.list[arg]
        if not Chapter.active(s.p,row) then return end
        s.p.chapter2.tracked=row.id
        if s.mode=="surface" then self:note(s,"H  на орбиту  /  K  курс") return end
        if Chapter.here(s.p,row,s.mode,s.pos) then self:note(s,"На месте  /  K  Палата 7") return end
        if s.mode=="dock" then Flight.launch(s) end
        local site=self.system.byId[Chapter.nextSite(s.p,row)]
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
            Flight.launch(s)
        end
        self:command(s,"nav",self.system.byId[goal].index)
        return
    end
    if s.mode=="dock" then
        if cmd=="launch" then
            Flight.launch(s)
            self:note(s,"G выбранный курс    /    M навигация    /    H домой")
        else
            local msg=account(s,cmd,arg)
            if msg then Flight.reset(s) self:note(s,msg) end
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
        local site=cmd=="home" and self.system.byId.port or self.system.sites[arg]
        if site then
            s.nav,s.track=site.id,false
            s.input={}
            self:note(s,"Автопилот  /  "..site.name.."  •  X отмена")
        end
    elseif cmd=="target" then Combat.select(self,s)
    elseif cmd=="track" then
        if s.target then s.track=not s.track s.nav=nil else Combat.select(self,s) end
    elseif cmd=="rocket" then Combat.missile(self,s)
    end
end

function World:step(dt)
    self.time+=dt
    for _,s in pairs(self.players) do
        if s.mode=="down" then
            if self.time>=s.recover then self:dock(s) end
        elseif s.mode~="dock" then
            s.rescuedOre=s.p.ore
            local from=s.pos
            local result=Flight.step(s,dt,self.time,self.enemies)
            result=Collisions.move(self,s,from) or result
            if s.mode=="down" then continue end
            if s.scan and s.mode=="surface" then scanBeacon(self,s) end
            if result=="dock" then self:dock(s)
            elseif result=="arrival" then
                local site=A.near(s.pos,self.system)
                if site==A.byId.rift then
                    Combat.select(self,s)
                    self:note(s,s.target and "Цель захвачена  /  держите ЛКМ или B для огня" or "Патруль уничтожен  /  H домой")
                else
                    self:note(s,"На месте  /  F взаимодействие")
                end
            end
            if s.mode=="space" then Combat.fire(self,s) end
        end
    end
    Combat.ordnance(self,dt)
    for i,e in ipairs(self.enemies) do
        local from=e.pos
        Combat.patrol(self,e,dt)
        if e~=self.enemies[i] then Collisions.inbound(self,self.enemies[i])
        elseif e.hp>0 then Collisions.move(self,e,from) end
        if e.hp<=0 and not e.accounted then
            e.accounted=true
            if not e.crashed and i<=2 then
                for pilot,last in pairs(e.attackers) do
                    if self.players[pilot.id]==pilot and self.time-last<=12 then
                        Profile.progress(pilot.p,"hunt",1,i)
                    end
                end
            end
        end
    end
    if self.system.peaceful then Collisions.traffic(self) end
    Collisions.ships(self)
    for _,s in pairs(self.players) do
        if s.mode=="down" then
            Flight.loss(s)
        elseif s.mode=="space" and not s.nav and s.vel.Magnitude<=A.surveySpeed then
            local site=A.near(s.pos,self.system)
            if site and site.landmark and not s.p.visits[site.id] then
                s.p.visits[site.id]=true
                local n,total=A.surveyProgress(s.p)
                self:note(s,site.name.."  •  Атлас "..n.."/"..total.."   /   L  Запись     F  Действие")
            end
        end
    end
end

function World:contacts()
    local list={}
    for _,b in ipairs(self.haulers) do
        table.insert(list,{id=b.id,name=b.name,pos=b.pos,dir=b.dir,ship=4,courier=true,mode="space"})
    end
    for i,e in ipairs(self.enemies) do
        if e.hp>0 then
            table.insert(list,{id=i,pos=e.pos,dir=e.dir,hp=e.hp,armor=e.armor,shield=e.shield,state=e.state})
        end
    end
    for id,s in pairs(self.players) do
        if s.mode=="space" or s.mode=="surface" then
            table.insert(list,{id="p"..id,name=s.name,pos=s.pos,dir=s.dir,ship=s.p.ship,mode=s.mode})
        end
    end
    return list
end

function World:snapshot(s)
    local snap={}
    for _,k in ipairs({"pos","dir","bank","mode","hp","armor","shield","energy","ammo","target","track","lock",
        "nav","sample","message","seq","storage"}) do snap[k]=s[k] end
    snap.vel=s.vel
    snap.speed=s.vel.Magnitude
    if s.nav and s.mode=="space" then
        snap.drive=s.drive
        snap.cooling=s.cooling
    end
    snap.recoverIn=s.recover and math.clamp(math.ceil(s.recover-self.time),0,4) or nil
    snap.scan=s.scan and math.clamp((self.time-s.scan)/A.scanSeconds,0,1) or nil
    snap.reload=math.max(0,s.rocket-self.time)
    snap.mine=math.max(0,s.p.collectAt-os.time())
    snap.p=s.p
    return snap
end
return World
