-- Deterministic game routes; no arbitrary funds, positions or HP are injected.
-- The profile is cloned only after it has earned real capital through commands.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local function session(p)
    local net=World.network()
    local s=net[p.system]:add(101,"Progression",p,"test")
    local frames=0
    local startClock=mockTime
    local function step()
        frames+=1
        mockTime=startClock+math.floor(frames/30)
        for _,w in pairs(net) do w:step(1/30) w.effects={} end
        return s.mode~="down"
    end
    local function cmd(key,i) s.world:command(s,key,i) end
    local function go(id)
        local site=s.world.system.byId[id]
        cmd("nav",site.index)
        for _=1,3000 do
            if not s.nav then break end
            assert(step(),"lost route "..id)
        end
        assert(not s.nav and s.mode~="down" and A.near(s.pos,s.world.system)==site,"delivery "..id)
    end
    local function time() return frames/30 end
    return s,step,cmd,go,time
end
local function trade(p,discover)
    local s,step,cmd,go,time=session(p)
    local start=p.credits
    local function cross()
        go("gate") cmd("use") go("port")
        assert(s.mode=="dock")
    end
    cmd("fill",2)
    local outgoing=p.cells
    cmd("launch")
    if discover then go("lab") cmd("use") end
    cross()
    local repair=A.repairQuote(s.stats,s.hp,s.armor,p.credits)
    if repair.total>0 then cmd("repair",repair.total) end
    cmd("sellGoods",2)
    cmd("fill",3)
    local returning=p.silk
    cmd("launch") cross()
    local q=A.repairQuote(s.stats,s.hp,s.armor,p.credits)
    if q.total>0 then cmd("repair",q.total) end
    cmd("sellGoods",3)
    return p.credits-start,time(),outgoing,returning,repair.total+q.total
end
local p=Profile.new()
do
    local s,step,cmd,go,time=session(p)
    if p.job~=2 then if p.job~=0 then cmd("cancel") end cmd("job",2) end
    assert(p.job==2)
    cmd("launch") go("belt")
    cmd("use")
    assert(p.ore==3 and p.progress==3)
    local before=p.ore
    cmd("use")
    assert(p.ore==before,"collection cooldown bypass")
    while mockTime<p.collectAt do assert(step()) end
    cmd("use")
    assert(p.ore==6 and p.progress==6)
    go("port")
    assert(s.mode=="dock")
    cmd("sellGoods",1)
    cmd("job",2)
    assert(p.completed.ore and p.credits==227)
    print(("ore job: 100 -> %d, %.1fs, first affordable: plating only; +3 ore after one more 12s would add36"):format(p.credits,time()))
end
local profit,time,one,two,repair=trade(p,true)
assert(p.credits==227+profit and p.credits>=380)
print(("one trade cycle: profit=%d, %.1fs, %dt/%dt, repair=%d, capital=%d"):format(profit,time,one,two,repair,p.credits))
local earned=Profile.read(p)
local profiles={}
for i=0,#A.modules do
    local q=Profile.read(earned)
    local s,step,cmd,go,time=session(q)
    local start=q.credits
    if i>0 then
        local mod=A.modules[i]
        cmd("upgrade",i)
        assert(q.level[mod.key]==1 and q.credits==start-A.cost(mod,0))
    end
    profiles[i]=Profile.read(q)
    local stats=A.stats(q)
    local cash=q.credits
    local gain,duration,outgoing,returning,repair=trade(q,false)
    print(("%s: reserve=%d, protection=%d, speed=%d, hold=%d, gain=%d/%0.1fs, cargo=%d/%d, repair=%d"):format(i==0 and "no upgrade" or A.modules[i].name,cash,stats.hp+stats.armor+stats.shield,stats.speed,stats.hold,gain,duration,outgoing,returning,repair))
end
-- Two additional ordinary routes give enough capital to exploit full hold.
-- Full-load payback uses unchanged local price spreads, not hypothetical cash.
local q=Profile.read(earned)
trade(q,false)
trade(q,false)
for _,i in ipairs({0,3,5}) do
    local r=Profile.read(q)
    local s,step,cmd=session(r)
    if i>0 then cmd("upgrade",i) end
    local gain,duration,outgoing,returning=trade(r,false)
    print(("continued trade %s: profit=%d, %.1fs, load=%d/%d"):format(i==0 and "none" or A.modules[i].name,gain,duration,outgoing,returning))
end
print("PASS job-to-first-upgrade progression diagnostic")

-- Second ordinary opportunity: complete the initial two-contact contract
-- with the same previously earned money and the chosen first fitting.
-- This is a fixed game-input scenario, not an optimal strategy or live test.
for _,i in ipairs({0,1,2,4}) do
    local q=Profile.read(profiles[i])
    local s,step,cmd,go,time=session(q)
    local cash=q.credits
    local initial=s.hp+s.shield+s.armor
    local low=initial
    cmd("job",1)
    assert(q.job==1)
    cmd("launch") go("rift")
    for tick=1,60*30 do
        if q.progress>=A.jobs[1].goal then break end
        if (tick-1)%15==0 and not s.target then cmd("target") end
        if s.target then
            if (tick-1)%3==0 then s.world:input(s,{.5,0,0,0,false,false,true}) end
        elseif (s.pos-A.byId.rift.pos).Magnitude>A.patrols[1].r-20 and not s.nav then
            cmd("nav",A.byId.rift.index)
        elseif not s.nav then
            s.world:input(s,{0})
        end
        local alive=step()
        low=math.min(low,s.hp+s.shield+s.armor)
        if not alive then break end
    end
    if s.mode=="space" then
        cmd("home")
        for _=1,3000 do
            if s.mode=="dock" or not step() then break end
        end
    end
    if s.mode=="down" then for _=1,135 do step() end end
    assert(s.mode=="dock")
    local repair=A.repairQuote(s.stats,s.hp,s.armor,q.credits)
    if repair.total>0 then cmd("repair",repair.total) end
    cmd("job",1)
    print(("next hunt %s: finished=%s, kills=%d, %.1fs, min=%0.1f/%d, repair=%d, net=%d"):format(i==0 and "none" or A.modules[i].name,tostring(q.completed.hunt==true),q.kills,time(),low,initial,repair.total,q.credits-cash))
end
print("PASS ordinary upgrade profile comparisons (one solo game-input scenario)")
