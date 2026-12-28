local function hasVisible(text,class)
    local hud=game.Players.LocalPlayer.PlayerGui:FindFirstChild("PerigeeHUD")
    if not hud then return false end
    for _,v in ipairs(hud:GetDescendants()) do
        if v:IsA(class or "TextLabel") and v.Text:find(text,1,true) then
            local o=v
            while o and o~=hud and (not o:IsA("GuiObject") or o.Visible) do o=o.Parent end
            if o==hud then return v end
        end
    end
    return false
end

local function checkView()
    local cam=workspace.CurrentCamera
    local savedCam,oldFov=cam.CFrame,cam.FieldOfView
    local ok,err=xpcall(function()
        local eye=state.pos+Vector3.new(0,4,0)
        local planet=A.byId.ice
        local function look(from,to)
            cam.FieldOfView=24
            cam.CFrame=CFrame.lookAt(from,to)
            UI.pickObject()
        end
        look(eye,A.byId.lab.pos)
        assert(hasVisible("Линза   ·") and hasVisible("Взаимодействовать","TextButton"),"near")
        print("[Cloud] PASS N visible Lens")
        assert((eye-planet.pos).Magnitude>950)
        look(eye,planet.pos)
        assert(hasVisible("Инея   ·") and hasVisible("Проложить курс","TextButton"),"far")
        print("[Cloud] PASS N distant Ice")
        local behind=planet.pos*1.65
        look(behind,Vector3.zero)
        look(behind,Vector3.zero)
        assert(not hasVisible("Гавань   ·"),"hidden station")
        print("[Cloud] PASS N planet blocks station")
        look(eye,eye+Vector3.new(.1,1,.05))
        assert(not hasVisible("Проложить курс","TextButton") and not hasVisible("Взаимодействовать","TextButton"),"stale selection")
    end,debug.traceback)
    cam.CFrame=savedCam
    cam.FieldOfView=oldFov
    if not ok then error(err) end
    expect("empty",function() return hasVisible("Нет видимых объектов") end)
    UI.toggleMap()
    expect("map fallback",function() return hasVisible("Карта системы") and hasVisible("Курс","TextButton") end)
    UI.pickObject()
    task.wait(.6)
    UI.toggleMap()
    UI.toggleGuide()
    expect("atlas",function() return hasVisible("Атлас открытий") and hasVisible("Курс  •  Инея","TextButton") end)
    task.wait(1)
    UI.toggleGuide()
    print("[Cloud] PASS N empty, map fallback, L atlas and courses")
end
local function check(label,callback)
    local good,why=xpcall(callback,debug.traceback)
    if not good then warn("[Cloud] FAIL "..label.." "..tostring(why)) end
end
print("[Cloud] Studio client, workspace.StreamingEnabled="..tostring(workspace.StreamingEnabled))
game:GetService("UserInputService").InputBegan:Connect(function(input,used)
    local name=input.KeyCode.Name
    if name~="L" and name~="N" and name~="M" and name~="K" then return end
    task.delay(.32,function()
        print("[CloudKeys] "..name.." used="..tostring(used).." guide="..tostring(not not hasVisible("Атлас открытий")).." map="..tostring(not not hasVisible("Карта системы")).." object="..tostring(not not hasVisible("   ·   ")).." empty="..tostring(not not hasVisible("Нет видимых объектов")))
    end)
end)
