local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local Chapter=require(game.ReplicatedStorage.Perigee.Chapter)
local function trader()
    local p=Profile.new()
    p.ship,p.owned["4"],p.credits=4,true,10000
    p.level.hold=3
    p.special["4"]=2
    p.completed["faction:artelSupply"]=true
    p.rep["Артель"]=8
    p.seen.lab,p.seen.jade=true,true
    return p
end
assert(A.freightThreshold==23)
-- A complete paid two-leg batch in every phase. This isolates tariff
-- economics; the previously timed routes are not rerun by this suite.
for phase=0,5 do
    local t=phase*A.marketPeriod
    local p=trader()
    local cash=p.credits
    local retail,volume,discount=A.purchase(p,"cells",true,t)
    assert(volume==64 and discount==10)
    Profile.port(p,"fill",A.marketQuote(p,2,t),t)
    assert(p.cells==64 and p.lots.cells[1].cost==retail)
    p.system,p.crossed="thalas",true
    local _,listed=A.prices(p,"cells",nil,t)
    local total,cut=A.saleQuote(p,"cells",t)
    assert(cut==126 and total==listed*64-cut and listed-3>=retail+1)
    Profile.port(p,"sellGoods",A.saleArgument(p,2,t),t)
    assert(p.cells==0)
    local unit,n,rate=A.purchase(p,"silk",true,t)
    assert(n==64 and rate==10)
    Profile.port(p,"fill",A.marketQuote(p,3,t),t)
    assert(p.silk==64 and p.lots.silk[1].cost==unit)
    p.system,p.crossed="nacre",true
    _,listed=A.prices(p,"silk",nil,t)
    total,cut=A.saleQuote(p,"silk",t)
    assert(cut==126 and listed-3>=unit+1)
    Profile.port(p,"sellGoods",A.saleArgument(p,3,t),t)
    local gain=p.credits-cash
    assert(p.silk==0 and gain==64*({20,28,30,27,21,16})[phase+1]-252)
    print("phase "..phase.." full round net "..gain.." cr; wholesale 252 cr")
end

do
    local p=trader()
    local t=0
    local _,sell=A.prices(p,"silk",nil,t)
    p.silk=54
    -- First 20 foreign tons + 2 of the next lot get full rate. Local,
    -- unknown and loss-making stock never takes or consumes the premium.
    p.lots.silk={
        {origin="thalas",cost=sell-5,count=20},
        {origin="nacre",cost=sell-10,count=5},
        {origin="rune",cost=sell-2,count=10},
        {origin="thalas",cost=sell-10,count=12},
        {origin="rune",cost=sell+2,count=4},
    }
    local total,cut=A.saleQuote(p,"silk",t)
    assert(cut==44 and total==54*sell-44,"mixed FIFO margin")
    local saved=Profile.read(p)
    assert(A.saleQuote(saved,"silk",t)==total)
    for _,ship in ipairs({1,2,3,5}) do
        p.ship=ship
        assert(A.saleQuote(p,"silk",t)==54*sell)
    end
    p.ship=4
    p.seen.jade=false
    local _,stable=A.prices(p,"silk",nil,t)
    assert(A.saleQuote(p,"silk",t)==54*stable-44) -- established stable market also has buyer depth
    p.rep["Артель"]=7
    assert(A.saleQuote(p,"silk",t)==54*stable) -- ordinary early traders are unchanged
    p.rep["Артель"]=8
    p.seen.jade=true
    p.ore=42
    local _,ore=A.prices(p,"ore",nil,t)
    assert(A.saleQuote(p,"ore",t)==42*ore)
    p.lots.silk={{origin="nacre",cost=1,count=54}}
    assert(A.saleQuote(p,"silk",t)==54*sell)
    p.lots.silk={{origin="thalas",cost=sell,count=54}}
    assert(A.saleQuote(p,"silk",t)==54*sell)
    p.lots.silk={{origin="thalas",cost=sell-1,count=54}}
    assert(A.saleQuote(p,"silk",t)==54*sell)
    p.silk=22
    p.lots.silk={{origin="thalas",cost=1,count=22}}
    assert(A.saleQuote(p,"silk",t)==22*sell)
    p.silk=23
    p.lots.silk={{origin="thalas",cost=1,count=23}}
    assert(A.saleQuote(p,"silk",t)==23*sell-3)
    p.ore=0 p.silk=30.9
    p.lots.silk={{origin="thalas",cost=1,count=22.9},{origin="thalas",cost=1,count=8.9}}
    saved=Profile.read(p)
    assert(saved.silk==30 and A.saleQuote(saved,"silk",t)==30*sell-24)
    p.version=1 p.silk=74 p.level.hold=4 p.ore=0 p.cells=0 p.lots.silk={}
    saved=Profile.read(p)
    assert(saved.silk==74 and A.saleQuote(saved,"silk",t)==74*sell and A.saleArgument(saved,3,t)<=A.saleArgumentMax)
end

do
    local p=trader()
    local t=os.time()
    p.cells=30
    p.lots.cells={{origin="nacre",cost=1,count=30}}
    p.system="thalas"
    local w=World.new(p.system)
    local s=w:add(501,"Bulk",p,"test")
    local cash=p.credits
    local total,cut=A.saleQuote(p,"cells",t)
    assert(cut==24)
    local quote=A.saleArgument(p,2,t)
    assert(A.marketIndex(p,quote,t,true)==2 and not A.marketIndex(p,quote,t))
    w:command(s,"buy",quote)
    w:command(s,"sellGoods",quote-A.marketArgumentMax) -- forged total
    w:command(s,"sellGoods",A.marketQuote(p,2,t)) -- old packed price lacks markdown
    assert(p.cells==30 and p.credits==cash)
    Profile.loadCargo(p,"cells",1,1) -- local ton changes the displayed whole total
    w:command(s,"sellGoods",quote)
    assert(p.cells==31 and p.credits==cash)
    p.cells=30 table.remove(p.lots.cells)
    local _,sell=A.prices(p,"cells",nil,t)
    p.lots.cells[1].cost=sell-1 -- changed lot mix, same overall quantity
    w:command(s,"sellGoods",quote)
    assert(p.cells==30 and p.credits==cash)
    p.lots.cells[1].cost=1
    Profile.port(p,"sellGoods",quote,t+A.marketPeriod)
    assert(p.cells==30 and p.credits==cash)
    p.system="rune"
    Profile.port(p,"sellGoods",quote,t)
    assert(p.cells==30 and p.credits==cash)
    p.system="thalas"
    w:command(s,"sellGoods",quote)
    assert(p.cells==0 and p.credits==cash+total)
    w:command(s,"sellGoods",quote)
    assert(p.credits==cash+total,"repeated sale")
    p.cells=30 p.lots.cells={{origin="nacre",cost=1,count=30}}
    w:command(s,"sellGoods",2) -- explicit legacy computes server-current value
    assert(p.cells==0 and p.credits==cash+total*2)
end

do
    local p=trader()
    p.sail=true
    p.chapter2.done={C01=true,C03=true}
    p.silk=40
    p.lots.silk={{origin="thalas",cost=1,count=35},{origin="nacre",cost=1,count=3}}
    local t=0
    assert(Chapter.active(p,Chapter.byId.C05))
    local _,sell=A.prices(p,"silk",nil,t)
    local total,cut=A.saleQuote(p,"silk",t)
    assert(total==40*sell and cut==0,"C05 exempt")
    local cash=p.credits
    local token=A.saleArgument(p,3,t)
    Profile.port(p,"sellGoods",token,t)
    assert(p.silk==0 and p.chapter2.done.C05 and p.credits==cash+total+10)
    Profile.port(p,"sellGoods",token,t)
    assert(p.credits==cash+total+10)
    p.silk=40 p.lots.silk={{origin="thalas",cost=1,count=35},{origin="nacre",cost=1,count=3}}
    total,cut=A.saleQuote(p,"silk",t)
    assert(cut==39 and total==40*sell-39,"C05 exemption expired")
end
print("PASS late cargo depth: six phases, exact whole quote, stale/legacy, mixed lots, C05 and no split")

-- Stable pre-Jade full round: exact whole quote, first22, no new fee and
-- no deferring story just to avoid the existing excess-ton buyer depth.
for _,capacity in ipairs({40,64}) do
    local p=trader();p.seen.jade=false;p.sail=false
    if capacity==40 then p.level.hold=0;p.special["4"]=nil end
    assert(A.capacity(p,4)==capacity and A.marketPhase(p,0)==-1)
    local before=p.credits
    Profile.port(p,"fill",A.marketQuote(p,2,0),0)
    assert(p.cells==capacity)
    p.system,p.crossed="thalas",true
    local _,listed=A.prices(p,"cells",nil,0)
    local total,cut=A.saleQuote(p,"cells",0)
    assert(cut==3*(capacity-22) and total==listed*capacity-cut)
    local cash=p.credits
    Profile.port(p,"sellGoods",A.marketQuote(p,2,0),0) -- old phase-only token lacks full total
    assert(p.credits==cash and p.cells==capacity)
    Profile.port(p,"sellGoods",A.saleArgument(p,2,0),0)
    assert(p.cells==0 and p.credits==cash+total)
    Profile.port(p,"fill",A.marketQuote(p,3,0),0)
    assert(p.silk==capacity)
    p.system,p.crossed="nacre",true
    total,cut=A.saleQuote(p,"silk",0)
    assert(cut==3*(capacity-22))
    Profile.port(p,"sellGoods",A.saleArgument(p,3,0),0)
    local gain=p.credits-before
    assert(p.silk==0 and gain==capacity*25-6*(capacity-22))
    print(("stable pre-Jade %dt round: %d cr, excess depth %d"):format(capacity,gain,6*(capacity-22)))
end
-- Before Artel8 or on the first22 profitable foreign tons, no markdown.
do
    local p=trader();p.seen.jade=false;p.rep["Артель"]=7;p.system="thalas";p.cells=30;p.lots.cells={{origin="nacre",cost=27,count=30}}
    local total,cut=A.saleQuote(p,"cells",0);assert(total==30*40 and cut==0)
    p.rep["Артель"]=8;p.cells=22;p.lots.cells[1].count=22
    total,cut=A.saleQuote(p,"cells",0);assert(total==22*40 and cut==0)
    p.cells=23;p.lots.cells[1].count=23;total,cut=A.saleQuote(p,"cells",0);assert(total==23*40-3 and cut==3)
end
-- Exact starter arithmetic behind the already-tested 100 -> 210 tutorial.
do
    local p=Profile.new();Profile.port(p,"fill",2,0);assert(p.cells==3 and p.credits==10)
    p.seen.lab=true;p.credits+=A.discoveries.lab;p.crossed=true;p.system="thalas";Profile.port(p,"sellGoods",2,0)
    Profile.port(p,"fill",3,0);assert(p.silk==5)
    p.crossed=true;p.system="nacre";Profile.port(p,"sellGoods",3,0);assert(p.credits==210)
    local q=Profile.new();q.ore=6;q.progress=6;Profile.port(q,"sellGoods",1,0);Profile.port(q,"job",2,0);assert(q.credits==227 and q.completed.ore)
end
print("PASS established stable buyer depth, lower-rep exemption, exact first22 and starter arithmetic")
