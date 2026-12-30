local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Starter=game:GetService("StarterGui")
local Gui=game:GetService("GuiService")
local Chat=game:GetService("TextChatService")
local root=game.ReplicatedStorage:WaitForChild("Perigee")
local remote=root:WaitForChild("Link")
local A=require(root:WaitForChild("Atlas"))
local M=require(script.Parent:WaitForChild("Models"))
local Civil=require(script.Parent:WaitForChild("Civil"))
local RaidDetail=require(script.Parent:WaitForChild("RaidDetail"))
local Scene=require(script.Parent:WaitForChild("Scene"))
local UI=require(script.Parent:WaitForChild("UI"))
local player=Players.LocalPlayer
local Fx=require(script.Parent:WaitForChild("Fx"))
local levelKey
local previewShip,previewId,previewFit
local key=Enum.KeyCode
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local snap,ship,shipId,mode,pose,systemId
local shipDamage,shipMax
local contacts,others={},{}
local queued,cut
local drag,firing=false,false
local helm,unfocused=false,false
local controlsActive=false
local receivedAt=0
local mx,my=0,0
local function send(cmd,arg) remote:FireServer(cmd,arg) end
local toggleSteering
UI.build(send,function() toggleSteering() end)
Scene.build()
task.spawn(function()
    for _=1,6 do
        if pcall(function()
            Starter:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList,false)
            Starter:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack,false)
            Starter:SetCoreGuiEnabled(Enum.CoreGuiType.Health,false)
        end) then break end
        task.wait(.5)
    end
end)

local function release()
    controlsActive=false
    if helm then UI.steering(false) end
    helm=false
    firing,drag=false,false
    mx,my=0,0
    Input.MouseBehavior=Enum.MouseBehavior.Default
    Input.MouseIconEnabled=true
    if mode=="space" or mode=="surface" then send("input",{}) end
end
local chatBar=Chat:FindFirstChildOfClass("ChatInputBarConfiguration")
local function blocked()
    return unfocused or Gui.MenuIsOpen or Input:GetFocusedTextBox() or (chatBar and chatBar.IsFocused)
end
toggleSteering=function()
    if helm then release() return end
    if blocked() or UI.isMap() or (mode~="space" and mode~="surface") then return end
    helm,drag=true,false
    mx,my=0,0
    UI.steering(true)
end
Input.WindowFocusReleased:Connect(function() unfocused=true release() end)
Input.WindowFocused:Connect(function() unfocused=false end)
Input.TextBoxFocused:Connect(release)
Gui.MenuOpened:Connect(release)
if chatBar then
    chatBar:GetPropertyChangedSignal("IsFocused"):Connect(function() if chatBar.IsFocused then release() end end)
end
Input.InputBegan:Connect(function(input,used)
    if queued or not snap or blocked() then return end
    local k=input.KeyCode
    if used and k~=key.Tab then return end
    if k==key.K then release() UI.ward() return end
    if UI.isMap() and snap.mode=="dock" then return end
    if k==key.J and not UI.isMap() then release() UI.expedition() return end
    if snap.mode=="dock" then
        if k==key.Return or k==key.KeypadEnter then UI.launch() end
        return
    end
    if k==key.M then release() UI.toggleMap() return end
    if k==key.L and snap.mode=="space" then release() UI.toggleGuide() return end
    if UI.isMap() or snap.mode=="down" then return end
    if k==key.C then toggleSteering()
    elseif k==key.N then release() UI.pickObject()
    elseif k==key.G then release() UI.go()
    elseif k==key.Q then UI.shareWaypoint()
    elseif k==key.V and snap.mode=="space" then send("power")
    elseif k==key.H then release() send("home")
    elseif k==key.F then send("use")
    elseif k==key.P and snap.pvp then send("pvp")
    elseif k==key.Tab or k==key.Z then send("target")
    elseif k==key.T then send("track")
    elseif k==key.R and (snap.ammo or 0)>0 then send("rocket")
    elseif input.UserInputType==Enum.UserInputType.MouseButton2 and not helm then
        drag=true
        Input.MouseBehavior=Enum.MouseBehavior.LockCurrentPosition
    elseif input.UserInputType==Enum.UserInputType.MouseButton1 then firing=true end
end)
Input.InputEnded:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 then firing=false end
    if input.UserInputType==Enum.UserInputType.MouseButton2 and drag then
        drag=false
        mx,my=0,0
        Input.MouseBehavior=Enum.MouseBehavior.Default
    end
end)
Input.InputChanged:Connect(function(input)
    if (drag or helm) and input.UserInputType==Enum.UserInputType.MouseMovement then
        mx+=input.Delta.X
        my-=input.Delta.Y
    end
end)
local function held(k) return Input:IsKeyDown(k) and 1 or 0 end
local function fittings(key,id)
    local n=key or 0
    local l={hold=n%10,hp=math.floor(n/10)%10,speed=math.floor(n/100)%10,
        shield=math.floor(n/1000)%10,gun=math.floor(n/10000)%10}
    if n>=100000 then
        if id==3 then l.scanner=1 elseif id==4 then l.hold=4 elseif id==5 then l.hp=4 end
    end
    l.rare=math.floor(n/100000)==2
    return l
end
-- A second local model is confined to the dock display. The authoritative
-- ship, appearance stamp, input and replicated profile never become a preview.
local function displayedShip()
    local id,fit
    if mode=="dock" then id,fit=UI.shipyardPreview() end
    if id~=previewId or fit~=previewFit then
        if previewShip then previewShip:Destroy() end
        previewShip=id and M.ship(workspace,id,false,fittings(fit,id)) or nil
        if previewShip then previewShip.Name="ShipyardPreview" end
        previewId,previewFit=id,fit
    end
    local parent=not previewShip and mode~="down" and workspace or nil
    if ship.Parent~=parent then ship.Parent=parent end
    return previewShip or ship
end
-- The existing red hostile outline never changes; this extra in-world
-- silhouette cue reflects the authoritative elite phase without flashing.
local bossVisual={
    shield={color=Color3.fromRGB(119,193,241),opacity=.14},
    weak={color=Color3.fromRGB(232,181,101),opacity=.64},
    recover={color=Color3.fromRGB(178,144,230),opacity=.38},
}
local function vessel(id,hostile,courier,caravan,variant,fit,raidEvent,service)
    local model,damage
    if raidEvent then model=RaidDetail.cruiser(workspace,CFrame.identity)
    elseif service then model=Civil.place("Courier",workspace,CFrame.identity,.75)
    elseif courier then model=Civil.place(caravan and "Caravan" or "Courier",workspace,CFrame.identity,caravan and 1.1 or 1.35)
    else model,damage=M.ship(workspace,id,hostile,fittings(fit,id),variant) end
    local obj={model=model,id=id,parts={},lights={},trails={},fade=0,damage=damage}
    if hostile and variant==5 and not raidEvent then obj.bossLights={} end
    for _,v in ipairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.LocalTransparencyModifier=1
            table.insert(obj.parts,v)
            if obj.bossLights and v.Name=="BossPhase" then table.insert(obj.bossLights,v) end
        elseif v:IsA("ImageLabel") then
            obj.lights[v]=v.ImageTransparency
            v.ImageTransparency=1
        elseif v:IsA("Trail") then
            table.insert(obj.trails,v)
            v.Enabled=false
        end
    end
    if hostile then
        local glow=Instance.new("Highlight")
        glow.DepthMode=Enum.HighlightDepthMode.Occluded
        glow.FillTransparency=1
        glow.OutlineColor=Color3.fromRGB(255,60,74)
        glow.OutlineTransparency=1
        glow.Adornee=model
        glow.Parent=model
        obj.glow=glow
        obj.outline=1
    end
    return obj
end
local visibilityFar=2850
local function visibility(obj,dt,distance)
    obj.fade=math.min(1,obj.fade+dt*1.6)
    distance=distance or (obj.pose.Position-snap.pos).Magnitude
    local alpha=math.clamp((visibilityFar-distance)/1050,0,1)*obj.fade
    alpha=alpha*alpha*(3-2*alpha)
    if obj.glow then
        -- Distant outlines emerge gradually, never through an occluding object.
        -- The body still uses its existing visibility envelope and spawn fade.
        local p=math.clamp((2050-distance)/1700,0,1)
        local weight=.55*p+.45*p*p*(3-2*p)
        local outline=1-.92*alpha*weight
        if obj.outline~=outline then
            obj.glow.OutlineTransparency=outline
            obj.outline=outline
        end
    end
    if obj.bossLights then
        if alpha==0 then
            -- Do not write phase adornments while completely faded out.
            obj.bossStyle=nil
            obj.bossSettled=nil
        else
            local style=bossVisual[obj.bossPhase] or bossVisual.shield
            local returning=obj.bossStyle==nil
            if returning or obj.bossStyle~=style or not obj.bossSettled then
                local blend=1-math.exp(-math.clamp(dt,0,.2)*5)
                local settled=true
                for _,p in ipairs(obj.bossLights) do
                    local col,opacity=p.Color,p.Transparency
                    local difference=math.max(math.abs(col.R-style.color.R),math.abs(col.G-style.color.G),math.abs(col.B-style.color.B))
                    local nextCol,nextOpacity
                    if returning or (difference<=1/255 and math.abs(opacity-style.opacity)<=.001) then
                        -- Reappearing: establish the current authoritative phase
                        -- before the parts' local transparency is opened below.
                        nextCol,nextOpacity=style.color,style.opacity
                    else
                        settled=false
                        nextCol=col:Lerp(style.color,blend)
                        nextOpacity=opacity+(style.opacity-opacity)*blend
                    end
                    if nextCol~=col then p.Color=nextCol end
                    if nextOpacity~=opacity then p.Transparency=nextOpacity end
                end
                obj.bossStyle=style
                obj.bossSettled=settled
            end
        end
    end
    -- Do not let vapour reveal a distant/fully faded hostile model.
    M.damageVisible(obj.damage,alpha>.8 and distance<1050)
    if obj.alpha==alpha then return end
    obj.alpha=alpha
    for _,v in ipairs(obj.parts) do v.LocalTransparencyModifier=1-alpha end
    for v,base in pairs(obj.lights) do v.ImageTransparency=1-(1-base)*alpha end
    for _,trail in ipairs(obj.trails) do trail.Enabled=alpha>.8 end
end
local hullStep
for _,module in ipairs(A.modules) do if module.key=="hp" then hullStep=module.step break end end
local function contactMaximum(e)
    if e.courier then return end
    if not e.ship then local spec=A.enemies[e.id] return spec and spec.hp end
    local hull=A.ships[e.ship]
    if not hull or type(e.fit)~="number" or not hullStep then return end
    -- Network loadout includes the capped HP module level in its tens digit;
    -- rare fitting bonuses affect armor/shield, not structural HP.
    return hull.hp+math.min(math.floor(e.fit/10)%10,hull.caps.hp)*hullStep
end
local function sync(list)
    local current={}
    for _,e in ipairs(list) do
        if e.id=="p"..player.UserId or (e.mode or "space")~=mode or (e.pos-snap.pos).Magnitude>3200 then continue end
        local raidEvent
        if e.raid then
            -- Use the ordinary authorised contact fade and interpolation, not
            -- an extra always-visible NPC model at the broadcast coordinates.
            local cfg=A.raid
            local raid=snap.raid
            local npc=raid and raid.npc
            if not (cfg and cfg.enabled and mode=="space" and snap.p.system==cfg.system and npc and npc.active==true
                and npc.id==e.id and type(raid.eventId)=="string" and #raid.eventId>0) then continue end
            raidEvent=raid.eventId
        end
        local obj=others[e.id]
        local id=e.ship or e.hull or 2
        -- Variant is separate from network id, which belongs to a patrol slot.
        local variant=not e.ship and (e.variant or ((e.id==1 or e.id==2) and 1 or e.id==3 and 2 or e.id==4 and 3 or 4)) or nil
        if not obj or obj.id~=id or obj.fit~=e.fit or obj.variant~=variant or obj.raidEvent~=raidEvent then
            if obj then obj.model:Destroy() end
            obj=vessel(id,not e.ship,e.courier,e.id=="cargo2",variant,e.fit,raidEvent,e.service==true)
            obj.fit,obj.variant,obj.raidEvent=e.fit,variant,raidEvent
        end
        if obj.bossLights then obj.bossPhase=e.bossPhase end
        M.damage(obj.damage,e.hp,contactMaximum(e))
        obj.goal=CFrame.lookAt(e.pos,e.pos+e.dir)
        obj.pose=obj.pose or obj.goal
        current[e.id]=obj
    end
    for id,obj in pairs(others) do if not current[id] then obj.model:Destroy() end end
    others=current
end

local function apply(state,list,effects)
    snap,contacts=state,list
    receivedAt=os.clock()
    Fx.state(state,list,effects)
    local stamp=snap.fit or 0
    if shipId~=snap.p.ship or levelKey~=stamp then
        levelKey=stamp
        if ship then ship:Destroy() end
        shipId=snap.p.ship
        ship,shipDamage=M.ship(workspace,shipId,false,fittings(stamp,shipId))
        shipMax=A.stats(snap.p).hp
        if snap.mode=="down" then ship.Parent=nil end
    end
    if mode~=snap.mode or systemId~=snap.p.system then
        -- A down snapshot retains the surface coordinates until recovery.
        -- Keep that same landscape; a real return or system cut clears it.
        local keepSurface=snap.mode=="down" and mode=="surface" and systemId==snap.p.system
        sync({})
        mode=snap.mode
        systemId=snap.p.system
        pose=nil
        release()
        Scene.setLocation(systemId,mode=="surface" or keepSurface)
        ship.Parent=mode~="down" and workspace or nil
        print("[Perigee] Client mode",mode,systemId)
    end
    if mode=="surface" and systemId=="rune" then Scene.signals(snap.p.beacons,snap.scan) end
    M.damage(shipDamage,snap.hp,shipMax)
    M.damageVisible(shipDamage,mode=="space" or mode=="surface")
    sync(mode=="dock" and {} or contacts)
    Scene.ward(snap.p,mode,snap.now,snap.pos,snap.station)
    Scene.raid(snap.p,mode,snap.raid)
    Scene.effects(effects,snap.pos)
    UI.update(snap)
end
remote.OnClientEvent:Connect(function(state,list,effects)
    if systemId and state.p.system~=systemId then
        if not queued then
            release()
            Fx.jump()
            cut=os.clock()+.85
        end
        queued={state,list,effects}
        return
    end
    queued=nil
    apply(state,list,effects)
end)

-- Only show the local, authoritative scan already present in the snapshot.
-- Completed scans (possibly awaiting confirmation) no longer need a sweep.
local function scanProgress(state,own,transition,age)
    if not own or transition or age>1 then return end
    local progress
    if state.mode=="space" then
        progress=state.research or state.archiveProgress
            or (state.rareStage=="scan" and state.rareProgress)
    elseif state.mode=="surface" then
        progress=state.scan
    end
    if type(progress)=="number" and progress>=0 and progress<1 then return progress end
end

local elapsed,helmBlend=0,0
Run:BindToRenderStep("PerigeeCamera",Enum.RenderPriority.Camera.Value+5,function(dt)
    local cam=workspace.CurrentCamera
    if not cam then return end
    if queued and os.clock()>=cut then
        local packet=queued
        queued=nil
        apply(table.unpack(packet))
    end
    cam.CameraType=Enum.CameraType.Scriptable
    if not snap or not ship then UI.render(cam,contacts) return end
    local active=not queued and (mode=="space" or mode=="surface") and not UI.isMap() and not blocked()
    -- A HUD button can open a panel without an InputBegan release.
    -- Cancel previously sent keyboard input as soon as the panel blocks flight.
    if not active and (controlsActive or drag or helm or firing) then release() end
    controlsActive=active
    if helm then
        Input.MouseBehavior=Enum.MouseBehavior.LockCenter
        Input.MouseIconEnabled=false
    end
    elapsed+=dt
    if elapsed>=1/20 then
        -- Mouse displacement scales with the actual accumulation window.
        -- Keep the nominal 50 ms sensitivity at all render frame rates;
        -- packet cadence and the keyboard's held axes are unchanged.
        local mouseScale=(1/20)/elapsed
        elapsed=0
        if active then
            send("input",{
                held(key.W)-held(key.S),
                held(key.D)-held(key.A)+held(key.Right)-held(key.Left)+mx/24*mouseScale,
                held(key.Up)-held(key.Down)+my/24*mouseScale,
                0, -- Reserved for older clients.
                held(key.X)>0,held(key.LeftShift)>0,firing or held(key.B)>0,
            })
        end
        mx,my=0,0
    end
    local blend=1-math.exp(-dt*15)
    local turnBlend=1-math.exp(-dt*6)
    for _,obj in pairs(others) do
        local center=obj.pose.Position:Lerp(obj.goal.Position,blend)
        obj.pose=C(center)*obj.pose.Rotation:Lerp(obj.goal.Rotation,turnBlend)
        local distance=(obj.pose.Position-snap.pos).Magnitude
        -- Keep interpolating the authoritative pose while the model is fully
        -- faded out. Restore its current pose BEFORE rendering the first visible frame.
        if distance<visibilityFar then obj.model:PivotTo(obj.pose) end
        visibility(obj,dt,distance)
    end
    local warp=Fx.frame(cam,snap,dt,active and held(key.W)>0,held(key.LeftShift)>0)
    if mode=="dock" then
        local t=os.clock()
        pose=C(0,math.sin(t*1.1)*.27,0)*R(0,math.sin(t*.25)*.21,0)
        cam.FieldOfView=43
        cam.CFrame=CFrame.lookAt(V(-18,8.5,-19),V(6,0,-5))
    else
        local predicted=snap.pos+snap.vel*math.min(.115,os.clock()-receivedAt)
        local goal=CFrame.lookAt(predicted,predicted+snap.dir)*R(0,0,snap.bank)
        pose=pose and pose:Lerp(goal,blend) or goal
        local axes=CFrame.lookAt(pose.Position,pose.Position+pose.LookVector)
        helmBlend+=((helm and 1 or 0)-helmBlend)*(1-math.exp(-dt*8))
        local pos=axes:PointToWorldSpace(V(0,7-2*helmBlend,24-3*helmBlend))
        cam.CFrame=CFrame.lookAt(pos,axes:PointToWorldSpace(V(0,0,-165)))
        local travel=snap.mode=="space" and math.clamp((snap.speed-340)/600,0,1) or 0
        local fov=64+warp*24+math.min(10,snap.speed*.03)+travel*5
        cam.FieldOfView+=(fov-cam.FieldOfView)*blend
    end
    cam.CFrame*=CFrame.new(0,0,3*warp)*CFrame.Angles(0,0,.027*warp)
    local visibleShip=displayedShip()
    visibleShip:PivotTo(pose)
    Fx.scan(ship,scanProgress(snap,visibleShip==ship,queued~=nil,os.clock()-receivedAt))
    Scene.nebula(systemId,mode,cam.CFrame.Position,dt,queued~=nil)
    cam.Focus=pose
    UI.render(cam,contacts)
end)
print("[Perigee] Client online")
