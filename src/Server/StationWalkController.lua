-- Experimental server lifecycle; instantiated only behind Atlas.settlement.walk.
-- The adapter seam lets offline tests exercise cancellation/cleanup without Roblox.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Rules=require(script.Parent.StationWalkRules)
local V=Vector3.new
local Controller={}
Controller.__index=Controller
local speed,sprintSpeed=12,22
local Console=require(script.Parent.StationBulkConsole)
local Room=require(script.Parent.FactoryRoomDetail)
local Manual=require(script.Parent.TycoonManual)
local Profile=require(script.Parent.Profile)
local function committedFactory(p,id)
    return type(p)=="table" and type(p.tycoon)=="table" and p.tycoon.factory==1 and Manual.profileValid(p,id)==true
end
local function access(p,id)
    return {factory=committedFactory(p,id),crew1=Profile.cabin(p,id)~=nil,crew2=false,crew3=false,
        reserveN3=false,reserveS3=false,reserveN4=false,reserveS4=false}
end
local function prices(p,id)
    return {factory=not committedFactory(p,id) and (p.settlementDistrict=="logistics" and 25 or "Только логистика") or nil,
        crew1=not Profile.cabin(p,id) and p.stationCrew==nil and p.completed[Profile.cabinReceipt]==nil and Profile.cabinPrice or nil}
end
local function syncAccess(view,p,id)
    if not view then return end
    if Room.setAccess then Room.setAccess(view,access(p,id)) end
    if Room.setPrices then Room.setPrices(view,prices(p,id)) end
end
local function orderAllowed(e,s)
    local p=s.p
    return not e.management and not e.loading and not e.cancelled and p.settlementDistrict=="logistics"
        and p.credits>=25 and (not p.tycoon or (#p.tycoon.stock<2 and not p.tycoon.carriers[1].manifest))
end
local function observed(controller,player,e)
    if e.loading or e.cancelled or not e.avatar then return end
    local pos=controller.adapter.position(player,e.avatar)
    if pos and e.lastGood and (pos-e.lastGood).Magnitude<=2 then return pos end
end
local function useTerminal(self,player,e,s,kind)
    if not observed(self,player,e) or e.management then return end
    local ticket=Console.prepare(self,player,s.world,s,kind)
    if ticket then
        local accepted=s.world:workshop(s,kind,ticket)
        if not accepted then s.world:note(s,"Операция отменена. Проверьте склад и трюм") end
        return accepted
    end
end
local function hireCabin(self,player,e,s)
    if e.management or e.order or not observed(self,player,e) or not s.cabinPort then return end
    if s.p.credits<Profile.cabinPrice then s.world:note(s,"Пилот 01: не хватает кредитов");return end
    local ticket=Console.prepare(self,player,s.world,s,"hire")
    if not ticket then return end
    local result=s.cabinPort(ticket)
    if result=="committed" and Profile.cabin(s.p,s.id) then
        syncAccess(e.room.factory,s.p,s.id)
        s.world:note(s,"Пилот 01 нанят • каюта открыта • корабль не назначен")
    else s.world:note(s,"Найм не подтверждён • каюта закрыта") end
end
local function number(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function notify(s,message)
    if s and s.world and s.world.players[s.id]==s then s.world:note(s,message) end
end
function Controller.new(adapter)
    return setmetatable({adapter=adapter,entries={}},Controller)
end
function Controller:exists(player) return self.entries[player]~=nil end
local function restore(e)
    local s,t=e.s,e.ticket
    if s.stationWalkTicket~=t then return end
    s.stationWalkTicket=nil
    if s.mode=="walk" and s.world==t.world and s.p==t.profile and s.hull==t.ship then
        -- Reboarding is not a new docking event: preserve exact wear/cargo and do
        -- not call Flight.reset or World:dock. A dock-side shipment needs real launch.
        s.mode=t.parkedMode;s.pos=t.parkedPos;s.dir=t.parkedDir;s.vel=Vector3.zero
        s.nav=nil;s.input={};s.target=nil;s.track=false;s.lock=0;s.pvpTarget=nil
    end
end
function Controller:dispose(player,e)
    if e.disposed then return end
    e.disposed=true
    pcall(self.adapter.destroyAvatar,player,e.avatar)
    pcall(self.adapter.destroyRoom,e.room)
    Rules.revoke(e.ticket)
    if self.entries[player]==e then self.entries[player]=nil end
end
function Controller:cancel(player,e,message)
    if not e or e.disposed or e.cancelled then return end
    e.cancelled=true
    restore(e)
    notify(e.s,message or "Вы вернулись на корабль")
    -- Keep the unique spawn room reserved until a yielding avatar request
    -- returns. A late spawn may not consume a replacement room or character.
    if not e.loading then self:dispose(player,e) end
end
function Controller:remove(player)
    local e=self.entries[player]
    if e then self:cancel(player,e,"Пилот покинул личную станцию") end
end
function Controller:enter(player,s)
    if A.settlement.walk~=true or self.entries[player] or not self.adapter.connected(player) then return false end
    local ready=Rules.canEnter(s.world,s)
    if not ready then return false end
    local ticket
    for slot=1,Rules.maxSlots do
        ticket=Rules.issue(s.world,s,slot)
        if ticket then break end
    end
    if not ticket then notify(s,"Все личные ангары заняты");return false end
    local ok,room=pcall(self.adapter.createRoom,ticket)
    if not ok or not room then Rules.revoke(ticket);notify(s,"Не удалось открыть ангар");return false end
    local e={s=s,ticket=ticket,room=room,loading=true,phase="loading",started=self.adapter.now(),direction=Vector3.zero,lastInput=-math.huge}
    self.entries[player]=e
    s.stationWalkTicket=ticket;s.mode="walk";s.vel=Vector3.zero;s.nav=nil;s.input={}
    s.target=nil;s.track=false;s.lock=0;s.pvpTarget=nil;s.stationScan=nil
    if s.productionEpoch then s.productionEpoch+=1;s.stationProductionTicket=nil end
    notify(s,"Загрузка личного ангара")
    local scheduled=pcall(self.adapter.run,function()
        local ok,avatar=pcall(self.adapter.spawnAvatar,player,room,ticket)
        e.loading=false
        if ok then e.avatar=avatar end
        if e.cancelled or not self.adapter.connected(player) or self.entries[player]~=e or s.stationWalkTicket~=ticket then
            restore(e);self:dispose(player,e);return
        end
        if not ok or not avatar then self:cancel(player,e,"Не удалось загрузить персонажа");return end
        local pos=self.adapter.position(player,avatar)
        if not pos or not Rules.inside(ticket.center,pos) then self:cancel(player,e,"Персонаж недоступен");return end
        e.phase="active";e.lastGood=pos
        notify(s,"Личный ангар открыт")
    end)
    if not scheduled then e.loading=false;self:cancel(player,e,"Не удалось начать загрузку");return false end
    return true
end
function Controller:handle(player,s,cmd,arg)
    local e=self.entries[player]
    if cmd=="stationWalkReview" or cmd=="stationWalkOrder" or cmd=="stationWalkLoad" then
        if not e or e.s~=s or s.mode~="walk" or e.phase~="active" or e.cancelled then return true end
        if cmd=="stationWalkReview" then
            if arg==1 or arg==2 then
                e.management=arg==1
                if e.management then e.direction=V(0,0,0);e.sprint=false;e.lastInput=-math.huge;e.order=nil;e.padDwell=nil end
            end
            return true
        end
        if e.management or e.order or type(arg)~="number" or arg~=s.p.rev then return true end
        local pos=observed(self,player,e)
        if not pos then return true end
        if cmd=="stationWalkOrder" and orderAllowed(e,s) and Rules.canBuild(e.ticket,s.world,s,pos) and not Rules.padAt(e.ticket,pos) then
            e.order={remaining=A.settlement.workshopSeconds,rev=s.p.rev}
        elseif cmd=="stationWalkLoad" then
            useTerminal(self,player,e,s,"load")
        end
        return true
    elseif cmd=="stationWalkEnter" then
        if arg==1 then self:enter(player,s) end
        return true
    elseif cmd=="stationWalkExit" then
        if arg==1 and e and e.s==s and not e.cancelled then
            local pos=observed(self,player,e)
            if e.loading then self:cancel(player,e)
            elseif not e.management and pos and Rules.canReboard(e.ticket,s.world,s,pos) then
                self:cancel(player,e)
                if s.mode=="space" and s.world.departWorkshop then s.world:departWorkshop(s,e.ticket) end
            end
        end
        return true
    elseif cmd=="stationWalkInput" then
        if e and e.s==s and e.phase=="active" and not e.cancelled and not e.management and s.mode=="walk" and type(arg)=="table" then
            local x,z=arg[1],arg[2]
            if number(x) and number(z) and math.abs(x)<=1 and math.abs(z)<=1 and (arg[3]==nil or type(arg[3])=="boolean") then
                local v=V(x,0,z)
                e.direction=v.Magnitude>1 and v.Unit or v
                e.sprint=arg[3]==true and v.Magnitude>0
                e.lastInput=self.adapter.now()
            end
        end
        return true
    end
    -- No flight, market, repair, PvP or receipt commands reach World while walking.
    return s.mode=="walk"
end
function Controller:tick(player,s,dt)
    local e=self.entries[player]
    if not e or e.cancelled then return end
    if e.s~=s or s.stationWalkTicket~=e.ticket or s.mode~="walk" or not self.adapter.connected(player) then
        self:cancel(player,e);return
    end
    if e.loading then
        if self.adapter.now()-e.started>20 then self:cancel(player,e,"Не удалось загрузить персонажа вовремя") end
        return
    end
    local pos=self.adapter.position(player,e.avatar)
    if not pos then self:cancel(player,e,"Персонаж недоступен, корабль сохранён");return end
    local previous=e.lastGood
    local validMove=false
    local inside,reset=Rules.contain(e.ticket,pos)
    if not inside then
        if not self.adapter.teleport(player,e.avatar,reset) then self:cancel(player,e);return end
        e.lastGood=reset
    else
        local diff=pos-e.lastGood
        local maxDistance=(e.appliedSpeed or speed)*math.clamp(dt,0,.5)+2
        if V(diff.X,0,diff.Z).Magnitude>maxDistance then
            if not self.adapter.teleport(player,e.avatar,e.lastGood) then self:cancel(player,e);return end
        else
            e.lastGood=pos;validMove=true
        end
    end
    -- Step-on is a physical, owner-specific edge. A rejected/teleported
    -- position, spawn inside a pad, review mode or stale revision cannot buy.
    local pad=validMove and Rules.padAt(e.ticket,pos) or nil
    local oldPad=previous and Rules.padAt(e.ticket,previous)
    if not validMove or e.management or not pad then e.padDwell=nil
    elseif pad~=oldPad then e.padDwell={id=pad,remaining=.6,rev=s.p.rev}
    end
    local dwell=e.padDwell
    if dwell then
        local eligible=dwell.id==pad and dwell.rev==s.p.rev and not e.order and
            (pad=="crew1" and Rules.canHire(e.ticket,s.world,s,pos) or pad=="factory" and Rules.canFactoryPad(e.ticket,s.world,s,pos) and orderAllowed(e,s))
        if not eligible then e.padDwell=nil
        else
            dwell.remaining-=math.clamp(dt,0,.2)
            if dwell.remaining<=0 then
                e.padDwell=nil
                if pad=="crew1" then hireCabin(self,player,e,s)
                elseif pad=="factory" then e.order={remaining=A.settlement.workshopSeconds,rev=s.p.rev,pad=true} end
            end
        end
    end
    if e.order then
        if not validMove or e.order.rev~=s.p.rev or not orderAllowed(e,s) or not Rules.canBuild(e.ticket,s.world,s,pos) or e.order.pad and not Rules.canFactoryPad(e.ticket,s.world,s,pos) then
            e.order=nil
            notify(s,"Сборка остановлена. Кредиты не списаны")
        else
            e.order.remaining-=math.clamp(dt,0,.2)
            if e.order.remaining<=0 then
                e.order=nil
                useTerminal(self,player,e,s,"build")
            end
        end
    end
    local fresh=not e.management and self.adapter.now()-e.lastInput<=.55
    local dir=fresh and e.direction or Vector3.zero
    if not fresh then e.sprint=false end
    local authorized=e.sprint and dir.Magnitude>0 and sprintSpeed or speed
    e.appliedSpeed=authorized -- validates displacement in the next physics interval.
    if not self.adapter.move(player,e.avatar,dir,authorized) then self:cancel(player,e) end
end
function Controller:snapshot(player,s)
    local e=self.entries[player]
    local active=e and e.s==s and not e.cancelled and e.phase=="active" or false
    local loading=e and e.s==s and not e.cancelled and e.loading or false
    local pos=active and self.adapter.position(player,e.avatar)
    local nearDoor=pos and Rules.canReboard(e.ticket,s.world,s,pos) or false
    -- Seven static room views in the owner's own interior, including the empty
    -- factory shell before commissioning. Camera selection has no transaction
    -- or movement authority; factory and crew occupancy are not inferred.
    local center=pos and e.ticket.center or nil
    local installed=committedFactory(s.p,s.id)
    local views={}
    if center then
        table.insert(views,{id="hangar",title="Ангар",eye=center+V(53,27,18),target=center+V(98,15,62)})
        if installed then table.insert(views,{id="factory",title="Цех",eye=center+V(135,30,-32),target=center+V(101,18,-65)}) end
        table.insert(views,{id="loading",title="Погрузка",eye=center+V(191,26,-32),target=center+V(174,11,-89)})
        table.insert(views,{id="warehouse",title="Склад",eye=center+V(47,35,-24),target=center+V(31,3,-62)})
        table.insert(views,{id="command",title="Командный центр",eye=center+V(-167,12,7),target=center+V(-195,4,0)})
        table.insert(views,{id="captain",title="Каюта капитана",eye=center+V(-135,10,-22),target=center+V(-145,3,-34)})
        if Profile.cabin(s.p,s.id) then table.insert(views,{id="crew",title="Каюта пилота 01",eye=center+V(-135,10,22),target=center+V(-145,3,34)}) end
        if e.room.factory then
            Room.update(e.room.factory,installed and 1 or 0,e.order~=nil,s.saving or e.order~=nil,e.order and not s.saving and e.order.remaining or nil,A.settlement.workshopSeconds)
            Room.stock(e.room.factory,installed and s.p.tycoon.stock or {})
            local key=tostring(installed)..":"..tostring(Profile.cabin(s.p,s.id)~=nil)..":"..tostring(s.p.settlementDistrict)
            if key~=e.accessKey then syncAccess(e.room.factory,s.p,s.id);e.accessKey=key end
        end
    end
    local free=math.max(0,A.hold(s.p,s.p.ship)-A.cargo(s.p))
    return {revision=s.p.rev,review=e and e.management==true or false,remaining=e and e.order and e.order.remaining or nil,
        entitlements=access(s.p,s.id),prices=prices(s.p,s.id),crew=Profile.cabin(s.p,s.id),
        pad=active and pos and Rules.padAt(e.ticket,pos) or nil,padRemaining=e and e.padDwell and e.padDwell.remaining or nil,
        free=free,amount=math.min(math.floor(free/4),installed and #s.p.tycoon.stock or 0),
        phase=active and "active" or loading and "loading" or "none",active=active,canExit=loading or nearDoor,
        canEnter=not e and Rules.canEnter(s.world,s)==true or false,nearDoor=nearDoor,
        nearConsole=pos and Rules.canLoad(e.ticket,s.world,s,pos) or false,nearFactory=pos and not Rules.padAt(e.ticket,pos) and Rules.canBuild(e.ticket,s.world,s,pos) or false,center=center,entryLook=center and center+Rules.spawnFacing or nil,views=views}
end

-- Real Roblox adapter. The lifecycle above is tested with a mock; actual engine
-- avatar loading, movement/camera, replication and reset must pass Studio QA
-- before the flag is enabled in a release.
function Controller.roblox()
    local Players=game:GetService("Players")
    local Workspace=game:GetService("Workspace")
    local adapter={now=os.clock,run=task.spawn}
    function adapter.connected(player) return player.Parent==Players end
    local function part(model,name,offset,size,color,collide,center)
        local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.Size=size;p.CFrame=CFrame.new(center+offset)
        p.Color=color;p.CanCollide=collide;p.CanTouch=false;p.CanQuery=collide;p.CastShadow=collide;p.Parent=model;return p
    end
    function adapter.createRoom(t)
        local model=Instance.new("Model");model.Name="PersonalStation_"..t.slot
        local factory
        local ok,spawn=pcall(function()
            -- R2 segmented shell belongs to Room.create. Do not put an
            -- enclosing rectangular floor or redundant colliders around it.
            local c=t.center
            local trim=Color3.fromRGB(87,212,226)
            local owned=t.profile.owned and t.profile.owned[tostring(t.ship)] and A.ships[t.ship] or nil
            factory=Room.create(model,c,owned and t.ship or nil,owned and owned.name or nil)
            Room.update(factory,committedFactory(t.profile,t.id) and 1 or 0,false,false)
            syncAccess(factory,t.profile,t.id)
            part(model,"BoardShip",V(Rules.door.X,.08,Rules.door.Z),V(10,.15,9),trim,false,c)
            local pad=Instance.new("SpawnLocation");pad.Name="PrivateSpawn";pad.Anchored=true;pad.CanCollide=false;pad.CanTouch=false
            pad.Neutral=true;pad.Enabled=true;pad.Duration=0;pad.Transparency=1;pad.Size=V(4,1,4)
            pad.CFrame=CFrame.new(c+V(Rules.spawn.X,.5,Rules.spawn.Z));pad.Parent=model
            model.Parent=Workspace
            return pad
        end)
        if not ok then model:Destroy();return nil end
        return {model=model,spawn=spawn,factory=factory}
    end
    function adapter.destroyRoom(room) if room then room.model:Destroy() end end
    function adapter.destroyAvatar(player,avatar)
        if avatar then
            if player.Character==avatar then player.Character=nil end
            avatar:Destroy()
        end
    end
    local function body(player,avatar)
        if not avatar or player.Character~=avatar or not avatar.Parent then return end
        local root=avatar:FindFirstChild("HumanoidRootPart")
        local human=avatar:FindFirstChildOfClass("Humanoid")
        if not root or not root:IsA("BasePart") or not human or human.Health<=0 then return end
        return root,human
    end
    function adapter.spawnAvatar(player,room,t)
        if not adapter.connected(player) or player.Character then return nil end
        local previous=player.RespawnLocation
        player.RespawnLocation=room.spawn
        local ok=pcall(function() player:LoadCharacterAsync() end)
        if player.RespawnLocation==room.spawn then player.RespawnLocation=previous end
        local avatar=player.Character
        if not ok or not adapter.connected(player) then adapter.destroyAvatar(player,avatar);return nil end
        local root,human=body(player,avatar)
        if not root then adapter.destroyAvatar(player,avatar);return nil end
        local ready=pcall(function()
            avatar:PivotTo(CFrame.lookAt(t.center+Rules.spawn,t.center+Rules.spawnFacing))
            root.AssemblyLinearVelocity=Vector3.zero;root.AssemblyAngularVelocity=Vector3.zero
            if not root:CanSetNetworkOwnership() then error("ownership unavailable") end
            root:SetNetworkOwner(nil)
            human.WalkSpeed=speed;human.JumpPower=0;human.JumpHeight=0;human:SetStateEnabled(Enum.HumanoidStateType.Jumping,false)
        end)
        if not ready then adapter.destroyAvatar(player,avatar);return nil end
        return avatar
    end
    function adapter.position(player,avatar)
        local root=body(player,avatar)
        if not root then return end
        local ok,owner=pcall(function() return root:GetNetworkOwner() end)
        if ok and owner==nil then return root.Position end
    end
    function adapter.teleport(player,avatar,position)
        local root=body(player,avatar)
        if not root or not position then return false end
        local ok=pcall(function()
            avatar:PivotTo(CFrame.new(position))
            root.AssemblyLinearVelocity=Vector3.zero;root.AssemblyAngularVelocity=Vector3.zero
        end)
        return ok
    end
    function adapter.move(player,avatar,direction,authorized)
        local root,human=body(player,avatar)
        if not root then return false end
        local ok,owner=pcall(function() return root:GetNetworkOwner() end)
        if not ok or owner~=nil then return false end
        return pcall(function() human.WalkSpeed=authorized==sprintSpeed and sprintSpeed or speed;human:Move(direction,false) end)
    end
    return Controller.new(adapter)
end
return Controller
