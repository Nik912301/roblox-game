local Fx={}
local audio=game:GetService("SoundService")
local debris=game:GetService("Debris")
local ids={} -- CONFIG_IDS
local built={Engine="action_falling.ogg",Cabin="action_falling.ogg",Boost="action_jump.mp3",Warp="action_falling.ogg",UI="volume_slider.ogg",Dock="action_jump_land.mp3",Bump="impact_explosion_03.mp3"}
local loops={Orbit=true,Pressure=true,Engine=true,Cabin=true}
local custom,backup,last={},{},{}
local function voice(name,url,loop)
    local s=Instance.new("Sound")
    s.Name="Perigee_"..name
    s.SoundId=url
    s.Volume=0
    s.Looped=loop==true
    s.Parent=audio
    return s
end
for k,file in pairs(built) do
    backup[k]=voice(k,"rbxasset://sounds/"..file,loops[k])
end
for k,id in pairs(ids) do custom[k]=voice(k,"rbxassetid://"..id,loops[k]) end
local function ready(k) return custom[k] and custom[k].IsLoaded end
local function cue(k,v,pitch,cd)
    local t=os.clock()
    if t-(last[k] or -10)<cd then return end
    last[k]=t
    local ok=ready(k)
    local s=ok and custom[k] or backup[k]
    if not s then return end
    s:Stop()
    s.Volume=ok and v or v*.32
    s.PlaybackSpeed=pitch
    s:Play()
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
function Fx.state(s,list)
    if prevMode and s.mode=="dock" and prevMode~="dock" then
        dockAt=os.clock()
        cue("Dock",.38,1,2)
    end
    prevMode=s.mode
    for _,e in ipairs(list) do
        if not e.ship and s.mode=="space" and (e.pos-s.pos).Magnitude<850 then alarm=os.clock()+4 break end
    end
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
    wash.BackgroundColor3=Color3.fromRGB(125,194,225)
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
            -- No bright flash at the cut: a soft tint and radial motion sell
            -- distance while preserving contrast in the cockpit.
            wash.BackgroundTransparency=1-.18*power^4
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
