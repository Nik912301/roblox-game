local templates=game.ReplicatedStorage.Perigee:WaitForChild("CivilModels")
local Civil={}
-- Authored origin and orientation matter for the off-centre moon and ship.
function Civil.place(name,parent,origin,scale)
    local model=templates:WaitForChild(name):Clone()
    for _,part in ipairs(model:GetChildren()) do
        local cf=part.CFrame
        part.Size*=scale
        part.CFrame=origin*CFrame.new(cf.Position*scale)*cf.Rotation
    end
    model.WorldPivot=origin
    model.Parent=parent
    return model
end
return Civil
