local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local function run()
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
            for system in pairs(A.systems) do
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
    local ship={p=p,stats={hp=150,armor=80},hp=50,armor=30,mode="space"}
    assert(p.ship==1 and Profile.repair(ship)==0,"free starter repairs")
    p.ship=2
    for _,pair in ipairs({{0,0},{40,10},{200,43}}) do
        p.credits=pair[1]
        assert(Profile.repair(ship)==pair[2])
    end
    print("[Economy] PASS provenance, mail, repairs")
    p=Profile.new()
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
