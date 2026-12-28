-- Flight-only Studio check alongside the automated journey. Sends no commands.
local player=game.Players.LocalPlayer
local link=game.ReplicatedStorage:WaitForChild("Perigee"):WaitForChild("Link")
local hud=player:WaitForChild("PlayerGui"):WaitForChild("PerigeeHUD",15)
local function visible(o)
    while o and o~=hud do
        if o:IsA("GuiObject") and not o.Visible then return false end
        o=o.Parent
    end
    return o==hud
end
local seen=false
local sectors={nacre={"Harbor","Waymark","Exchange","Prism","Relay","Basalt","Glacier"},thalas={"Harbor","Tide","Garden","Arbor1"},rune={"Harbor","Ochre"}}
local checked={}
link.OnClientEvent:Connect(function(s)
    local key=s.p.system
    if s.mode~="space" or checked[key] then return end
    checked[key]=true
    task.wait(.6)
    local folder=workspace:FindFirstChild(key)
    for _,name in ipairs(sectors[key]) do
        local model=folder and folder:FindFirstChild(name)
        if not model or not model:IsA("Model") then warn("[Civil] FAIL "..name) return end
    end
    if key~="nacre" and (not workspace:FindFirstChild("Courier") or not workspace:FindFirstChild("Caravan")) then warn("[Civil] FAIL Courier") return end
    print("[Civil] PASS "..key)
end)
link.OnClientEvent:Connect(function(s)
    if seen or s.p.system~="nacre" or s.mode~="space" then return end
    seen=true
    task.wait(.85)
    local ok,err=pcall(function()
        local panel=hud:FindFirstChild("ActiveJobs",true)
        assert(panel and visible(panel),"jobs missing")
        local found={}
        for _,item in ipairs(hud:GetDescendants()) do
            if item:IsA("TextButton") and visible(item) then
                found[item.Text]=true
                if item.Text=="N  Объект" or item.Text=="C  Штурвал" then
                    assert(item.AbsolutePosition.Y>=panel.AbsolutePosition.Y+panel.AbsoluteSize.Y-1,"overlap")
                end
            end
        end
        assert(found["N  Объект"] and found["C  Штурвал"] and found["M   Карта"],"controls missing")
        local npc=workspace:FindFirstChild("Ash")
        assert(npc and npc:FindFirstChildOfClass("Highlight"),"outline missing")
    end)
    if ok then print("[FlightHUD] PASS active jobs, controls, NPC outline")
    else warn("[FlightHUD] FAIL "..tostring(err)) end
end)
