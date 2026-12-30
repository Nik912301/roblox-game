local templates=game.ReplicatedStorage.Perigee:WaitForChild("CivilModels")
local Detail=require(script.Parent:WaitForChild("Detail"))
local Civil={}
-- Authored origin and orientation matter for the off-centre moon and ship.
function Civil.place(name,parent,origin,scale,faction,role)
    local model=templates:WaitForChild(name):Clone()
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
