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
local previousVitals
local nearLatched,attackLatched,rocketLatched=false,false,false
local nearAt,shotAt,lastRadio,lastDamage=-math.huge,-math.huge,-math.huge,-math.huge
local radioEpoch=0
local function hostile(e)
    return type(e.id)=="number" and type(e.hull)=="number" and type(e.hp)=="number" and e.hp>0 and not e.ship and not e.courier and e.pos~=nil
end
-- An advisory must not consume the first incoming-fire event. The
-- caller latches that edge, so a suppressed warning cannot be retried.
local lastAttack=-math.huge
local function radio(attack,t)
    if attack then
        if t-lastAttack<2.5 then return end
        lastAttack=t
        -- Replace an advisory still in flight, including its delayed tail.
        if t-lastRadio<2.5 then
            radioEpoch+=1
            backup.RadioTail:Stop()
            if custom.RadioTail then custom.RadioTail:Stop() end
        end
    elseif t-lastRadio<5 then return end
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
    end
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
function Fx.state(s,list,effects)
    local t=os.clock()
    local system=s.p and s.p.system
    local ship=s.p and s.p.ship
    if prevMode and s.mode=="dock" and prevMode~="dock" then
        dockAt=t
        cue("Dock",.38,1,2)
    end
    local changed=not previousVitals or previousVitals.system~=system or prevMode~=s.mode
    if changed then
        -- Drop old-scene holds, but let the render envelope release smoothly.
        -- A fresh damage cue (including a genuine down event) can duck again.
        duckFloor,duckUntil=1,-math.huge
        radioEpoch+=1
        nearLatched,attackLatched,rocketLatched=false,false,false
        nearAt,shotAt=-math.huge,-math.huge
    end
    damageCue(s,t,system,ship)
    prevMode=s.mode
    -- Protected lanes never announce a nearby threat: NPCs cannot attack there.
    if s.mode~="space" or s.safe==true then
        if nearLatched or attackLatched or rocketLatched then radioEpoch+=1 end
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
    if close then nearLatched=true end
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
    if attack then radio(true,t) elseif entered then radio(false,t) end
end
local started,gui,wash,lines,rings=-10,nil,nil,{},{}
function Fx.jump()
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
    local b=s.drive=="boost" or (shift and thrust and s.mode=="space" and s.energy>1 and not s.cooling)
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
        elseif k=="Cabin" then target=s.mode=="dock" and .21 or .055 end
        local ok=ready(k)
        blend(custom[k],ok and target or 0,dt,music and .9 or .32)
        blend(backup[k],ok and 0 or target*.38,dt,.4)
    end
    -- Keep the previous fallback only until the authorized uploaded music is loaded.
    if not ready(key) then score(t,danger,gain) end
    backup.Cabin.PlaybackSpeed=.36
    backup.Engine.PlaybackSpeed=.58+math.min(.65,s.speed/380)
    if ready("Engine") then custom.Engine.PlaybackSpeed=.85+math.min(.4,s.speed/620) end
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
