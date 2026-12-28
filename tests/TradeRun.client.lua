-- Studio-only client checks for the commercial route. No production entry point.
local root=game.ReplicatedStorage:WaitForChild("Perigee")
local link=root:WaitForChild("Link")
local A=require(root:WaitForChild("Atlas"))
local UI=require(script.Parent:WaitForChild("UI"))
local state
link.OnClientEvent:Connect(function(s) state=s end)
local function send(cmd,n) link:FireServer(cmd,n) end
local function expect(name,fn)
    local timeout=os.clock()+26
    repeat
        task.wait(.1)
        if state and fn(state) then print("[TradeCheck] OK "..name) return end
    until os.clock()>timeout
    error("timeout "..name.." "..tostring(state and state.message))
end
local function route(id)
    local sys=A.systems[state.p.system]
    send("nav",sys.byId[id].index)
    expect(id,function(s) return not s.nav and A.near(s.pos,sys)==sys.byId[id] end)
end
local function dock(s) return s.mode=="dock" end
local function space(s) return s.mode=="space" end
local function verify()
    expect("dock",dock)
    task.wait(4)
    send("fill",2)
    expect("batteries",function(s) return s.p.cells==3 and s.p.credits==10 end)
    send("launch") expect("launch",space)
    UI.toggleMap()
    task.wait(2)
    UI.toggleMap()
    route("lab") send("use")
    expect("key",function(s) return s.p.seen.lab end)
    route("gate") send("use")
    expect("thalas",function(s) return s.p.system=="thalas" and workspace:FindFirstChild("thalas") end)
    task.wait(1)
    route("port") expect("arrival",dock)
    send("sellGoods",2)
    expect("sale",function(s) return s.p.credits==160 and s.p.cells==0 end)
    send("fill",3)
    expect("silk",function(s) return s.p.silk==5 and s.p.credits==25 end)
    task.wait(1)
    send("launch") expect("depart",space)
    UI.toggleMap()
    task.wait(2)
    UI.toggleMap()
    route("gate") send("use")
    expect("nacre",function(s) return s.p.system=="nacre" and workspace:FindFirstChild("nacre") end)
    route("port") expect("return",dock)
    send("sellGoods",3)
    expect("paid",function(s) return s.p.credits==210 and A.cargo(s.p)==0 end)
    print("[TradeCheck] PASS client-server 100 → 210")
end
local ok,msg=xpcall(verify,debug.traceback)
if not ok then warn("[TradeCheck] FAIL client "..tostring(msg)) end
