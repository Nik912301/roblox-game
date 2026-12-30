local Detail=require(script.Parent:WaitForChild("Detail"))
local M={}
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local rgb=Color3.fromRGB
local neon=Enum.Material.Neon
local black=rgb(15,24,41)
local steel=rgb(59,76,105)
local pearl=rgb(202,225,230)
local amber=rgb(255,154,54)
local frost=rgb(84,237,255)
local red=rgb(255,59,76)

function M.part(parent,cf,size,color,material,shape)
    local obj=Instance.new(shape=="wedge" and "WedgePart" or "Part")
    obj.Anchored=true
    obj.CanCollide=false
    obj.CanTouch=false
    obj.CanQuery=false
    obj.CastShadow=false
    obj.Material=material or Enum.Material.Metal
    obj.Color=color
    obj.Size=size
    obj.CFrame=cf
    if shape=="ball" then obj.Shape=Enum.PartType.Ball end
    if shape=="cylinder" then obj.Shape=Enum.PartType.Cylinder end
    obj.Parent=parent
    return obj
end
local part=M.part

function M.ball(parent,pos,d,col,material)
    return part(parent,C(pos),V(d,d,d),col,material,"ball")
end

function M.glow(obj,size,color,opacity,texture)
    local board=Instance.new("BillboardGui")
    board.Size=UDim2.fromScale(size,size)
    board.LightInfluence=0
    board.Parent=obj
    local pic=Instance.new("ImageLabel")
    pic.BackgroundTransparency=1
    pic.Size=UDim2.fromScale(1,1)
    pic.Image=texture or "rbxasset://textures/glow.png"
    pic.ImageColor3=color
    pic.ImageTransparency=opacity
    pic.Parent=board
    return pic
end

function M.ring(parent,origin,radius,width,height,count,col,mat,opacity)
    local length=2*radius*math.tan(math.pi/count)
    for i=1,count do
        local c=origin*R(0,i*math.pi*2/count,0)*C(0,0,radius)
        local panel=part(parent,c,V(length*1.01,height,width),col,mat)
        panel.Transparency=opacity or 0
    end
end

-- Damage visuals are a caller-owned state, independent of physical geometry.
-- Only a few base hull faces change, never lights, glass, fittings or boss cues.
local soot=rgb(52,46,43)
local function ventState(state)
    if not state then return end
    local enabled=state.stage==2 and state.visible==true
    if state.vent.Enabled~=enabled then
        state.vent.Enabled=enabled
        if not enabled then state.vent:Clear() end
    end
end
function M.damage(state,hp,maximum)
    if not state or type(hp)~="number" or type(maximum)~="number" or maximum<=0 then return end
    local ratio=math.clamp(hp/maximum,0,1)
    local stage=ratio<=.35 and 2 or ratio<=.65 and 1 or 0
    if state.stage~=stage then
        state.stage=stage
        local wear=stage==2 and .54 or stage==1 and .25 or 0
        for _,mark in ipairs(state.marks) do mark.part.Color=wear==0 and mark.color or mark.color:Lerp(soot,wear) end
        ventState(state)
    end
end
function M.damageVisible(state,visible)
    if not state or state.visible==visible then return end
    state.visible=visible
    ventState(state)
end

function M.ship(parent,id,enemy,levels,variant)
    local model=Instance.new("Model")
    model.Name=enemy and "Ash" or "Vessel"
    local light=enemy and red or frost
    local hostileColors={rgb(109,42,55),rgb(92,43,86),rgb(103,64,39),rgb(39,44,55)}
    local hostileTrim={rgb(255,115,46),rgb(211,110,255),rgb(255,191,71),rgb(161,99,113)}
    local body=enemy and (hostileColors[variant] or hostileColors[1]) or ({pearl,rgb(253,139,61),rgb(77,182,193),rgb(204,157,94),steel})[id]
    local trim=enemy and (hostileTrim[variant] or hostileTrim[1]) or (id==2 and frost or amber)
    local span=({6.4,5.6,7.7,6,7.1})[id]
    local length=id==2 and 2 or 0
    -- Civil player silhouettes only; hostile variants retain their original meshes.
    local starter=not enemy and id==1
    local survey=not enemy and id==3
    local cargo=not enemy and id==4
    local racer=not enemy and id==2
    local heavy=not enemy and id==5
    local damage={stage=0,visible=false,marks={}}
    local function hull(cf,size,color,shape,mat)
        return part(model,cf,size,color,mat,shape)
    end
    local function scar(p)
        table.insert(damage.marks,{part=p,color=p.Color})
        return p
    end
    hull(C(0,0,.8),V(3.2,1.8,9),black)
    scar(hull(C(0,.35,-3-length/2),V(racer and 2.35 or 3,1.85,9+length),body,"wedge",heavy and Enum.Material.DiamondPlate or nil))
    hull(C(0,-.39,-3-length/2)*R(0,0,math.pi),V(racer and 2.25 or 2.85,.56,9+length),steel,"wedge")
    hull(C(0,1.14,-1.05)*R(-.12,0,0),V(racer and 1.55 or 2.15,starter and 1.10 or (racer and 1.20 or 1.65),5.2),cargo and rgb(45,76,80) or (survey and rgb(41,104,121) or (heavy and rgb(32,56,71) or rgb(23,67,92))),(cargo or heavy) and "block" or "ball",Enum.Material.Glass)
    hull(C(0,1.26,.98),V((starter or racer) and 1.55 or 2.25,(starter or racer) and .65 or 1.1,1.3),starter and body or black,(starter or racer) and "wedge" or nil)
    local stern=hull(C(0,1.3,2.7)*R(0,math.pi,0),V(2.5,1.12,3.8),body,"wedge")
    scar(stern)
    -- A low-rate, neutral vapour leak, not flame/explosion. The existing
    -- built-in smoke texture is already used by the orbital backdrop.
    local nozzle=Instance.new("Attachment")
    nozzle.Name="DamageVent"
    nozzle.Position=V(.65,.50,-.45)
    nozzle.Parent=stern
    local vent=Instance.new("ParticleEmitter")
    vent.Name="HullVapour"
    vent.Texture="rbxasset://textures/particles/smoke_main.dds"
    vent.Enabled=false
    vent.Rate=3
    vent.Lifetime=NumberRange.new(.55,.95)
    vent.Speed=NumberRange.new(2,5)
    vent.SpreadAngle=Vector2.new(16,16)
    vent.EmissionDirection=Enum.NormalId.Top
    vent.LightEmission=0
    vent.Color=ColorSequence.new(rgb(132,145,151),rgb(77,91,100))
    vent.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,.45),NumberSequenceKeypoint.new(1,2.2)})
    vent.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.84),NumberSequenceKeypoint.new(.24,.58),NumberSequenceKeypoint.new(1,1)})
    vent.Parent=nozzle
    damage.vent=vent
    hull(C(0,1.93,.74),V(.9,.08,.23),light,nil,neon)
    for _,side in ipairs({-1,1}) do
        local function at(x,y,z) return C(side*x,y,z) end
        local a=side*(enemy and -.68 or .55)
        local wingLength,wingWidth=span,3.35
        local wingZ=1.4
        if starter or racer then
            -- Preserve the old lateral envelope: solve the rotated rectangle's
            -- X projection, rather than enlarging the client hull around its hitbox.
            local sweep=starter and .22 or .86
            local width=starter and 4.25 or 1.65
            local roll=.075
            local oldHalf=(math.cos(.55)*math.cos(roll)*span+math.cos(.55)*math.sin(roll)*.61+math.sin(.55)*3.35)*.5
            wingLength=(2*oldHalf-math.cos(sweep)*math.sin(roll)*.61-math.sin(sweep)*width)/(math.cos(sweep)*math.cos(roll))
            wingWidth=width
            wingZ=racer and 1.65 or 1.4
            a=side*sweep
        end
        local wingFace=hull(at(span*.68,-.07,wingZ)*R(0,-a,side*.075),V(wingLength,.61,wingWidth),cargo and rgb(97,100,95) or (heavy and rgb(63,77,93) or body),nil,(cargo or heavy) and Enum.Material.DiamondPlate or nil)
        if side==1 then scar(wingFace) end
        hull(at(span*.67,.255,(starter or racer) and (wingZ+.12) or 1.52)*R(0,-a,side*.075),V(wingLength-.2,.09,racer and .39 or .67),survey and rgb(161,208,220) or (heavy and rgb(142,167,182) or trim),survey and "wedge" or nil,survey and Enum.Material.Glass or nil)
        hull(at(span*1.05,.26,enemy and -.9 or 3.2),V(.73,.91,4),steel,"wedge")
        hull(at(span*1.05,.14,enemy and -1 or 3.35),V(.35,.25,3.6),light,nil,neon)
        hull(at(2.35,.04,.55),V(1.48,1.85,9.3),steel)
        hull(at(2.35,.72,-1.05),V(racer and 1.25 or 1.63,(starter or racer) and .9 or 1.34,8.35),body,(cargo or heavy) and "block" or "wedge",(cargo or heavy) and Enum.Material.Metal or nil)
        hull(at(2.35,-.18,-4.58),V(.54,.56,4.3),black)
        hull(at(2.35,-.18,-6.66),V(.46,.45,.28),light,nil,neon)
        hull(at(2.35,1.4,3.26)*R(0,0,-side*.41),V(.33,2.7,3.45),body,"wedge")
        hull(at(2.35,.1,4.68)*R(0,math.pi/2,0),V(2.3,2.08,2.08),black,"cylinder")
        local thruster=hull(at(2.35,.1,5.9)*R(0,math.pi/2,0),V(.25,1.61,1.61),light,"cylinder",neon)
        M.glow(thruster,6,light,.12)
        local trail=Instance.new("Trail")
        for i=0,1 do
            local anchor=Instance.new("Attachment")
            anchor.Position=V(-.21,i-.5,0)
            anchor.Parent=thruster
            trail["Attachment"..i]=anchor
        end
        trail.Lifetime=.13
        trail.LightEmission=1
        trail.FaceCamera=true
        trail.Color=ColorSequence.new(light)
        trail.Transparency=NumberSequence.new(.2,1)
        trail.Parent=thruster
        if id==4 or id==5 then
            hull(at(4.5,.4,1),V(2.3,2.95,7.4),cargo and rgb(126,106,77) or (heavy and rgb(44,59,76) or body),nil,cargo and Enum.Material.CorrodedMetal or (heavy and Enum.Material.DiamondPlate or nil))
            for k=-1,1 do hull(at(4.5,.4,1+k*2.6),V(2.52,3.13,.37),cargo and rgb(189,174,143) or (heavy and rgb(116,139,160) or black),nil,(cargo or heavy) and Enum.Material.DiamondPlate or nil) end
            if id==5 then hull(at(4.5,.4,-3.65),V(.85,.85,5),steel) end
        elseif id==3 then
            local dish=hull(at(5.2,1,1.8)*R(0,0,side*.18),V(.55,3.8,3.8),survey and rgb(116,188,198) or body,"cylinder",survey and Enum.Material.Glass or nil)
            if survey then dish.Transparency=.22; dish.Reflectance=.10 end
            hull(at(5.2,1,1.8),V(1.4,1.4,1.4),survey and rgb(135,183,224) or light,"ball",neon)
        end
    end
    Detail.ship(model,id,levels,variant)
    model.WorldPivot=CFrame.identity
    model.Parent=parent
    return model,damage
end
return M
