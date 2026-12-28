-- Runs in its own simulated systems, without touching connected players or DataStore.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)

local function verify()
    local old=Profile.new()
    old.system,old.cells,old.silk=nil,nil,nil
    old.ore,old.version,old.jobId=0,1,nil
    local p=Profile.read(old)
    assert(p.system=="nacre" and A.cargo(p)==0)
    local worlds=World.network()
    local s=worlds.nacre:add(11,"Runner",p,"test")
    local other=worlds.nacre:add(12,"Other",Profile.new(),"test")
    local frames=0
    local function step(n)
        frames+=n
        for _=1,n do
            for _,w in pairs(worlds) do w:step(1/30) w.effects={} end
        end
    end
    local function cmd(action,n) s.world:command(s,action,n) end
    local function go(id)
        local sys=s.world.system
        cmd("nav",sys.byId[id].index)
        for _=1,1300 do
            step(1)
            if not s.nav then break end
        end
        assert(not s.nav and A.near(s.pos,sys)==sys.byId[id],"route "..id)
    end
    cmd("buy",2) cmd("fill",2) cmd("buy",2) cmd("fill",1)
    cmd("sellGoods",0/0) cmd("sellGoods",{}) cmd("buy",128)
    assert(p.credits==10 and p.cells==3 and A.cargo(p)==3)
    cmd("launch")
    cmd("sellGoods",2)
    assert(p.cells==3 and p.credits==10)
    go("gate") cmd("use")
    assert(p.system=="nacre" and not p.seen.lab)
    go("lab") cmd("use") cmd("use")
    assert(p.credits==40 and p.seen.lab)
    go("gate")
    cmd("use") cmd("use")
    assert(s.world==worlds.thalas and s.hp==s.stats.hp and p.cells==3)
    assert(not worlds.nacre.players[11] and worlds.thalas.players[11]==s)
    assert(other.world==worlds.nacre and other.p.credits==100)
    for _,contact in ipairs(worlds.thalas:contacts()) do assert(contact.ship) end
    local saved=Profile.read(game.HttpService:JSONDecode(game.HttpService:JSONEncode(p)))
    assert(saved.system=="thalas" and saved.cells==3 and saved.ore==0 and saved.lots.cells[1].origin=="nacre")
    go("port")
    cmd("sellGoods",2) cmd("sellGoods",2)
    assert(p.credits==160 and p.rep["Артель"]==1)
    cmd("fill",3)
    assert(p.silk==5 and p.credits==25)
    cmd("launch") go("gate") cmd("use")
    assert(p.system=="nacre")
    go("port") cmd("sellGoods",3) cmd("sellGoods",3)
    assert(p.credits==210 and A.cargo(p)==0 and p.rep["Артель"]==2)
    print(("[TradeCheck] PASS first 100 -> 210, flight %.1fs"):format(frames/30))
    frames=0
    cmd("fill",2) cmd("launch") go("gate") cmd("use") go("port")
    cmd("sellGoods",2) cmd("fill",3) cmd("launch") go("gate") cmd("use") go("port") cmd("sellGoods",3)
    assert(p.credits==380 and p.rep["Артель"]==4,"second loop")
    print(("[TradeCheck] PASS second 210 -> 380, flight %.1fs"):format(frames/30))
end
local ok,msg=xpcall(verify,debug.traceback)
if not ok then warn("[TradeCheck] FAIL server "..tostring(msg)) end
