-- Integration only, in an isolated Studio test copy.
local root=game.ReplicatedStorage:WaitForChild("Perigee")
local link=root:WaitForChild("Link")
local A=require(root:WaitForChild("Atlas"))
local UI=require(script.Parent:WaitForChild("UI"))
local state
link.OnClientEvent:Connect(function(s) state=s end)
local function expect(label,condition)
    local untilTime=os.clock()+35
    repeat
        task.wait(.1)
        if state and condition(state) then print("[Journey] OK "..label) return end
    until os.clock()>untilTime
    error(label.." timeout "..tostring(state and state.message))
end
local function course(id)
    UI.expedition()
    expect(id,function(s)
        if s.nav then return false end
        if id=="beacon" then
            local b=A.beacons[s.p.beacons+1]
            return b and (s.pos-b.pos).Magnitude<60 and s.speed<2
        end
        local near=A.near(s.pos,A.systems[s.p.system])
        return near and near.id==id
    end)
end
local function use() link:FireServer("use") end
local function run()
    expect("dock",function(s) return s.mode=="dock" end)
    task.wait(1)
    UI.expedition()
    task.wait(3)
    course("lab") use()
    expect("key",function(s) return s.p.seen.lab end)
    course("gate") use()
    expect("thalas",function(s) return s.p.system=="thalas" end)
    course("jade") use()
    expect("coordinates",function(s) return s.p.seen.jade end)
    course("arch") use()
    expect("rune",function(s) return s.p.system=="rune" and workspace:FindFirstChild("rune") end)
    course("amber") use()
    expect("caldera",function(s) return s.mode=="surface" and workspace:FindFirstChild("Amber") end)
    local function hasButton(text)
        local hud=game.Players.LocalPlayer.PlayerGui:FindFirstChild("PerigeeHUD")
        if not hud then return false end
        for _,item in ipairs(hud:GetDescendants()) do
            if item:IsA("TextButton") and item.Visible and item.Text==text then return true end
        end
        return false
    end
    expect("surface controls",function() return hasButton("F   Настроить") and hasButton("H   Взлёт") and not hasButton("M   Карта") end)
    for i=1,3 do
        course("beacon") use()
        expect("scan start",function(s) return s.scan~=nil end)
        expect("lit "..i,function(s) return s.p.beacons==i end)
        task.wait(1)
    end
    link:FireServer("home")
    expect("orbit",function(s) return s.mode=="space" end)
    expect("flight controls",function() return hasButton("M   Карта") and hasButton("H   Возврат") end)
    course("echo") use()
    expect("archive",function(s) return s.p.seen.echo end)
    course("port")
    expect("ark",function(s) return s.mode=="dock" end)
    task.wait(2)
    UI.expedition()
    expect("reward",function(s) return s.p.sail and s.p.credits==355 end)
    print("[Journey] PASS client-server 355 credits")
    UI.ward()
    expect("ward journal",function() return hasButton("Сверить список") end)
    link:FireServer("ward",10)
    expect("parallel tasks",function(s) return s.p.chapter2.done.C01 and hasButton("Два голоса") and hasButton("Невручённое") end)
    print("[Ward] PASS client journal and first claim")
    UI.ward()
    local chapter=require(root:WaitForChild("Chapter"))
    local function route(index)
        local entry=chapter.list[index]
        for _=1,4 do
            if chapter.here(state.p,entry,state.mode,state.pos) then return end
            local location=state.p.system
            local id=chapter.nextSite(state.p,entry)
            local system=A.systems[location]
            local startSeq=state.seq
            link:FireServer("wardRoute",index)
            expect(entry.id.."/"..id,function(s)
                if s.nav or s.seq<=startSeq then return false end
                if id=="port" then return s.mode=="dock" end
                return s.mode=="space" and A.near(s.pos,system)==system.byId[id]
            end)
            if location~=entry.system then
                use()
                expect("crossing",function(s) return s.p.system~=location end)
            end
        end
        error("course "..index)
    end
    local function confirm(code)
        local rev=state.p.chapter2.rev
        link:FireServer("ward",code)
        expect("action "..code,function(s) return s.p.chapter2.rev>rev end)
    end
    route(2) confirm(20)
    route(3) confirm(30)
    for i=1,3 do
        link:FireServer("buy",3)
        expect("silk "..i,function(s) return s.p.silk==i end)
    end
    route(4) confirm(42) confirm(41) confirm(43)
    route(5)
    link:FireServer("sellGoods",3)
    expect("weaver",function(s) return s.p.chapter2.done.C05 and s.p.silk==0 end)
    route(6) confirm(62)
    route(7) confirm(70)
    route(8) confirm(81) confirm(82)
    route(9) confirm(90)
    route(10) confirm(100)
    assert(state.p.credits==485 and state.p.chapter2.choice=="watch" and state.p.chapter2.done.C10)
    UI.ward()
    expect("archive",function() return hasButton("Место у окна") and hasButton("Лишняя койка") end)
    print("[Ward] PASS client-server C01..C10, Watch, archive and 485 credits")
end
local ok,msg=xpcall(run,debug.traceback)
if not ok then warn("[Journey] FAIL client "..tostring(msg)) end
