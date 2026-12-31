local Fx={}
local audio=game:GetService("SoundService")
local debris=game:GetService("Debris")
local ids={} -- CONFIG_IDS
local built={Engine="action_falling.ogg",Cabin="action_falling.ogg",Boost="action_jump.mp3",Warp="action_falling.ogg",UI="volume_slider.ogg",Dock="action_jump_land.mp3",Bump="impact_explosion_03.mp3"}
local loops={Orbit=true,Pressure=true,Engine=true,Cabin=true}
local custom,backup,last={},{},{}
-- A client-only music bus keeps the existing crossfade intact, and also
-- reaches already-playing fallback notes. Engines, alerts and UI are not on it.
local musicBus=Instance.new("SoundGroup")
musicBus.Name="PerigeeMusic"
musicBus.Volume=1
musicBus.Parent=audio
local duckConfig={Radio={.52,.72},RadioTail={.52,.45},ShieldHit={.67,.65},HullHit={.58,.75}}
local duckFloor,duckUntil=1,-math.huge
local function requestDuck(k,t)
    local spec=duckConfig[k]
    if not spec then return end
    if t>=duckUntil then duckFloor=1 end
    duckFloor=math.min(duckFloor,spec[1])
    duckUntil=math.max(duckUntil,t+spec[2])
end
local function mixDuck(t,dt)
    local target=t<duckUntil and duckFloor or 1
    local current=musicBus.Volume
    if current==target then return end
    local tau=target<current and .085 or .65
    local value=current+(target-current)*(1-math.exp(-math.clamp(dt,0,.2)/tau))
    if math.abs(target-value)<.001 then value=target end
    musicBus.Volume=value
end
local function voice(name,url,loop)
    local s=Instance.new("Sound")
    s.Name="Perigee_"..name
    s.SoundId=url
    s.Volume=0
    s.Looped=loop==true
    if name=="Orbit" or name=="Pressure" then s.SoundGroup=musicBus end
    s.Parent=audio
    return s
end
for k,file in pairs(built) do
    backup[k]=voice(k,"rbxasset://sounds/"..file,loops[k])
end
for k,id in pairs(ids) do custom[k]=voice(k,"rbxassetid://"..id,loops[k]) end
-- Preserve the authorised Engine source and its old pitch limits. Initialise
-- before the first Play, rather than starting a loop at its default 1x pitch.
backup.Engine.PlaybackSpeed=.58
if custom.Engine then custom.Engine.PlaybackSpeed=.85 end
local enginePitchFallback,enginePitchCustom=.58,.85
local function enginePitch(speed,dt)
    -- Old min() reached both ceilings around 248 m/s. Reserve the upper
    -- part of the same range for open-space cruise and boost instead.
    speed=math.max(0,speed)
    local low=math.min(1,speed/200)
    local fast=math.clamp((speed-200)/420,0,1)
    local fallback=.58+.42*low+.23*fast
    local primary=.85+.25*low+.15*fast
    local blend=1-math.exp(-math.clamp(dt,0,.2)/.22)
    local function settle(current,target)
        local nextPitch=current+(target-current)*blend
        return math.abs(target-nextPitch)<.0001 and target or nextPitch
    end
    enginePitchFallback=settle(enginePitchFallback,fallback)
    enginePitchCustom=settle(enginePitchCustom,primary)
    if backup.Engine.PlaybackSpeed~=enginePitchFallback then backup.Engine.PlaybackSpeed=enginePitchFallback end
    -- Track pitch even while loading; the existing volume crossfade then
    -- admits the original clip at its current pitch without a sudden note.
    if custom.Engine and custom.Engine.PlaybackSpeed~=enginePitchCustom then custom.Engine.PlaybackSpeed=enginePitchCustom end
end
-- Independent cockpit voices: damage cannot interrupt a menu click or Bump.
-- The uploaded Bump is an extremely quiet, low-frequency contact sound;
-- reserve it for contacts. Damage uses the much shorter and quieter built-in
-- landing transient, not the loud explosion, unless a dedicated ID is loaded.
local cockpitSources={Radio="UI",RadioTail="UI",ShieldHit="Dock",HullHit="Dock"}
local damageFallbackVolume={ShieldHit=.85,HullHit=.88}
local cockpitEQ={Radio={-6,1,-9},RadioTail={-6,0,-10},ShieldHit={-6,0,1},HullHit={0,1,-2}}
local function filter(sound,k)
    local gains=cockpitEQ[k]
    local eq=Instance.new("EqualizerSoundEffect")
    eq.LowGain,eq.MidGain,eq.HighGain=gains[1],gains[2],gains[3]
    eq.Parent=sound
end
for k,from in pairs(cockpitSources) do
    backup[k]=voice(k,"rbxasset://sounds/"..built[from],false)
    filter(backup[k],k)
    -- Use the clear, quiet built-in UI click for radio, not the uploaded
    -- bass-heavy UI clip. Dedicated cockpit IDs, if authorized, take priority.
    if custom[k] then filter(custom[k],k) end
end
local function ready(k) return custom[k] and custom[k].IsLoaded end
local function cue(k,v,pitch,cd,fallbackScale)
    local t=os.clock()
    if t-(last[k] or -10)<cd then return end
    last[k]=t
    local ok=ready(k)
    local s=ok and custom[k] or backup[k]
    if not s then return end
    s:Stop()
    s.Volume=ok and v or (damageFallbackVolume[k] or v*(fallbackScale or .32))
    s.PlaybackSpeed=pitch
    s:Play()
    -- Only a cue that actually played can duck the music. A rate-limited
    -- snapshot, menu click or unavailable voice cannot keep it suppressed.
    requestDuck(k,t)
    return true
end
function Fx.click() cue("UI",.35,1,.14) end
function Fx.hit(d) cue("Bump",.34*math.clamp(1-d/900,0,1),.93,.35) end
local beat,nextBeat=0,0
local function score(t,danger,level)
    if t<nextBeat or level<.01 then return end
    nextBeat=t+(danger and 1.15 or 2.45)
    local notes=danger and {0,7,3,10,0,6,3,-2} or {0,7,14,9,4,12,7,2}
    beat=beat%8+1
    for i,n in ipairs({notes[beat],-12+(beat>4 and -5 or 0)}) do
        if i==2 and beat%2==0 then break end
        local s=backup.UI:Clone()
        s.PlaybackSpeed=.38*2^(n/12)
        s.Volume=level*(i==1 and .39 or .25)
        s.SoundGroup=musicBus
        local echo=Instance.new("ReverbSoundEffect")
        echo.DecayTime=5
        echo.WetLevel=-6
        echo.DryLevel=-9
        echo.Parent=s
        s.Parent=audio
        s:Play()
        debris:AddItem(s,7)
    end
end
local function blend(s,target,dt,tau)
    if not s then return end
    if target>0 and not s.IsPlaying then s:Play() end
    s.Volume+=(target-s.Volume)*(1-math.exp(-dt/tau))
    if target==0 and s.Volume<.001 and s.IsPlaying then s:Stop() end
end
local alarm,dockAt,boost,prevMode=0,-10,false,nil
local boostBlocked=false -- awaiting the actual post-jump state packet
local function cancelBoost()
    boost=false
    backup.Boost:Stop()
    if custom.Boost then custom.Boost:Stop() end
end
local previousVitals
local nearLatched,attackLatched,rocketLatched=false,false,false
local nearAt,shotAt,lastRadio,lastDamage=-math.huge,-math.huge,-math.huge,-math.huge
local radioEpoch=0
local function cancelRadio()
    radioEpoch+=1
    backup.Radio:Stop();backup.RadioTail:Stop()
    if custom.Radio then custom.Radio:Stop() end
    if custom.RadioTail then custom.RadioTail:Stop() end
end
local function hostile(e)
    return type(e.id)=="number" and type(e.hull)=="number" and type(e.hp)=="number" and e.hp>0 and not e.ship and not e.courier and e.pos~=nil
end
-- An advisory must not consume the first incoming-fire event. The
-- caller latches that edge, so a suppressed warning cannot be retried.
local lastAttack=-math.huge
local function radio(attack,t)
    if attack then
        if t-lastAttack<2.5 then return false end
        lastAttack=t
        -- Replace an advisory still in flight, including its delayed tail.
        if t-lastRadio<2.5 then
            radioEpoch+=1
            backup.RadioTail:Stop()
            if custom.RadioTail then custom.RadioTail:Stop() end
        end
    elseif t-lastRadio<5 then return false end
    lastRadio=t
    local epoch=radioEpoch
    -- Deliberate two-beep radio rhythm, not a loud siren. The second tone
    -- is cancelled on a jump/dock so an old packet cannot sound in a new scene.
    if cue("Radio",attack and .42 or .36,attack and 1.48 or 1.32,0,.62) then
        task.delay(.20,function()
            if radioEpoch==epoch and prevMode=="space" then
                cue("RadioTail",attack and .32 or .25,attack and 1.12 or .88,0,.62)
            end
        end)
        return true
    end
    return false
end
local function damageCue(s,t,system,ship)
    local p=previousVitals
    if p and p.system==system and p.ship==ship and p.fit==s.fit
        and (p.mode=="space" or p.mode=="surface") and (s.mode==p.mode or s.mode=="down")
        and type(s.hp)=="number" and type(s.armor)=="number" and type(s.shield)=="number" then
        local hull=p.hp-s.hp>.05 or p.armor-s.armor>.05
        local shield=p.shield-s.shield>.05
        if (hull or shield) and t-lastDamage>=.72 then
            lastDamage=t
            if hull then cue("HullHit",.46,.86,0,.62)
            else cue("ShieldHit",.43,1.48,0,.62) end
        end
    end
    if type(s.hp)=="number" and type(s.armor)=="number" and type(s.shield)=="number" then
        previousVitals={system=system,ship=ship,fit=s.fit,mode=s.mode,hp=s.hp,armor=s.armor,shield=s.shield}
    else previousVitals=nil end
end
local ashState=(function()
-- One adapter per local client session. seq below counts emitted edges only.
return function(Cues)
    local prior, bus, serial = nil, nil, 0
    local seen, waiting = {}, {}
    local function emit(kind, level)
        serial += 1
        return bus:push({seq=serial,kind=kind,level=level,confirmed=kind=="settlement" or kind=="turnin"})
    end
    return function(s)
        local done = s.p and s.p.completed
        if type(done)~="table" then
            if bus then bus:destroy() end
            bus, prior, waiting = nil, nil, {}
            return
        end
        local r = s.raid
        local inside = r~=nil
        local id = r and r.eventId
        local old = prior
        local same = old and id and old.id==id
        if same and r.revision<old.rev then return end
        if not bus then bus=Cues.new(serial,inside) end
        local cloud = s.storage=="cloud"
        local stable = old and old.cloud and cloud and old.system==s.p.system
        local cur = {inside=inside,system=s.p.system,cloud=cloud,id=id,rev=r and r.revision,
            status=r and r.status, opt=r and r.optIn, markers={}, held={}, mode=s.mode}
        prior=cur
        local function fresh(key,eligible,pending)
            if done[key]~=true then waiting[key]=nil return false end
            if not seen[key] then
                seen[key]=true
                if stable and eligible then waiting[key]=true end
            end
            if not stable or not eligible then waiting[key]=nil end
            if waiting[key] and pending==false then waiting[key]=nil return true end
            return false
        end
        local level
        for n=1,3 do
            local eligible=not inside and s.mode=="dock" and s.station and s.station.valid and s.station.level==n
            if fresh("settlement:level:"..n,eligible,s.stationPending) then level=n end
        end
        local sold=false
        if id then
            for _,m in ipairs(r.markers) do cur.markers[m.index]=true end
            for _,i in ipairs(r.held) do cur.held[i]=true end
            for i=1,4 do
                if fresh("raid:"..id..":"..i,same and s.mode=="dock",r.pending) then sold=true end
            end
            local npc=r.npc
            if npc and npc.active and npc.hp>0 and r.status=="convoy" and r.optIn
                and s.mode=="space" and s.safe==false then
                cur.npc,cur.pos,cur.dist=npc.id,npc.pos,(npc.pos-s.pos).Magnitude
            end
        end
        if not old then return end
        if old.inside~=inside then
            waiting={}
            emit(inside and "enter" or "exit")
            return
        end
        if level then emit("settlement",level) return end
        if not same then return end
        if sold then emit("turnin") return end
        if not (old.opt and cur.opt and s.mode=="space" and old.mode=="space") then return end
        if cur.npc and old.npc==cur.npc and old.dist>1350 and cur.dist<=1350 and cur.dist>1150
            and (old.pos-cur.pos).Magnitude>.01 then emit("contact") end
        if cur.status~="cargo" then return end
        if cur.rev==old.rev+1 then
            for i in pairs(cur.held) do
                if old.markers[i] and not old.held[i] then emit("pickup") return end
            end
        end
        if old.status=="convoy" and cur.rev==0 and next(cur.markers) then emit("drop") end
    end
end

end)()((function()
-- Local presentation only. The caller supplies committed events, never requests.
local Cues = {}
-- gain, minimum interval, pitches in playback-speed units
local patterns = {
    enter = {.105, 3, {.65, .97}},
    exit = {.095, 3, {.97, .65}},
    contact = {.075, 12, {.81}},
    drop = {.085, 2, {.72, .57}},
    pickup = {.105, .9, {.91, 1.21}},
    pending = {.072, 4, {.54}},
    turnin = {.135, 2, {.76, .96, 1.14}},
    L1 = {.115, 2, {.67, 1.00}},
    L2 = {.12, 2, {.67, .84, 1.00}},
    L3 = {.125, 2, {.67, 1.00, 1.34}},
}
local function integer(x)
    return type(x)=="number" and x>=0 and x<9007199254740992 and x%1==0
end

function Cues.new(baseline, inRaid)
    assert(integer(baseline) and type(inRaid)=="boolean")
    local voice = Instance.new("Sound")
    voice.Name = "Perigee_AshCue"
    voice.SoundId = "rbxasset://sounds/volume_slider.ogg"
    voice.Volume = 0
    voice.Parent = game:GetService("SoundService")
    local seq, epoch, untilTime, priority = baseline, 0, 0, 0
    local last = {}
    local self = {}

    function self:cancel()
        epoch += 1
        untilTime, priority = 0, 0
        if voice then voice:Stop() end
    end

    function self:destroy()
        self:cancel()
        if voice then voice:Destroy() voice=nil end
    end

    function self:push(e)
        if not voice or type(e)~="table" or not integer(e.seq) or e.seq<=seq then return false end
        seq = e.seq
        local k, rank = e.kind, 1
        if k=="enter" or k=="exit" then
            if (k=="enter")==inRaid then return false end
            inRaid = k=="enter"
            if priority<4 then self:cancel() end
            rank = 3
        elseif k=="settlement" then
            if inRaid or e.confirmed~=true or not integer(e.level) or e.level<1 or e.level>3 then return false end
            k = "L"..tostring(e.level)
            rank = 4
        elseif k=="turnin" then
            if e.confirmed~=true then return false end
            rank = 4
        elseif k=="pending" then
            if e.rejected~=true then return false end
        elseif k=="contact" or k=="drop" or k=="pickup" then
            if not inRaid then return false end
            if k=="pickup" then rank=2 end
        else
            return false
        end
        local spec, now = patterns[k], os.clock()
        if now-(last[k] or -math.huge)<spec[2] or (now<untilTime and rank<=priority) then return false end
        if not voice.IsLoaded then return false end
        self:cancel()
        local token = epoch
        last[k], priority, untilTime = now, rank, now+.19*(#spec[3]-1)+.32
        local function note(i)
            if token~=epoch or not voice or not voice.IsLoaded then return end
            voice:Stop()
            voice.Volume = spec[1]
            voice.PlaybackSpeed = spec[3][i]
            voice:Play()
        end
        note(1)
        for i=2,#spec[3] do
            task.delay(.19*(i-1),function() note(i) end)
        end
        return true
    end
    return self
end
return Cues

end)())
function Fx.state(s,list,effects)
    ashState(s)
    local t=os.clock()
    local system=s.p and s.p.system
    local ship=s.p and s.p.ship
    if prevMode and s.mode=="dock" and prevMode~="dock" then
        dockAt=t
        cue("Dock",.38,1,2)
    end
    local changed=not previousVitals or previousVitals.system~=system or prevMode~=s.mode
    if changed and prevMode=="space" then cancelBoost() end
    boostBlocked=false -- this snapshot, not the queued old one, is authoritative
    if changed then
        -- Drop old-scene holds, but let the render envelope release smoothly.
        -- A fresh damage cue (including a genuine down event) can duck again.
        duckFloor,duckUntil=1,-math.huge
        cancelRadio()
        nearLatched,attackLatched,rocketLatched=false,false,false
        nearAt,shotAt=-math.huge,-math.huge
    end
    damageCue(s,t,system,ship)
    prevMode=s.mode
    -- Protected lanes never announce a nearby threat: NPCs cannot attack there.
    if s.mode~="space" or s.safe==true then
        if nearLatched or attackLatched or rocketLatched then cancelRadio() end
        nearLatched,attackLatched,rocketLatched=false,false,false
        nearAt,shotAt=-math.huge,-math.huge
        return
    end
    local close,within,nearby=false,false,{}
    for _,e in ipairs(list or {}) do
        if hostile(e) then
            local dist=(e.pos-s.pos).Magnitude
            if dist<850 then alarm=t+4 end
            if dist<=1500 then
                table.insert(nearby,e)
                if e.state~="Отход" then
                    within=true
                    if dist<=1150 then close=true end
                end
            end
        end
    end
    if within then nearAt=t elseif t-nearAt>=3 then nearLatched=false end
    local entered=close and not nearLatched
    -- Do not consume a proximity edge until it can actually issue a cue.
    -- A new encounter may begin while the five-second radio cooldown holds.
    -- Effects describe shot origin and endpoint, not target ID. Treat only
    -- a verified enemy's shot ending within 65 m as incoming nearby fire.
    local incoming=false
    for _,event in ipairs(effects or {}) do
        if event[1]=="enemy" and event[2] and event[3] and (event[3]-s.pos).Magnitude<=65 then
            for _,e in ipairs(nearby) do
                if (event[2]-e.pos).Magnitude<=180 then incoming=true break end
            end
        end
        if incoming then break end
    end
    if incoming then shotAt=t elseif t-shotAt>=3 then attackLatched=false end
    local attack=incoming and not attackLatched
    if incoming then attackLatched=true end
    local rocket=type(s.rocketAlert)=="number" and s.rocketAlert>0
    attack=attack or (rocket and not rocketLatched)
    rocketLatched=rocket
    if attack then
        radio(true,t)
        if close then nearLatched=true end -- attack replaces the advisory
    elseif entered and radio(false,t) then
        nearLatched=true
    end
end
local started,gui,wash,lines,rings=-10,nil,nil,{},{}
function Fx.jump()
    cancelBoost();boostBlocked=true
    cancelRadio() -- state packet is buffered during the visual transition
    started=os.clock()
    cue("Warp",.38,1.42,2)
    if ready("Warp") then custom.Warp.TimePosition=.55 end
    if gui then return end
    gui=Instance.new("ScreenGui")
    gui.Name="PerigeeSlip"
    gui.IgnoreGuiInset=true
    gui.ResetOnSpawn=false
    gui.DisplayOrder=20
    gui.Parent=game.Players.LocalPlayer:WaitForChild("PlayerGui")
    wash=Instance.new("Frame")
    wash.Size=UDim2.fromScale(1,1)
    wash.BackgroundColor3=Color3.fromRGB(13,25,48)
    wash.BackgroundTransparency=1
    wash.BorderSizePixel=0
    wash.Parent=gui
    -- Reuse a quieter set of streaks and two thin expanding rings.
    for i=1,36 do
        local f=Instance.new("Frame")
        f.AnchorPoint=Vector2.new(.5,.5)
        f.BorderSizePixel=0
        f.BackgroundColor3=i%5==0 and Color3.fromRGB(255,209,155) or Color3.fromRGB(185,238,255)
        f.Rotation=i*137.508%360
        local g=Instance.new("UIGradient")
        g.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.84,.05),NumberSequenceKeypoint.new(1,1)})
        g.Parent=f
        f.Parent=gui
        lines[i]=f
    end
    for i=1,2 do
        local frame=Instance.new("Frame")
        frame.AnchorPoint=Vector2.new(.5,.5)
        frame.Position=UDim2.fromScale(.5,.5)
        frame.BackgroundTransparency=1
        frame.BorderSizePixel=0
        local corner=Instance.new("UICorner")
        corner.CornerRadius=UDim.new(1,0)
        corner.Parent=frame
        local stroke=Instance.new("UIStroke")
        stroke.Color=i==1 and Color3.fromRGB(176,220,238) or Color3.fromRGB(130,156,215)
        stroke.Thickness=1.5
        stroke.Transparency=1
        stroke.Parent=frame
        frame.Parent=gui
        rings[i]={frame=frame,stroke=stroke}
    end
end
function Fx.frame(cam,s,dt,thrust,shift)
    local t=os.clock()
    local age=t-started
    local u=math.clamp(age/2.6,0,1)
    local power=math.sin(math.pi*(u<.327 and .5*u/.327 or .5+.5*(u-.327)/.673))^2
    if gui then
        gui.Enabled=u<1
        if u<1 then
            local size=cam.ViewportSize
            local h=size.Y
            -- Darken the existing wash smoothly around the synchronized cut.
            -- Leave at least 48% of the scene visible even at peak strength;
            -- no new objects, hard blackout or bright flash.
            wash.BackgroundTransparency=1-.52*power^6
            for i,ring in ipairs(rings) do
                local phase=math.clamp(u*1.35-(i-1)*.23,0,1)
                local diameter=h*(.12+phase^1.8*2.15)
                ring.frame.Size=UDim2.fromOffset(diameter,diameter)
                ring.stroke.Transparency=1-.29*power*math.sin(math.pi*phase)^2
            end
            for i,f in ipairs(lines) do
                local a=math.rad(f.Rotation)
                local z=(i*.618+u*.36+u*u*1.6)%1
                local r=h*(.12+z*z*.99)
                f.Position=UDim2.fromOffset(size.X*.5+math.cos(a)*r,h*.5+math.sin(a)*r)
                f.Size=UDim2.fromOffset(h*(.015+.39*z*power),1+i%3)
                f.BackgroundTransparency=1-.72*power*math.sin(math.pi*z)^2
            end
        end
    end

    local flying=s.mode=="space" or s.mode=="surface"
    -- A held key is not a confirmed boost. The authoritative applied state
    -- is sampled with the same packet as speed and energy.
    local b=s.mode=="space" and not boostBlocked and s.boostActive==true
    if b and not boost then cue("Boost",.23,1,1.8) end
    boost=b
    local danger=s.mode=="space" and (t<alarm or s.danger==true or ((s.risk or 0)>=3 and not s.safe))
    local key=danger and "Pressure" or "Orbit"
    local gain=(t-dockAt<3 and .08 or .18)*(1-.78*power)
    mixDuck(t,dt)
    for k in pairs(loops) do
        local music=k=="Pressure" or k=="Orbit"
        local target=0
        if k==key then target=gain
        elseif k=="Engine" and flying then target=(.035+.15*math.min(1,s.speed/200)+(b and .07 or 0))*(1-power)
        elseif k=="Cabin" and s.mode~="down" then target=s.mode=="dock" and .21 or .055 end
        local ok=ready(k)
        blend(custom[k],ok and target or 0,dt,music and .9 or .32)
        blend(backup[k],ok and 0 or target*.38,dt,.4)
    end
    -- Keep the previous fallback only until the authorized uploaded music is loaded.
    if not ready(key) then score(t,danger,gain) end
    backup.Cabin.PlaybackSpeed=.36
    enginePitch(flying and s.speed or 0,dt)
    if backup.Warp.IsPlaying then
        backup.Warp.Volume=.19*power
        backup.Warp.PlaybackSpeed=.5+power
        if u==1 then backup.Warp:Stop() end
    end
    return power
end
local sweep
function Fx.scan(ship,progress)
    if sweep and (not progress or sweep.Parent~=ship) then sweep:Destroy() sweep=nil end
    if not progress then return end
    if not sweep then
        sweep=Instance.new("Part")
        sweep.Name="ScanArc"
        sweep.Anchored=true
        sweep.CanQuery=false
        sweep.CanCollide=false
        sweep.CanTouch=false
        sweep.CastShadow=false
        sweep.Material=Enum.Material.Neon
        sweep.Color=Color3.fromRGB(178,157,255)
        sweep.Size=Vector3.new(9,.08,.14)
        sweep.Parent=ship
    end
    sweep.CFrame=ship:GetPivot()*CFrame.new(0,2.25,4-progress*11)
    sweep.Transparency=1-.75*math.sin(progress*math.pi)
end
return Fx
