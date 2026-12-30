local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local V=Vector3.new
local function round(ship,late,hybrid)
    local p=Profile.new()
    local net=World.network()
    p.ship,p.owned[tostring(ship)]=ship,true
    if late then
        p.credits=6000
        p.seen.lab,p.seen.jade,p.rep["Артель"]=true,true,8
        p.sail=true
        for _,k in ipairs({"hold","speed"}) do p.level[k]=4 end
        if ship==4 then p.special["4"]=2 p.completed["faction:artelSupply"]=true end
    elseif hybrid then error("hybrid setup") end
    if hybrid then p.owned["4"]=true p.special["4"]=true end
    local s=net.nacre:add(101,"Cargo",p,"test")
    local frames=0
    local function cmd(key,i) s.world:command(s,key,i) end
    local function go(id)
        local site=s.world.system.byId[id]
        cmd("nav",site.index)
        for _=1,3000 do
            if not s.nav then break end
            frames+=1
            for _,w in pairs(net) do w:step(1/30) w.effects={} end
        end
        assert(not s.nav and s.mode~="down" and A.near(s.pos,s.world.system)==site,"delivery "..id)
    end
    local function cross()
        go("gate") cmd("use") go("port")
        assert(s.mode=="dock")
    end
    local function buy(index)
        if hybrid then
            local limit=A.capacity(p,ship)
            cmd("ship",4)
            for _=1,limit do cmd("buy",index) end
            cmd("ship",ship)
            assert(p.ship==ship)
        else cmd("fill",index) end
    end
    local function sell(index)
        local repair=A.repairQuote(s.stats,s.hp,s.armor,p.credits)
        if repair.total>0 then cmd("repair",repair.total) end
        cmd("sellGoods",index)
        return repair.total
    end
    local start=p.credits
    local phase=A.marketPhase(p,os.time())
    buy(2)
    cmd("launch")
    if not late then go("lab") cmd("use") end
    cross()
    local cost=sell(2)
    buy(3)
    cmd("launch") cross()
    cost+=sell(3)
    local duration=frames/30
    local gain=p.credits-start
    assert(A.cargo(p)==0)
    print(("%s: late=%s hybrid=%s phase=%d duration=%.1fs gain=%d repair=%d rate=%.1f/min ship-price=%d"):format(A.ships[ship].name,tostring(late),tostring(hybrid),phase,duration,gain,cost,gain*60/duration,A.ships[ship].price))
    return gain,duration,cost
end
local first=round(1,false,false)
assert(first==110)
local gains={}
for i=1,5 do gains[i]=round(i,true,false) end
local hybrid=round(3,true,true)
assert(hybrid==gains[3],"single purchases still receive freight discount")
assert(A.freightThreshold==23)
do
    local p=Profile.new()
    p.ship,p.owned["4"],p.owned["3"],p.credits=4,true,true,5000
    p.level.hold=4
    p.rep["Артель"]=8
    local w=World.new("nacre")
    local pilot=w:add(201,"Bulk",p,"test")
    local normal=A.prices(p,"cells")
    local discounted,amount,rate=A.purchase(p,"cells",true)
    assert(normal==30 and discounted==27 and amount==46 and rate==10)
    local initial=p.credits
    local quote=A.marketQuote(p,2,os.time())
    for i=1,22 do w:command(pilot,"buy",A.marketQuote(p,2,os.time())) end
    assert(p.cells==22 and initial-p.credits==22*normal)
    w:command(pilot,"ship",3)
    assert(p.ship==3 and A.cargo(p)==22)
    w:command(pilot,"ship",4)
    w:command(pilot,"sellGoods",2)
    assert(p.cells==0 and p.credits<initial)
    p.credits=22*27
    local unit,n,discount=A.purchase(p,"cells",true)
    assert(unit==30 and n==19 and discount==0)
    local before=p.credits
    w:command(pilot,"fill",quote)
    assert(p.credits==before and p.cells==0,"stale bulk quote accepted")
    p.credits=23*27
    unit,n,discount=A.purchase(p,"cells",true)
    assert(unit==27 and n==23 and discount==10)
    w:command(pilot,"fill",A.marketQuote(p,2,os.time()))
    assert(p.cells==23 and p.credits==0)
    w:command(pilot,"ship",3)
    assert(p.ship==4,"discounted batch moved to fast hull")
    local restored=Profile.read(p)
    assert(restored.cells==23 and restored.lots.cells[1].cost==27)
    -- Same station sells the whole batch, not a removable excess.
    w:command(pilot,"faction",1)
    assert(p.cells==23 and p.credits==0)
    w:command(pilot,"sellGoods",2)
    assert(p.cells==0 and p.credits==23*22 and p.credits<623)
    w:command(pilot,"ship",3)
    assert(p.ship==3)
end
-- At the destination of a partial delivery, a locally bought batch has
-- the wrong provenance. It cannot be reduced cheaply before leaving.
do
    local p=Profile.new()
    p.ship,p.owned["4"],p.system,p.credits=4,true,"thalas",5000
    p.rep["Артель"]=8
    local w=World.new("thalas")
    local s=w:add(202,"Bulk",p,"test")
    w:command(s,"fill",A.marketQuote(p,2,os.time()))
    local stock,cash=p.cells,p.credits
    assert(stock>=A.freightThreshold)
    w:command(s,"faction",1)
    assert(p.cells==stock and p.credits==cash)
end
print("PASS bulk threshold, stale quote, sale, reload, no hybrid discount")
