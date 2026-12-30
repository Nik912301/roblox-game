local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local function run()
    local p=Profile.new()
    local function port(cmd,n) Profile.port(p,cmd,n) end
    local function enter(id) p.system,p.crossed=id,true end
    local milestones={[1]=210,[4]=860,[6]=1388,[10]=2444,[17]=4292,[21]=5348}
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
    print("[Economy] PASS 21 loops, migration, capacity and discount")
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
