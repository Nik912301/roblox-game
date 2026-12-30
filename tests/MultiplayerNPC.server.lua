local A=require(game.ReplicatedStorage.Perigee.Atlas)
local World=require(script.Parent.World)
local Profile=require(script.Parent.Profile)
local Combat=require(script.Parent.Combat)
local V=Vector3.new
local function live(w)
    local n=0
    for _,e in ipairs(w.enemies) do
        if e.hp>0 and A.patrols[e.spec.zone].optional then n+=1 end
    end
    return n
end
local function tick(w,n)
    for _=1,n do
        local before={}
        for i,e in ipairs(w.enemies) do before[i]=e.hp>0 end
        w:step(.1)
        for i,e in ipairs(w.enemies) do
            if e.hp>0 and not before[i] then
                for _,s in pairs(w.players) do
                    if s.mode=="space" then assert((s.pos-e.pos).Magnitude>=3050,"NPC spawned close") end
                end
            end
        end
    end
end
local zone=A.patrols[5]
for index,n in ipairs({1,2,4,8}) do
    local w=World.new("nacre")
    local pilots={}
    for i=1,n do
        local p=Profile.new()
        local s=w:add(i,"Fleet",p,"test")
        w:command(s,"launch")
        s.pos,s.vel=V(i*40,0,-115),Vector3.zero
        s.grace=10000
        pilots[i]=s
    end
    tick(w,20)
    assert(live(w)==0,"protected pilots spawned optional NPC")
    for i,s in ipairs(pilots) do
        local angle=i*2*math.pi/n
        s.pos,s.vel=zone.pos+V(math.cos(angle)*360,80,math.sin(angle)*360),Vector3.zero
    end
    tick(w,460)
    local count=live(w)
    assert(count==({2,3,5,8})[index],"wrong scaled count: "..count.." players="..n)
    assert(count<=A.optionalCap(n))
    if n==2 then
        local reserve
        for _,e in ipairs(w.enemies) do if e.hp>0 and e.spec.reserve then reserve=e break end end
        assert(reserve and reserve.spec.bountyKey)
        local old=w.enemies[reserve.spec.bountyKey]
        local pilot=pilots[1]
        local function finish(e)
            -- Exercise the existing in-game server input and reward path;
            -- shorten the synthetic fight while leaving the bounty code real.
            e.hp,e.shield,e.armor=e.spec.hp,e.spec.shield,e.spec.armor
            e.pos=pilot.pos+V(0,0,40)
            pilot.dir=Vector3.zAxis
            for _=1,100 do
                if e.hp<=0 then break end
                pilot.fire,pilot.energy=0,100
                w:input(pilot,{0,0,0,0,false,false,true})
                Combat.fire(w,pilot)
            end
            w:input(pilot,{})
            assert(e.hp==0)
        end
        local cash=pilot.p.credits
        finish(reserve)
        assert(pilot.p.credits==cash+reserve.spec.reward)
        cash=pilot.p.credits
        finish(old)
        assert(pilot.p.credits==cash,"duplicate bounty via reserve")
        local saved=Profile.read(pilot.p)
        assert(saved.bounties[tostring(reserve.spec.bountyKey)]>os.time())
        tick(w,350)
        assert(reserve.hp==0 and old.hp==0,"repeat wave while players remain")
    end
    for i,s in ipairs(pilots) do if i>1 then w:dock(s) end end
    tick(w,20)
    for _,e in ipairs(w.enemies) do
        if e.hp>0 and e.spec.reserve then assert(e.leaving,"unneeded reserves did not retire") end
    end
    w:dock(pilots[1])
    tick(w,130)
    assert(live(w)==0,"failed to clean empty sectors")
    print("PASS multiplayer pilots="..n.." enemies="..count.." system cap="..A.optionalCap(n))
end

-- Simultaneous fleets in different sectors still share one bounded budget.
do
    local w=World.new("nacre")
    for i=1,8 do
        local s=w:add(i,"Fleet",Profile.new(),"test")
        w:command(s,"launch")
        local zone=A.patrols[i<=4 and 6 or 7]
        s.pos,s.vel=zone.pos+V((i%4-1.5)*150,80,100),Vector3.zero
        s.grace=10000
    end
    for _=1,460 do w:step(.1) assert(live(w)<=14) end
    assert(live(w)>=12)
    print("PASS shared system capacity "..live(w).."/14")
end

-- Oversubscribed case: each of the three active sectors receives its original
-- crew plus two reinforcement seats, not six seats for the first sector.
do
    local w=World.new("nacre")
    for i=1,12 do
        local s=w:add(i,"Fleet",Profile.new(),"test")
        w:command(s,"launch")
        local zone=A.patrols[5+math.floor((i-1)/4)]
        s.pos,s.vel=zone.pos+V((i%4-1.5)*150,80,100),Vector3.zero
        s.grace=10000
    end
    for _=1,460 do w:step(.1) assert(live(w)<=14) end
    local reserve={}
    for _,e in ipairs(w.enemies) do
        if e.hp>0 and e.spec.reserve then reserve[e.spec.zone]=(reserve[e.spec.zone] or 0)+1 end
    end
    assert(live(w)==14)
    for id=5,7 do assert(reserve[id]==2) end
    print("PASS oversubscribed capacity 14/14, reserves 2+2+2")
end
