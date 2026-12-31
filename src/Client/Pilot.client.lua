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
-- IsKeyDown also includes keys being typed/consumed by Roblox chat. A held
-- key must return to UP before it can become a flight axis or firing input.
local flightKeys={[key.W]=true,[key.S]=true,[key.A]=true,[key.D]=true,[key.Left]=true,[key.Right]=true,
    [key.Up]=true,[key.Down]=true,[key.X]=true,[key.LeftShift]=true,[key.B]=true}
local suppressedKeys={}
local function suppressHeld()
    for k in pairs(flightKeys) do suppressedKeys[k]=Input:IsKeyDown(k) and true or nil end
end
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
local touchOnly=Input.TouchEnabled==true and not Input.KeyboardEnabled
local touchAim,touchBrakeUntil=nil,0
local function send(cmd,arg)
    if cmd~="input" then touchBrakeUntil=0 end
    remote:FireServer(cmd,arg)
end
local toggleSteering,touchStop
-- Only the server-granted walking phase may drive an avatar. The normal
-- Roblox camera is independent of its default movement controller.
local nativeControls,nativeDisabled,nativeLoading
local function walkState(state)
    return A.settlement and A.settlement.walk==true and state and state.mode=="walk"
        and state.station and state.station.walk or nil
end
local function nativeWalk(enabled)
    if enabled and not nativeControls and not nativeLoading then
        nativeLoading=true
        task.spawn(function()
            local ok,result=pcall(function()
                local scripts=player:WaitForChild("PlayerScripts",10)
                local module=scripts and scripts:WaitForChild("PlayerModule",10)
                return module and require(module):GetControls()
            end)
            if ok then nativeControls=result end
            -- Do not spawn a new loader on each frame after a missing module.
        end)
    end
    if nativeControls and enabled~=nativeDisabled then
        if enabled then nativeControls:Disable() else nativeControls:Enable() end
        nativeDisabled=enabled
    end
    return nativeDisabled==true
end
local function walkHumanoid(state)
    local q=walkState(state)
    if not q or q.phase~="active" or q.active~=true then return end
    local character=player.Character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local body=character and character:FindFirstChild("HumanoidRootPart")
    if character and character.Parent and body and body.Parent==character
        and humanoid and humanoid.Parent==character and humanoid.Health>0 then return humanoid end
end
local function walkAxes(cam,fwd,side)
    local look=cam.CFrame.LookVector
    local x,z=look.X,look.Z
    local length=math.sqrt(x*x+z*z)
    if length<.001 then
        local right=cam.CFrame.RightVector
        x,z=right.Z,-right.X
        length=math.sqrt(x*x+z*z)
    end
    if length<.001 then return {0,0} end
    x,z=x/length,z/length
    local a,b=x*fwd-z*side,z*fwd+x*side
    local magnitude=math.max(1,math.sqrt(a*a+b*b))
    return {a/magnitude,b/magnitude}
end
local priorCameraMode
local function restoreWalkCamera()
    if not priorCameraMode then return end
    local prior=priorCameraMode;priorCameraMode=nil
    -- Restore max before min so the previous valid range cannot be clamped.
    player.CameraMaxZoomDistance=prior.max
    player.CameraMinZoomDistance=prior.min
    player.CameraMode=prior.mode
end
local function stationCamera(cam,humanoid)
    if not humanoid then
        restoreWalkCamera()
        cam.CameraType=Enum.CameraType.Scriptable
        return false
    end
    if not priorCameraMode then
        priorCameraMode={mode=player.CameraMode,min=player.CameraMinZoomDistance,max=player.CameraMaxZoomDistance}
        -- Native Roblox Classic camera handles wheel/pinch zoom continuously.
        -- Do not overwrite camera distance per frame or synthesize wheel input.
        player.CameraMinZoomDistance=.5
        player.CameraMaxZoomDistance=55
    end
    local view=UI.stationWalkView()
    if view and typeof(view.eye)=="Vector3" and typeof(view.target)=="Vector3" then
        if cam.CameraType==Enum.CameraType.Custom and cam.CameraSubject==humanoid then
            -- Review is stationary: keep the actual native camera frame so a
            -- return from any room view does not swing to the hangar entrance.
            priorCameraMode.walkFrame=cam.CFrame
            priorCameraMode.walkFocus=cam.Focus
            priorCameraMode.humanoid=humanoid
        end
        if player.CameraMode~=Enum.CameraMode.Classic then player.CameraMode=Enum.CameraMode.Classic end
        cam.CameraType=Enum.CameraType.Scriptable
        cam.CFrame=CFrame.lookAt(view.eye,view.target)
        cam.Focus=CFrame.new(view.target)
        cam.FieldOfView=70
        Input.MouseBehavior=Enum.MouseBehavior.Default
        Input.MouseIconEnabled=true
        return false
    end
    if player.CameraMode~=Enum.CameraMode.Classic then player.CameraMode=Enum.CameraMode.Classic end
    if cam.CameraType~=Enum.CameraType.Custom or cam.CameraSubject~=humanoid then
        if priorCameraMode.humanoid==humanoid and priorCameraMode.walkFrame then
            cam.CFrame=priorCameraMode.walkFrame
            if priorCameraMode.walkFocus then cam.Focus=priorCameraMode.walkFocus end
            priorCameraMode.walkFrame=nil;priorCameraMode.walkFocus=nil
        else
            local head=humanoid.Parent and humanoid.Parent:FindFirstChild("Head")
            local info=walkState(snap)
            -- The server owns the geometry. R2 can provide an aisle-facing
            -- point; R1/legacy snapshots retain their earlier fallback.
            local look=info and typeof(info.entryLook)=="Vector3" and info.entryLook
                or info and info.center and info.center+Vector3.new(-10,5,12)
            if head and look and (look-head.Position).Magnitude>.01 then cam.CFrame=CFrame.lookAt(head.Position,look) end
        end
        priorCameraMode.humanoid=humanoid
        cam.CameraSubject=humanoid
        cam.CameraType=Enum.CameraType.Custom
        cam.FieldOfView=70
    end
    return true
end
local walkMoving=false
local function stopWalk()
    if walkMoving then send("stationWalkInput",{0,0,false}) end
    walkMoving=false
end
UI.build(send,function() toggleSteering() end,touchOnly and function() touchStop() end or nil)
UI.roomLighting=require(script.Parent:WaitForChild("StationRoomLighting")).new()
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
    stopWalk()
    controlsActive=false
    if helm then UI.steering(false) end
    helm=false
    firing,drag=false,false
    touchAim,touchBrakeUntil=nil,0
    mx,my=0,0
    Input.MouseBehavior=Enum.MouseBehavior.Default
    Input.MouseIconEnabled=true
    if mode=="space" or mode=="surface" then send("input",{}) end
end
local chatBar=Chat:FindFirstChildOfClass("ChatInputBarConfiguration")
local function blocked()
    return unfocused or Gui.MenuIsOpen or Input:GetFocusedTextBox() or (chatBar and chatBar.IsFocused)
end
UI.activityFresh=function() return snap~=nil and not queued and os.clock()-receivedAt<=1 and not blocked() end
UI.activityModal=function(open) if open then suppressHeld();release() end end
UI.activityBrake=function()
    if not UI.activityFresh() or UI.isMap() or mode~="space" then return end
    release();touchBrakeUntil=os.clock()+.9
end
touchStop=function()
    if not touchOnly or blocked() or queued or UI.isMap() or (mode~="space" and mode~="surface") then return end
    release()
    -- Use the ordinary server brake axes, bounded and canceled by a new
    -- command/focus change. No new movement command or client position.
    touchBrakeUntil=os.clock()+.9
end
toggleSteering=function()
    if touchOnly then return end
    if helm then release() return end
    if blocked() or UI.isMap() or (mode~="space" and mode~="surface") then return end
    helm,drag=true,false
    mx,my=0,0
    UI.steering(true)
end
local function releaseFocus()
    suppressHeld()
    release()
end
Input.WindowFocusReleased:Connect(function() unfocused=true releaseFocus() end)
Input.WindowFocused:Connect(function() unfocused=false end)
Input.TextBoxFocused:Connect(releaseFocus)
Gui.MenuOpened:Connect(releaseFocus)
if chatBar then
    chatBar:GetPropertyChangedSignal("IsFocused"):Connect(function() if chatBar.IsFocused then releaseFocus() end end)
end
Input.InputBegan:Connect(function(input,used)
    local k=input.KeyCode
    local focus=blocked()
    if flightKeys[k] and (used or focus) then suppressedKeys[k]=true end
    if queued or not snap then return end
    -- Escape also closes the full-screen menu if Roblox has consumed it
    -- for its own menu; never consume a focused chat/textbox's Escape.
    if k==key.Escape and UI.isActivity() and not unfocused and not Input:GetFocusedTextBox()
        and not (chatBar and chatBar.IsFocused) then release();UI.closeActivity();return end
    if k==key.Escape and UI.isUpgradeGraph() and not unfocused and not Input:GetFocusedTextBox()
        and not (chatBar and chatBar.IsFocused) then release() UI.closeUpgradeGraph() return end
    if focus then return end
    if used and k~=key.Tab then return end
    if UI.isActivity() then
        if k==key.U then UI.closeActivity() end
        return
    elseif k==key.U and not UI.isMap() and not UI.isUpgradeGraph() then release();UI.toggleActivity();return end
    if k==key.T and (snap.mode=="walk" or snap.mode=="dock") then
        stopWalk();UI.workshopTree();return
    end
    if UI.isUpgradeGraph() then
        if k==key.K then UI.closeUpgradeGraph() end
        return
    end
    if snap.mode=="walk" then
        if k==key.F then UI.exitStationWalk()
        elseif k==key.Tab then stopWalk() UI.toggleStationWalkView() end
        return
    end
    if k==key.K then release() UI.ward() return end
    if UI.isMap() and snap.mode=="dock" then return end
    if k==key.J and not UI.isMap() then release() UI.expedition() return end
    if snap.mode=="dock" then
        if k==key.Return or k==key.KeypadEnter then UI.launch()
        elseif k==key.F then UI.enterStationWalk() end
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
    elseif k==key.F then
        local q=snap.station and snap.station.walk
        if q and q.canEnter and mode=="space" then release();UI.enterStationWalk()
        else send("use") end
    elseif k==key.P and snap.pvp then send("pvp")
    elseif k==key.Tab or k==key.Z then send("target")
    elseif k==key.T then send("track")
    elseif k==key.R and (snap.ammo or 0)>0 then send("rocket")
    elseif touchOnly and input.UserInputType==Enum.UserInputType.Touch then
        -- Game-processed GUI/chat touches are rejected above. One finger
        -- on the scene can rotate the ship; another cannot steal that drag.
        if not touchAim then touchAim=input end
    elseif input.UserInputType==Enum.UserInputType.MouseButton2 and not helm then
        drag=true
        Input.MouseBehavior=Enum.MouseBehavior.LockCurrentPosition
    elseif input.UserInputType==Enum.UserInputType.MouseButton1 then firing=true end
end)
Input.InputEnded:Connect(function(input)
    if input==touchAim then touchAim=nil end
    if flightKeys[input.KeyCode] then suppressedKeys[input.KeyCode]=nil end
    if input.UserInputType==Enum.UserInputType.MouseButton1 then firing=false end
    if input.UserInputType==Enum.UserInputType.MouseButton2 and drag then
        drag=false
        mx,my=0,0
        Input.MouseBehavior=Enum.MouseBehavior.Default
    end
end)
Input.InputChanged:Connect(function(input)
    if input==touchAim or (drag or helm) and input.UserInputType==Enum.UserInputType.MouseMovement then
        mx+=input.Delta.X
        my-=input.Delta.Y
    end
end)
local function held(k)
    if not Input:IsKeyDown(k) then suppressedKeys[k]=nil return 0 end
    return suppressedKeys[k] and 0 or 1
end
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
local function vessel(id,hostile,courier,caravan,variant,fit,raidEvent,service,convoy)
    local model,damage
    if raidEvent then model=RaidDetail.cruiser(workspace,CFrame.identity)
    elseif service then model=Civil.place("Courier",workspace,CFrame.identity,.75,nil,"service")
    elseif courier then model=Civil.place(caravan and "Caravan" or "Courier",workspace,CFrame.identity,caravan and 1.1 or 1.35)
    else model,damage=M.ship(workspace,id,hostile,fittings(fit,id),variant) end
    if convoy then
        -- Keep the actual existing hull and envelope. A few original matte
        -- hull panels receive a muted service colour, not an extra glow.
        model.Name=convoy=="escort" and "RentalEscort" or "RentalFreight"
        local color=convoy=="escort" and Color3.fromRGB(100,164,179) or Color3.fromRGB(182,164,119)
        for _,mark in ipairs(damage and damage.marks or {}) do mark.part.Color=color;mark.color=color end
        damage=nil -- no damage / vapor on a visual-only neutral contact
    end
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
        local target=1-.92*alpha*weight
        local outline=target
        if target<1 then
            -- Player position snapshots arrive at 10 Hz; a fast approach can
            -- otherwise step the red outline by several opacity points. Smooth
            -- only this presentation over ~90ms, preserving the current body
            -- fade and the hard zero-outline boundary at 2050m.
            local blend=1-math.exp(-math.clamp(dt,0,.2)/.09)
            outline=obj.outline+(target-obj.outline)*blend
            outline=math.max(outline,1-.92*alpha)
            if math.abs(outline-target)<.001 then outline=target end
        end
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
        local convoy=convoyRole(e)
        if (e.freight or e.rental or e.escort) and not convoy then continue end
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
        local fit=convoy and 0 or e.fit
        -- Variant is separate from network id, which belongs to a patrol slot.
        local variant=not e.ship and (e.variant or ((e.id==1 or e.id==2) and 1 or e.id==3 and 2 or e.id==4 and 3 or 4)) or nil
        if not obj or obj.id~=id or obj.fit~=fit or obj.variant~=variant or obj.raidEvent~=raidEvent or obj.convoy~=convoy then
            if obj then obj.model:Destroy() end
            obj=vessel(id,not convoy and not e.ship,e.courier,e.id=="cargo2",variant,fit,raidEvent,e.service==true,convoy)
            obj.fit,obj.variant,obj.raidEvent,obj.convoy=fit,variant,raidEvent,convoy
        end
        if obj.bossLights then obj.bossPhase=e.bossPhase end
        if not convoy then M.damage(obj.damage,e.hp,contactMaximum(e)) end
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
    if state.mode=="walk" then
        if mode~="walk" then
            Scene.walkLighting(true)
            release()
            if previewShip then previewShip:Destroy() previewShip=nil end
            previewId,previewFit=nil,nil
            if ship then ship.Parent=nil end
            sync({})
            Fx.scan(ship,nil)
            pose=nil
        end
        mode,systemId="walk",state.p.system
        Scene.ward(state.p,mode,state.now,state.pos,state.station)
        Scene.raid(state.p,mode,state.raid)
        UI.update(state)
        return
    end
    if mode=="walk" then
        -- Restore the calibrated interior baseline before Scene restores orbital values.
        UI.roomLighting:leave()
        Scene.walkLighting(false)
        stopWalk()
        nativeWalk(false)
        restoreWalkCamera()
    end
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

local elapsed,helmBlend,walkElapsed=0,0,0
Run:BindToRenderStep("PerigeeCamera",Enum.RenderPriority.Camera.Value+5,function(dt)
    local cam=workspace.CurrentCamera
    if not cam then return end
    if queued and os.clock()>=cut then
        local packet=queued
        queued=nil
        apply(table.unpack(packet))
    end
    if mode=="walk" then
        local controlReady=nativeWalk(true)
        local humanoid=walkHumanoid(snap)
        local avatarCamera=stationCamera(cam,humanoid)
        do
            local body=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            UI.roomLighting:update(walkState(snap),body and body.Position,UI.stationWalkView(),os.clock())
        end
        local age=os.clock()-receivedAt
        local focus=blocked()
        if focus then suppressHeld() end
        local active=controlReady and avatarCamera and not focus and not UI.isUpgradeGraph() and not UI.isActivity() and age<=1 and not queued
        walkElapsed+=dt
        if not active then
            stopWalk()
        elseif walkElapsed>=1/20 then
            walkElapsed=0
            local axes=walkAxes(cam,held(key.W)-held(key.S),held(key.D)-held(key.A))
            axes[3]=held(key.LeftShift)>0 and (axes[1]~=0 or axes[2]~=0)
            send("stationWalkInput",axes)
            walkMoving=axes[1]~=0 or axes[2]~=0
        end
        -- Continue the existing mix envelope, without fly-camera/ship logic.
        Fx.frame(cam,snap,dt,false,false)
        Scene.nebula(systemId,mode,cam.CFrame.Position,dt,false)
        UI.render(cam,{})
        return
    end
    walkElapsed=0
    cam.CameraType=Enum.CameraType.Scriptable
    if not snap or not ship then UI.render(cam,contacts) return end
    local focus=blocked()
    if focus then suppressHeld() end
    local active=not queued and (mode=="space" or mode=="surface") and not UI.isMap() and not focus
    -- A HUD button can open a panel without an InputBegan release.
    -- Cancel previously sent keyboard input as soon as the panel blocks flight.
    if not active and (controlsActive or drag or helm or firing or touchAim or touchBrakeUntil>0) then release() end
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
                held(key.X)>0 or os.clock()<touchBrakeUntil,held(key.LeftShift)>0,firing or held(key.B)>0,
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
