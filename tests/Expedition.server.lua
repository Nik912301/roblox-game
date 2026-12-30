local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local Http=game:GetService("HttpService")

local function run()
    local net=World.network()
    local legacy=Profile.new()
    legacy.job,legacy.jobId=1,"hunt"
    legacy.beacons,legacy.sail=nil,nil
    local p=Profile.read(legacy)
    assert(not p.sail and p.beacons==0)
    local s=net.nacre:add(20,"Explorer",p,"test")
    local function step(n)
        for _=1,n do
            for _,w in pairs(net) do w:step(1/30) w.effects={} end
        end
    end
    local function cmd(key,i) s.world:command(s,key,i) end
    local function go(goal,manual)
        if manual then cmd("nav",s.world.system.byId[goal].index) else cmd("expedition") end
        assert(s.nav==goal,"wanted "..goal.." got "..tostring(s.nav))
        for _=1,1300 do
            step(1)
            if not s.nav then break end
        end
        assert(not s.nav,"stuck on "..goal)
        if goal~="beacon" then assert(A.near(s.pos,s.world.system).id==goal,goal) end
    end
    local function saved()
        return Profile.read(Http:JSONDecode(Http:JSONEncode(s.p)))
    end
    cmd("report") assert(p.credits==100 and not p.sail)
    go("lab") cmd("use")
    go("gate") cmd("use")
    assert(p.system=="thalas")
    go("arch",true) cmd("use")
    assert(p.system=="thalas","bypassed Jade")
    go("jade") cmd("use")
    go("arch") cmd("use")
    assert(p.system=="rune" and net.rune.players[20]==s and not net.thalas.players[20])
    go("echo",true) cmd("use")
    assert(not p.seen.echo)
    go("amber") cmd("use")
    assert(s.mode=="surface")
    cmd("use") assert(not s.scan,"scan too far")
    for n=1,3 do
        go("beacon")
        cmd("use")
        assert(s.scan)
        if n==1 then
            step(12)
            s.world:input(s,{1})
            step(15)
            assert(not s.scan and p.beacons==0,"scan ignored movement")
            s.world:input(s,{0,0,0,0,true})
            step(25)
            go("beacon") cmd("use")
        end
        step(60)
        cmd("use")
        assert(p.beacons==n-1)
        step(32)
        assert(p.beacons==n and not s.scan,"beacon "..n)
        if n==2 then
            p=saved()
            assert(p.system=="rune" and p.beacons==2 and not p.sail)
            s=net.rune:add(20,"Explorer",p,"test")
            go("amber") cmd("use")
        end
    end
    cmd("use") cmd("home")
    assert(s.mode=="space" and A.near(s.pos,net.rune.system).id=="amber")
    go("echo") cmd("use")
    go("port")
    assert(s.mode=="dock" and p.seen.echo)
    local before=p.credits
    cmd("expedition") cmd("report") cmd("report")
    assert(p.credits==before+A.expeditionReward and p.sail and saved().sail and p.job==1)
    cmd("launch") cmd("nav",2)
    local peak=0
    for _=1,240 do step(1) peak=math.max(peak,s.vel.Magnitude) end
    assert(peak>1.525*s.stats.speed and peak<=A.cruise(s.stats.speed,true)*2.35,"sail envelope")
    step(240)
    cmd("use")
    assert(p.system=="thalas" and A.near(s.pos,net.thalas.system).id=="arch","return gate")
    print("[Journey] PASS server: old profile, gate, interrupt, resume, reward once, speed, return")
end
local ok,msg=xpcall(run,debug.traceback)
if not ok then warn("[Journey] FAIL server "..tostring(msg)) end
