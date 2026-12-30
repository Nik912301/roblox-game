local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local function run()
    -- Trading is defined only for the three markets. Do not feed a
    -- marketClosed region to the price helpers or skip an original market.
    local markets={nacre=true,thalas=true,rune=true}
    for id in pairs(markets) do
        assert(A.systems[id] and not A.systems[id].marketClosed,"missing market "..id)
    end
    local raid=A.raid
    local hasRaid=raid and raid.enabled
    for id in pairs(A.systems) do
        assert(markets[id] or (A.settlement.enabled and id==A.settlement.system)
            or (hasRaid and id==raid.system and id=="cinderReach"),"unclassified market "..id)
    end
    if A.settlement.enabled then
        local id=A.settlement.system
        local region=assert(A.systems[id])
        assert(region.marketClosed and region.byId.port,"new port must not trade")
        for _,good in ipairs(A.goods) do
            local prices=region.market[good.key]
            assert(prices[1]==0 and prices[2]==0,"no local buy/sell price")
        end
        local attempts=0
        for _,rep in ipairs({0,8}) do
            for hull=1,#A.ships do
                local q=Profile.new()
                q.sail,q.seen.lab,q.seen.jade,q.seen.echo,q.beacons=true,true,true,true,#A.beacons
                q.chapter2.done={C01=true,C02=true,C03=true}
                q.ship,q.owned[tostring(hull)],q.rep["Артель"]=hull,true,rep
                q.credits,q.ore,q.cells,q.silk=30000,1,1,1
                local buy=A.marketQuote(q,2,0)
                local sale=A.saleArgument(q,3,0)
                q.system=id
                assert(A.settlementAccess(q))
                local w=World.new(id)
                local pilot=w:add(15,"MarketCheck",q,"test")
                assert(pilot.mode=="dock" and q.system==id)
                pilot.port=function() error("closed port dispatched an account action") end
                for _,input in ipairs({{"buy",2},{"fill",3},{"sellGoods",2},{"sell",1},
                    {"buy",buy},{"fill",buy},{"sellGoods",sale}}) do
                    local seq=pilot.seq
                    w:command(pilot,input[1],input[2])
                    assert(pilot.seq==seq,"closed port did not ignore market command")
                    local reason=Profile.port(q,input[1],input[2],0)
                    assert(reason=="В поселении нет обычного рынка или верфи","closed market profile guard")
                    assert(q.credits==30000 and q.ore==1 and q.cells==1 and q.silk==1)
                    attempts+=1
                end
            end
        end
        assert(attempts==70)
        print("[Economy] PASS closed Outlands market: 5 hulls, 2 reputations, 70 raw and stale quote checks")
    else
        assert(A.systems[A.settlement.system]==nil)
    end
    -- Keep all three market checks and the Outlands checks above independent.
    if hasRaid then
        local id=raid.system
        assert(id=="cinderReach" and A.settlement.enabled and not markets[id])
        local region=assert(A.systems[id])
        assert(region.marketClosed and region.byId.port,"raid port must not trade")
        for _,good in ipairs(A.goods) do
            local prices=region.market[good.key]
            assert(prices[1]==0 and prices[2]==0,"no local buy/sell price")
        end
        local attempts=0
        for _,rep in ipairs({0,8}) do
            for hull=1,#A.ships do
                local q=Profile.new()
                q.sail,q.seen.lab,q.seen.jade,q.seen.echo,q.beacons=true,true,true,true,#A.beacons
                q.chapter2.choice="artel"
                for i=1,10 do q.chapter2.done[string.format("C%02d",i)]=true end
                q.ship,q.owned[tostring(hull)],q.rep["Артель"]=hull,true,rep
                q.credits,q.ore,q.cells,q.silk=30000,1,1,1
                local buy,sale=A.marketQuote(q,2,0),A.saleArgument(q,3,0)
                q.system=id
                assert(A.raidAccess(q))
                local w=World.new(id)
                local pilot=w:add(16,"RaidMarketCheck",q,"test")
                assert(pilot.mode=="dock" and q.system==id)
                pilot.port=function() error("raid port dispatched market command") end
                for _,input in ipairs({{"buy",2},{"fill",3},{"sellGoods",2},{"sell",1},
                    {"buy",buy},{"fill",buy},{"sellGoods",sale}}) do
                    local seq=pilot.seq
                    w:command(pilot,input[1],input[2])
                    assert(pilot.seq==seq,"raid market command reached account")
                    assert(Profile.port(q,input[1],input[2],0)=="В поселении нет обычного рынка или верфи")
                    assert(q.credits==30000 and q.ore==1 and q.cells==1 and q.silk==1 and Profile.raidCount(q)==0)
                    attempts+=1
                end
            end
        end
        assert(attempts==70)
        print("[Economy] PASS closed Cinder market: 5 hulls, 2 reputations, 70 raw and stale quote checks")
    else
        assert(A.systems.cinderReach==nil)
    end
    local p=Profile.new()
    local function port(cmd,n) Profile.port(p,cmd,n) end
    local function enter(id) p.system,p.crossed=id,true end
    local milestones={[1]=210,[4]=860,[6]=1340,[10]=2300,[17]=3980,[21]=4940}
    for i=1,21 do
        port("fill",2)
        if i==1 then p.credits+=A.discoveries.lab p.seen.lab=true end
        enter("thalas")
        p=Profile.read(p)
        port("sellGoods",2) port("sellGoods",2)
        port("fill",3)
        enter("nacre")
        port("sellGoods",3)
        assert(not milestones[i] or p.credits==milestones[i],"loop "..i.." got "..p.credits)
        assert(p.rep["Артель"]==2*i)
    end
    local old=Profile.new()
    old.version,old.owned["4"],old.ship,old.silk=1,true,4,50
    old.job,old.progress,old.completed=2,3,nil
    p=Profile.read(old)
    assert(p.jobId=="ore" and p.progress==3 and A.stats(p).hold==50 and p.silk==50)
    port("sellGoods",3) assert(A.stats(p).hold==40)
    print("[Economy] PASS 21 starter loops, migration and capacity")
    -- Non-transport hulls retain first-route prices even at reputation 8;
    -- the slow dedicated freighter has a distinct purchasing advantage.
    for id=1,#A.ships do
        for _,rep in ipairs({0,8}) do
            local q=Profile.new()
            q.ship,q.owned[tostring(id)],q.rep["Артель"]=id,true,rep
            assert(A.freightDiscount(q)==(id==4 and (rep==8 and 10 or 5) or 0))
            for system in pairs(markets) do
                q.system=system
                for _,good in ipairs(A.goods) do
                    local buy,sell=A.prices(q,good.key)
                    assert(buy==0 or buy>sell,"No local buy/sell arbitrage")
                end
            end
        end
    end
    local function haul(mod)
        local q=Profile.new()
        q.ship,q.owned["4"],q.credits,q.rep["Артель"]=4,true,5000,8
        if mod then Profile.port(q,"special",4) end
        q=Profile.read(q)
        local before=q.credits
        local n=mod and 50 or 40
        assert(A.stats(q).hold==n and A.stats(q).speed==(mod and 72 or 78))
        Profile.port(q,"fill",2)
        assert(q.cells==n and q.credits==before-27*n)
        q.system,q.crossed="thalas",true
        Profile.port(q,"sellGoods",2)
        Profile.port(q,"fill",3)
        assert(q.silk==n and q.credits==before+13*n-25*n)
        q.system,q.crossed="nacre",true
        Profile.port(q,"sellGoods",3)
        assert(q.credits-before==25*n and A.cargo(q)==0)
        return q.credits-before
    end
    assert(haul(false)==1000 and haul(true)==1250)
    print("[Economy] PASS all hulls/markets: rates, no local arbitrage, freighter module and saved cargo")
    -- The advanced regional market is unlocked only after the third system
    -- and trade reputation. No save mutation is required for changing prices.
    local Chapter=require(game.ReplicatedStorage.Perigee.Chapter)
    local function trader(hull)
        local q=Profile.new()
        q.ship,q.owned[tostring(hull)]=hull,true
        q.seen.lab,q.seen.jade,q.rep["Артель"],q.credits=true,true,8,5000
        return q
    end
    for id in pairs(markets) do
        for _,good in ipairs(A.goods) do
            local minBuy,maxSell,states=math.huge,0,{}
            for i=0,5 do
                local t=i*A.marketPeriod
                local q=trader(4) q.system=id
                local buy,sell=A.prices(q,good.key,nil,t)
                local peer=trader(4) peer.system=id
                assert(A.marketStatus(q,good.key,id,t)==A.marketStatus(peer,good.key,id,t))
                states[A.marketStatus(q,good.key,id,t)]=true
                if buy>0 then minBuy=math.min(minBuy,buy) end
                maxSell=math.max(maxSell,sell)
                for _,hull in ipairs({1,2,3,5}) do
                    local other=trader(hull) other.system=id
                    local b,s=A.prices(other,good.key,nil,t)
                    assert(s==sell and b>=buy)
                end
                local qb,qs=A.prices(q,good.key,nil,t+6*A.marketPeriod)
                assert(buy==qb and sell==qs,"Repeatable hourly cycle")
            end
            assert(states["избыток"] and states["норма"] and states["дефицит"])
            if good.key~="ore" then assert(minBuy>maxSell,"Cross-phase arbitrage") end
        end
    end
    -- Worst-case round-trip margins remain positive across a phase change.
    for i=0,5 do for j=0,5 do
        local q=trader(1)
        local c=A.prices(q,"cells",nil,i*A.marketPeriod)
        q.system="thalas"
        local s,sell=A.prices(q,"silk",nil,j*A.marketPeriod)
        local _,cellSale=A.prices(q,"cells",nil,j*A.marketPeriod)
        q.system="nacre"
        local _,silkSale=A.prices(q,"silk",nil,i*A.marketPeriod)
        assert(cellSale>c and silkSale>s)
    end end
    local q=trader(4)
    local t=A.marketPeriod-1
    local quote=A.marketQuote(q,2,t)
    local displayed=A.prices(q,"cells",nil,t)
    local start=q.credits
    local rejected=Profile.port(q,"buy",quote,t+1)
    assert(rejected=="Цена изменилась  /  обновите рынок" and q.credits==start and q.cells==0)
    -- Two clients see the same server schedule but keep separate balances.
    local r=Profile.read(q)
    assert(A.marketQuote(r,2,t)==quote and A.prices(r,"cells",nil,t)==displayed)
    Profile.port(q,"buy",quote,t)
    assert(q.credits==start-displayed and q.cells==1 and q.lots.cells[1].cost==displayed and r.credits==start)
    q=Profile.read(q)
    assert(q.cells==1 and q.credits==start-displayed and q.seen.jade and q.rep["Артель"]==8)
    assert(q.lots.cells[1].cost==displayed and A.marketPhase(q,t+1)==1)
    local oldSell=A.marketQuote(q,2,t)
    rejected=Profile.port(q,"sellGoods",oldSell,t+1)
    assert(rejected=="Цена изменилась  /  обновите рынок" and q.cells==1 and q.credits==start-displayed)
    local _,sale=A.prices(q,"cells",nil,t+1)
    Profile.port(q,"sellGoods",A.marketQuote(q,2,t+1),t+1)
    assert(q.cells==0 and q.credits==start-displayed+sale)
    local before=Chapter.invoice(q)
    assert(before==58 and Chapter.invoice(r)==58,"Story invoice stays fixed")
    r.seen.jade=false
    assert(A.marketPhase(r,t)==-1 and A.marketPhase(r,t+1)==-1)
    r.seen.jade=true r.rep["Артель"]=7
    assert(A.marketPhase(r,t)==-1)
    -- Same phase but different freighter class: stale quotes still rejected.
    local cheap=A.marketQuote(q,2,t)
    q.ship=1
    assert(not A.marketIndex(q,cheap,t))
    print("[Economy] PASS six regional market phases, cross-phase spreads, stale quotes, saves and fixed invoices")
    -- A quote identifies the entire market, not merely the hour/ship class.
    -- Moving to another port with the same phase must not spend that quote.
    local regional=Profile.new()
    regional.seen.lab=true
    regional.credits=500
    local oldQuote=A.marketQuote(regional,2,0)
    local oldPrice=A.prices(regional,"cells",nil,0)
    regional.system="thalas"
    local newPrice=A.prices(regional,"cells",nil,0)
    assert(oldPrice==30 and newPrice==49)
    local before=regional.credits
    local reject=Profile.port(regional,"buy",oldQuote,0)
    assert(reject=="Цена изменилась  /  обновите рынок" and regional.credits==before and regional.cells==0,
        "Cross-port quote mispriced purchase: "..tostring(reject).." cash="..regional.credits)
    Profile.loadCargo(regional,"cells",1,newPrice)
    reject=Profile.port(regional,"sellGoods",oldQuote,0)
    assert(reject=="Цена изменилась  /  обновите рынок" and regional.credits==before and regional.cells==1)
    reject=Profile.port(regional,"fill",oldQuote,0)
    assert(reject=="Цена изменилась  /  обновите рынок" and regional.credits==before and regional.cells==1)
    local localQuote=A.marketQuote(regional,2,0)
    assert(localQuote~=oldQuote and A.marketIndex(regional,localQuote,0)==2)
    -- The extended numeric quote must survive the real command gate, only
    -- market commands are allowed to use that wider range.
    local portWorld=World.new("thalas")
    local pilot=portWorld:add(888,"Regional quote",regional,"test")
    portWorld:command(pilot,"buy",oldQuote)
    assert(regional.credits==before and regional.cells==1)
    portWorld:command(pilot,"buy",localQuote)
    assert(regional.credits==before-newPrice and regional.cells==2)
    portWorld:command(pilot,"ship",localQuote)
    assert(regional.ship==1)
    print("[Economy] PASS stale cross-port buy/fill/sell, live quote through dock command gate")
    p=Profile.new()
    p.ore=6 p.crossed=true
    port("sellGoods",1)
    assert(p.rep["Артель"]==0 and p.credits==172)
    Profile.loadCargo(p,"cells",3,30)
    Profile.loadCargo(p,"silk",3,27)
    enter("rune")
    port("sellGoods",2) port("sellGoods",3)
    assert(p.rep["Артель"]==1)
    local cash=p.credits
    port("mail") port("mail")
    enter("thalas") port("mail") port("mail")
    enter("rune") port("mail")
    assert(p.credits==cash+45 and not p.mail)
    do
        local W=require(game.ReplicatedStorage.Perigee.World)
        local q=Profile.new()
        local w=W.new(q.system)
        local s=w:add(901,"Repair",q,"session")
        assert(s.hp==78 and s.armor==0)
        w:command(s,"launch")
        s.hp=12
        w:command(s,"repair",66)
        assert(s.hp==12 and q.credits==100,"reject undocked repairs")
        w:dock(s)
        assert(s.hp==20 and s.shield==28 and s.energy==100 and q.credits==100)
        w:command(s,"launch") w:dock(s)
        assert(s.hp==20 and q.credits==100,"repeated dock cannot heal above the floor")
        w:command(s,"repair",1)
        assert(s.hp==20 and q.credits==100,"reject stale price")
        w:command(s,"repair",58)
        assert(s.hp==78 and q.credits==42,"full repair")
        w:command(s,"repair",58)
        assert(s.hp==78 and q.credits==42,"duplicate cannot charge")
        q.owned["4"]=true
        w:command(s,"ship",4)
        w:command(s,"launch")
        s.hp=100 s.armor=11 s.shield=0 s.energy=5
        w:dock(s)
        assert(s.hp==100 and s.armor==11 and s.shield==s.stats.shield and s.energy==100 and q.credits==42)
        q.credits=10
        w:command(s,"repair",10)
        assert(s.hp==110 and s.armor==11 and q.credits==0,"partial hull repair")
        w:command(s,"repair",10)
        assert(s.hp==110 and s.armor==11 and q.credits==0)
        w:command(s,"ship",1) w:command(s,"ship",4)
        assert(s.hp==110 and s.armor==11,"swapping hulls cannot repair damage")
        local saved=Profile.read(q)
        local restored=W.new(saved.system):add(902,"Reload",saved,"session")
        assert(restored.hp==110 and restored.armor==11,"damage persists through profile")
        s.hp=s.stats.hp-.5 s.armor=s.stats.armor-1.5 q.credits=3
        w:command(s,"repair",3)
        assert(s.hp==s.stats.hp and s.armor==s.stats.armor and q.credits==0,"round and clamp fractional HP")
        w:command(s,"launch")
        s.hp,s.armor=0,0 s.mode="down"
        w:dock(s)
        assert(s.hp==math.ceil(s.stats.hp*.25) and s.armor==0 and q.credits==0,"emergency recovery only")
    end
    print("[Economy] PASS provenance, mail, repairs")
    p=Profile.new()
    port("cancel",2) port("job",1)
    Profile.progress(p,"hunt",1,1)
    p=Profile.read(p)
    Profile.progress(p,"hunt",1,1)
    assert(p.progress==1)
    Profile.progress(p,"hunt",1,2)
    port("job",1) port("job",1)
    assert(p.credits==195 and p.completed.hunt)
    local w=World.new()
    local s=w:add(37,"QA",p,"test")
    port("job",2) port("job",2) assert(p.credits==195)
    w:command(s,"launch") s.pos=A.byId.belt.pos
    w:command(s,"use") w:command(s,"use")
    assert(p.ore==3 and p.progress==3 and Profile.read(p).collectAt>=os.time()+11)
    p.collectAt=0 w:command(s,"use")
    w:dock(s) port("job",2) port("job",2)
    assert(p.credits==250 and p.completed.ore)
    port("job",3)
    w:command(s,"launch") s.pos=A.byId.ice.pos w:command(s,"use")
    for i=1,2 do
        s.nextScan=0
        s.pos=A.surface+A.samples[i]
        w:command(s,"use")
    end
    assert(p.credits==250 and p.progress==1)
    w:command(s,"home") w:dock(s) port("job",3) port("job",3)
    assert(p.credits==315 and p.completed.scan)
    p.seen.lab,p.seen.jade,p.seen.echo,p.beacons=true,true,true,3
    enter("rune") port("report") port("report") port("record",1)
    assert(p.credits==495 and p.sail and not p.ending)
    for n=1,2 do
        local copy=Profile.read(p)
        copy.system="nacre"
        Profile.port(copy,"record",n)
        copy=Profile.read(copy)
        Profile.port(copy,"record",3-n)
        assert(copy.completed.return_log and copy.credits==585 and copy.ending==(n==1 and "public" or "private"))
    end
    print("[Economy] PASS distinct events, saved cooldown, one-time jobs, two endings")
end
local ok,msg=xpcall(run,debug.traceback)
if not ok then warn("[Economy] FAIL "..tostring(msg)) end
