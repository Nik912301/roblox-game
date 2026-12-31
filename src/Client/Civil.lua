local templates=game.ReplicatedStorage.Perigee:WaitForChild("CivilModels")
local Detail=require(script.Parent:WaitForChild("Detail"))
local Civil={}
-- Local service contacts use the same inert authored Courier template and
-- collision envelope, but reconfigure its rear freight boxes into open rails.
-- Template names and original local positions are used before scale/rotation.
local function serviceFrame(model)
    local rgb=Color3.fromRGB
    local metal=Enum.Material.Metal
    local pale=rgb(157,181,189);local graphite=rgb(58,79,91);local teal=rgb(102,176,168)
    local function change(p,x,y,z,w,h,d,color)
        p.Size=Vector3.new(w,h,d);p.CFrame=CFrame.new(x,y,z);p.Color=color;p.Material=metal
    end
    for _,p in ipairs(model:GetChildren()) do
        local q=p.CFrame.Position;local z=p.Size.Z
        if p.Name=="Body" and q.X==0 and q.Y==0 and z==2 then
            if math.abs(q.Z-3.8)<.01 then change(p,0,0,3.8,3.6,1.4,2,pale)
            elseif math.abs(q.Z-6.1)<.01 then change(p,0,0,6.75,1.5,1.25,5.3,graphite)
            elseif math.abs(q.Z-8.4)<.01 then change(p,0,0,8.75,3.6,1.25,1.3,pale) end
        elseif p.Name=="FreightFrame" then
            local sign=q.X<0 and -1 or 1
            local at=q.Z<5 and 5.2 or q.Z<7 and 6.5 or 7.8
            change(p,sign*1.65,.2,at,.25,.4,1.35,graphite)
        elseif p.Name=="FreightLivery" then
            change(p,(q.X<0 and -1 or 1)*1.65,.45,6.5,.24,.10,3.8,teal)
        elseif p.Name=="Light" and q.X==0 and math.abs(q.Z-6.1)<.01 then
            change(p,0,(q.Y<0 and -1 or 1)*.76,3.8,2.4,.12,1.6,teal)
        elseif p.Name=="Body" and q.X==0 and math.abs(q.Y-1.41)<.01 then
            change(p,0,.685,6.8,.6,.12,4.7,pale)
        end
    end
end
-- Authored origin and orientation matter for the off-centre moon and ship.
function Civil.place(name,parent,origin,scale,faction,role)
    local model=templates:WaitForChild(name):Clone()
    if name=="Courier" and role=="service" then serviceFrame(model) end
    for _,part in ipairs(model:GetChildren()) do
        local cf=part.CFrame
        part.Size*=scale
        part.CFrame=origin*CFrame.new(cf.Position*scale)*cf.Rotation
    end
    Detail.civil(model,name,scale,faction,role)
    model.WorldPivot=origin
    model.Parent=parent
    return model
end
return Civil
