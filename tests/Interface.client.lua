-- Read-only inspection for isolated UI places. No remotes, no input simulation.
local Starter=game:GetService("StarterGui")
local TextChat=game:GetService("TextChatService")
local gui=game.Players.LocalPlayer:WaitForChild("PlayerGui")
local hud=gui:WaitForChild("PerigeeHUD",15)
local function visible(o)
    while o and o~=gui do
        if o:IsA("GuiObject") and not o.Visible then return false end
        if o:IsA("ScreenGui") and not o.Enabled then return false end
        o=o.Parent
    end
    return o==gui
end
local function overlaps(p,s,q,t)
    return p.X<q.X+t.X and p.Y<q.Y+t.Y and q.X<p.X+s.X and q.Y<p.Y+s.Y
end
local function rect(o)
    return math.round(o.AbsolutePosition.X)..","..math.round(o.AbsolutePosition.Y).."+"..math.round(o.AbsoluteSize.X).."x"..math.round(o.AbsoluteSize.Y)
end
local function report()
    local window=TextChat:FindFirstChildOfClass("ChatWindowConfiguration")
    local bar=TextChat:FindFirstChildOfClass("ChatInputBarConfiguration")
    local legacy=gui:FindFirstChild("Chat")
    local function flag(x) return x and tostring(x.Enabled) or "-" end
    print("[InterfaceCheck] version",TextChat.ChatVersion.Name,"window",flag(window),"input",flag(bar),"legacy",flag(legacy),"core",Starter:GetCoreGuiEnabled(Enum.CoreGuiType.Chat))
    local rects={}
    if legacy then
        for _,o in ipairs(legacy:GetChildren()) do
            if o:IsA("GuiObject") and visible(o) then
                print("[InterfaceCheck] legacy",o:GetFullName(),rect(o))
                table.insert(rects,o)
            end
        end
    end
    if window and window.Enabled then
        print("[InterfaceCheck] modern",window.HorizontalAlignment.Name,rect(window))
        table.insert(rects,window)
    end
    if bar and bar.Enabled then
        print("[InterfaceCheck] input",rect(bar))
        table.insert(rects,bar)
    end
    local count=0
    local collisions=0
    for _,o in ipairs(hud:GetDescendants()) do
        if o:IsA("TextButton") and visible(o) then
            count+=1
            if count==1 then print("[InterfaceCheck] first",o.Text,rect(o)) end
            for _,r in ipairs(rects) do
                if overlaps(o.AbsolutePosition,o.AbsoluteSize,r.AbsolutePosition,r.AbsoluteSize) then
                    collisions+=1
                    print("[InterfaceCheck] overlap",o.Text,rect(o))
                end
            end
        end
    end
    print("[InterfaceCheck] buttons",count,"intersections",collisions,"viewport",workspace.CurrentCamera.ViewportSize)
end
assert(hud,"PerigeeHUD missing")
task.wait(4)
report()
local checking=false
hud.DescendantAdded:Connect(function(o)
    if not o:IsA("TextButton") or checking then return end
    checking=true
    task.delay(.3,function()
        checking=false
        report()
    end)
end)
