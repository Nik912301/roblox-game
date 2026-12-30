local Players=game:GetService("Players")
local Run=game:GetService("RunService")
Players.CharacterAutoLoads=false
local root=game.ReplicatedStorage.Perigee
local remote=root.Link
local World=require(script.Parent.World)
local Storage=require(script.Parent.Storage)
local Profile=require(script.Parent.Profile)
local worlds=World.network()
local clockWorld=worlds[require(root.Atlas).active]
local pending,clients={},{}
local closing=false
local saves=0

local function join(player)
    if clients[player] or pending[player] or closing then return end
    pending[player]=true
    local p,storage=Storage.load(player)
    pending[player]=nil
    if not p then
        player:Kick("Профиль занят или недоступен. Повторите вход через несколько минут.")
        return
    end
    if player.Parent~=Players or closing then Storage.save(player,p,true) return end
    local s=worlds[p.system]:add(player.UserId,player.DisplayName,p,storage)
    s.port=function(cmd,index) return Storage.port(player,p,cmd,index,s.mode,s.pos) end
    clients[player]={pilot=s,budget=30}
    print("[Perigee] Pilot ready",storage)
end

local function leave(player)
    local c=clients[player]
    if not c then return end
    clients[player]=nil
    c.pilot.world.players[player.UserId]=nil
    saves+=1
    Profile.remember(c.pilot)
    if not Storage.save(player,c.pilot.p,true) then warn("[Perigee] Final save failed") end
    saves-=1
end

remote.OnServerEvent:Connect(function(player,cmd,arg)
    local c=clients[player]
    if not c or closing then return end
    local cost=cmd=="input" and 1 or 3
    if c.budget<cost then return end
    c.budget-=cost
    local w=c.pilot.world
    if Storage.claimPending(player) then
        -- Hold new player actions until the exact durable claim is known.
        -- Do not replay a stale UI command after recovering the profile.
        if cmd=="input" or c.pilot.saving then return end
        local restored=Storage.resolveClaim(player,c.pilot.p)
        if clients[player]~=c then return end
        if restored then
            c.pilot.stats=require(root.Atlas).stats(c.pilot.p)
            c.pilot.world:note(c.pilot,"Сохранение восстановлено. Повторите действие.")
        else
            c.pilot.world:note(c.pilot,"Награда не подтверждена. Повторите позднее или войдите заново.")
        end
        return
    end
    if cmd=="input" then w:input(c.pilot,arg)
    else w:command(c.pilot,cmd,arg) end
end)

Players.PlayerAdded:Connect(join)
Players.PlayerRemoving:Connect(leave)
for _,player in ipairs(Players:GetPlayers()) do task.spawn(join,player) end

local acc,frame,saveAt=0,0,55
Run.Heartbeat:Connect(function(dt)
    if closing then return end
    acc+=math.min(.2,dt)
    while acc>=1/30 do
        acc-=1/30
        for _,world in pairs(worlds) do world:step(1/30) end
        frame+=1
        if frame%3==0 then
            local contacts={}
            for player,c in pairs(clients) do
                c.budget=math.min(30,c.budget+3)
                local w=c.pilot.world
                contacts[w]=contacts[w] or w:contacts()
                remote:FireClient(player,w:snapshot(c.pilot),contacts[w],w.effects)
            end
            for _,w in pairs(worlds) do w.effects={} end
        end
    end
    if clockWorld.time>saveAt then
        saveAt=clockWorld.time+55
        for player,c in pairs(clients) do
            task.spawn(function()
                Profile.remember(c.pilot)
                local hadClaim=Storage.claimPending(player)
                local saved=Storage.save(player,c.pilot.p,false)
                if clients[player] then
                    if hadClaim and not Storage.claimPending(player) then
                        c.pilot.stats=require(root.Atlas).stats(c.pilot.p)
                        c.pilot.world:note(c.pilot,"Сохранение восстановлено. Повторите действие.")
                    end
                    if not saved then
                        warn("[Perigee] Autosave failed")
                        c.pilot.world:note(c.pilot,"Сбой автосохранения  /  повтор через минуту")
                    end
                end
            end)
        end
    end
end)

game:BindToClose(function()
    closing=true
    for player in pairs(clients) do task.spawn(leave,player) end
    local untilTime=os.clock()+25
    while (saves>0 or next(pending)) and os.clock()<untilTime do task.wait(.1) end
end)
print("[Perigee] Server online")
