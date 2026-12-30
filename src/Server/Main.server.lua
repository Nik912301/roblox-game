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
    local ok,p,storage=pcall(Storage.load,player)
    if not ok or not p then
        pending[player]=nil
        if not ok then warn("[Perigee] Initial load failed") end
        if player.Parent==Players and not closing then
            player:Kick("РџСЂРѕС„РёР»СЊ Р·Р°РЅСЏС‚ РёР»Рё РЅРµРґРѕСЃС‚СѓРїРµРЅ. РџРѕРІС‚РѕСЂРёС‚Рµ РІС…РѕРґ С‡РµСЂРµР· РЅРµСЃРєРѕР»СЊРєРѕ РјРёРЅСѓС‚.")
        end
        return
    end
    if player.Parent~=Players or closing then
        -- A load that finishes after disconnect/shutdown still owns a lease.
        -- Keep the pending marker through this yielding release so close and
        -- duplicate joins cannot overlook the in-flight operation.
        local released,saved=pcall(Storage.save,player,p,true)
        pending[player]=nil
        if not released or not saved then warn("[Perigee] Pending join release failed") end
        return
    end
    pending[player]=nil
    local s=worlds[p.system]:add(player.UserId,player.DisplayName,p,storage)
    s.port=function(cmd,index) return Storage.port(player,p,cmd,index,s.mode,s.pos) end
    s.claimPending=function() return Storage.claimPending(player) end
    s.raidPort=function(receipt) return Storage.raidSale(player,p,receipt,s.mode) end
    s.raidTxn=function(op,receipt) return Storage.raidTransition(player,p,op,receipt,s.mode) end
    s.stationCommission=function(ticket) return Storage.stationCommission(player,p,ticket) end
    s.tycoonPort=function(ticket) return Storage.tycoon(player,p,ticket) end
    clients[player]={pilot=s,budget=30}
    print("[Perigee] Pilot ready",storage)
end

local function leave(player)
    local c=clients[player]
    if not c then return end
    clients[player]=nil
    -- A late removal must not delete a replacement pilot for the same ID.
    local w=c.pilot.world
    if c.pilot.productionEpoch then c.pilot.productionEpoch+=1;c.pilot.stationProductionTicket=nil end
    c.pilot.tycoonFlight=nil;c.pilot.tycoonQueued=nil;c.pilot.tycoonWork=nil
    if w.players[player.UserId]==c.pilot then
        if w.raid then w:raidDisconnect(c.pilot) end
        w.players[player.UserId]=nil
    end
    saves+=1
    -- Detached actor cannot receive gameplay or duplicate release while the write yields.
    local deadline
    if w.raid and w.raidFlushDeparture and require(root.Atlas).raid.repeatable then
        deadline=os.clock()+20
        while c.pilot.saving and os.clock()<deadline do task.wait(.1) end
        if not c.pilot.saving then
            if Storage.claimPending(player) then Storage.resolveClaim(player,c.pilot.p,true) end
            w:raidFlushDeparture(c.pilot)
        end
    end
    Profile.remember(c.pilot)
    if not Storage.save(player,c.pilot.p,true,deadline) then warn("[Perigee] Final save failed") end
    saves-=1
end

remote.OnServerEvent:Connect(function(player,cmd,arg)
    local c=clients[player]
    if not c or closing then return end
    local cost=cmd=="input" and 1 or 3
    if c.budget<cost then return end
    c.budget-=cost
    local w=c.pilot.world
    -- The injected Player identifies its client, but a stale client can no
    -- longer act if its pilot was replaced by a newer lease in this world.
    if w.players[player.UserId]~=c.pilot then return end
    local hasClaim=Storage.claimPending(player)
    local evacuating=w.raidPending and w:raidPending(c.pilot)
    if evacuating then
        -- Only validated flight movement/home. Never replay a claim command,
        -- preserve consent/incoming damage and suppress all outgoing fire.
        local s=c.pilot
        s.pvpTarget,s.target,s.track,s.lock=nil,nil,false,0
        if s.input then s.input.fire=false end
        if cmd=="input" then
            if typeof(arg)=="table" then w:input(s,{arg[1],arg[2],arg[3],nil,arg[5],arg[6],false}) end
            return
        elseif cmd=="home" then
            w:command(s,cmd,arg);return
        elseif s.saving or not hasClaim then return end
    end
    if hasClaim then
        -- Hold new player actions until the exact durable claim is known.
        -- Do not replay a stale UI command after recovering the profile.
        if cmd=="input" or c.pilot.saving then return end
        local restored=Storage.resolveClaim(player,c.pilot.p)
        if clients[player]~=c or c.pilot.world.players[player.UserId]~=c.pilot then return end
        if restored then
            c.pilot.stats=require(root.Atlas).stats(c.pilot.p)
            c.pilot.world:note(c.pilot,"РЎРѕС…СЂР°РЅРµРЅРёРµ РІРѕСЃСЃС‚Р°РЅРѕРІР»РµРЅРѕ. РџРѕРІС‚РѕСЂРёС‚Рµ РґРµР№СЃС‚РІРёРµ.")
        else
            c.pilot.world:note(c.pilot,"РќР°РіСЂР°РґР° РЅРµ РїРѕРґС‚РІРµСЂР¶РґРµРЅР°. РџРѕРІС‚РѕСЂРёС‚Рµ РїРѕР·РґРЅРµРµ РёР»Рё РІРѕР№РґРёС‚Рµ Р·Р°РЅРѕРІРѕ.")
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
            if c.pilot.world.players[player.UserId]~=c.pilot then continue end
            task.spawn(function()
                -- Scheduling may cross a leave or a same-ID replacement.
                if clients[player]~=c or c.pilot.world.players[player.UserId]~=c.pilot then return end
                Profile.remember(c.pilot)
                local hadClaim=Storage.claimPending(player)
                local saved=Storage.save(player,c.pilot.p,false)
                if clients[player]==c and c.pilot.world.players[player.UserId]==c.pilot then
                    if hadClaim and not Storage.claimPending(player) then
                        c.pilot.stats=require(root.Atlas).stats(c.pilot.p)
                        c.pilot.world:note(c.pilot,"РЎРѕС…СЂР°РЅРµРЅРёРµ РІРѕСЃСЃС‚Р°РЅРѕРІР»РµРЅРѕ. РџРѕРІС‚РѕСЂРёС‚Рµ РґРµР№СЃС‚РІРёРµ.")
                    end
                    if not saved then
                        warn("[Perigee] Autosave failed")
                        c.pilot.world:note(c.pilot,"РЎР±РѕР№ Р°РІС‚РѕСЃРѕС…СЂР°РЅРµРЅРёСЏ  /  РїРѕРІС‚РѕСЂ С‡РµСЂРµР· РјРёРЅСѓС‚Сѓ")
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
    if saves>0 or next(pending) then warn("[Perigee] Shutdown save deadline reached") end
end)
print("[Perigee] Server online")
