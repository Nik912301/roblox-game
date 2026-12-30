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
    local function hull(cf,size,color,shape,mat)
        return part(model,cf,size,color,mat,shape)
    end
    hull(C(0,0,.8),V(3.2,1.8,9),black)
    hull(C(0,.35,-3-length/2),V(3,1.85,9+length),body,"wedge")
    hull(C(0,-.39,-3-length/2)*R(0,0,math.pi),V(2.85,.56,9+length),steel,"wedge")
    hull(C(0,1.14,-1.05)*R(-.12,0,0),V(2.15,1.65,5.2),rgb(23,67,92),"ball",Enum.Material.Glass)
    hull(C(0,1.26,.98),V(2.25,1.1,1.3),black)
    hull(C(0,1.3,2.7)*R(0,math.pi,0),V(2.5,1.12,3.8),body,"wedge")
    hull(C(0,1.93,.74),V(.9,.08,.23),light,nil,neon)
    for _,side in ipairs({-1,1}) do
        local function at(x,y,z) return C(side*x,y,z) end
        local a=side*(enemy and -.68 or .55)
        hull(at(span*.68,-.07,1.4)*R(0,-a,side*.075),V(span, .61,3.35),body)
        hull(at(span*.67,.255,1.52)*R(0,-a,side*.075),V(span-.2,.09,.67),trim)
        hull(at(span*1.05,.26,enemy and -.9 or 3.2),V(.73,.91,4),steel,"wedge")
        hull(at(span*1.05,.14,enemy and -1 or 3.35),V(.35,.25,3.6),light,nil,neon)
        hull(at(2.35,.04,.55),V(1.48,1.85,9.3),steel)
        hull(at(2.35,.72,-1.05),V(1.63,1.34,8.35),body,"wedge")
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
            hull(at(4.5,.4,1),V(2.3,2.95,7.4),body)
            for k=-1,1 do hull(at(4.5,.4,1+k*2.6),V(2.52,3.13,.37),black) end
            if id==5 then hull(at(4.5,.4,-3.65),V(.85,.85,5),steel) end
        elseif id==3 then
            hull(at(5.2,1,1.8)*R(0,0,side*.18),V(.55,3.8,3.8),body,"cylinder")
            hull(at(5.2,1,1.8),V(1.4,1.4,1.4),light,"ball",neon)
        end
    end
    Detail.ship(model,id,levels,variant)
    model.WorldPivot=CFrame.identity
    model.Parent=parent
    return model
end
return M
