-- Run against the same World, flight controller and profile as the place.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local field=require(game.ReplicatedStorage.Perigee.DebrisField)
local World=require(script.Parent.World)
local Profile=require(script.Parent.Profile)
local Combat=require(script.Parent.Combat)
local V=Vector3.new
local function launch(id)
    local p=Profile.new()
    p.ship=id or 1
    p.owned[tostring(p.ship)]=true
    local w=World.new()
    local s=w:add(11,"One",p,"test")
    w:command(s,"launch")
    return w,s,p
end
local function tick(w,n)
    for _=1,n do w:step(1/30) end
end
do
    local w,s,p=launch()
    assert(s.shield==28 and s.stats.gun==10 and s.ammo==0 and s.stats.hp==78 and s.armor==0)
    p.credits=5000
    w:dock(s)
    w:command(s,"upgrade",6)
    w:command(s,"special",3)
    assert(p.credits==5000 and not p.special["3"] and s.ammo==0)
    w:command(s,"upgrade",1)
    w:command(s,"upgrade",1)
    assert(p.credits==4760 and p.level.gun==1 and A.loadout(p)==10000)
    p.level.gun=4
    w:command(s,"launch")
    assert(s.stats.gun==15 and p.level.gun==4)
    for _,id in ipairs({1,4}) do
        p.ship=id
        w:dock(s)
        w:command(s,"launch")
        assert(s.ammo==0)
        s.ammo=99
        w:command(s,"rocket")
        assert(s.ammo==0 and #w.missiles==0)
    end
    p.ship=2
    w:dock(s)
    assert(s.ammo==4 and s.stats.gun==40)
    for _,id in ipairs({3,4,5}) do
        p.ship,p.owned[tostring(id)],p.credits=id,true,1000
        w:dock(s)
        w:command(s,"special",id)
        w:command(s,"special",id)
        assert(A.loadout(p)>=100000 and p.credits==1000-A.special[id].price)
        local loaded=Profile.read(p)
        local spec=A.stats(loaded)
        if id==3 then assert(A.duration(loaded,A.signals[4])==4)
        elseif id==4 then assert(spec.hold==44 and spec.speed==72)
        else assert(spec.armor==230 and spec.speed==122) end
    end
    local legacy=Profile.new()
    legacy.ship,legacy.owned["5"],legacy.silk=5,true,18
    legacy=Profile.read(legacy)
    assert(legacy.silk==18 and A.stats(legacy).hold==18)
    Profile.port(legacy,"sellGoods",3)
    assert(A.stats(legacy).hold==14)
    print("PASS 5 hulls, slot caps, forged actions, 3 special modules, saved cargo")
end
do
    local w,s,p=launch()
    -- Light hulls launch bare; transport and heavy combat retain built-in armor.
    for id,base in ipairs({0,0,0,120,175}) do
        local q=Profile.new()
        q.ship=id
        assert(A.stats(q).armor==base)
    end
    assert(s.stats.armor==0 and s.stats.hp==78 and s.armor==0)
    p.credits=500
    w:command(s,"upgrade",4) -- Rejected outside port, even if affordable.
    assert(p.level.hp==0 and p.credits==500 and s.armor==0)
    w:dock(s)
    w:command(s,"upgrade",4)
    assert(p.credits==280 and p.level.hp==1 and s.stats.hp==102 and s.stats.armor==16 and s.armor==16)
    w:command(s,"upgrade",4) -- Starter cap remains one.
    assert(p.credits==280 and p.level.hp==1 and A.loadout(p)==10)
    local restored=Profile.read(p)
    assert(A.stats(restored).armor==16 and A.stats(restored).hp==102)
    restored.level.hp=4
    assert(A.stats(restored).armor==16) -- Persisted higher level is clipped to hull cap.
    restored.ship=2
    assert(A.stats(restored).armor==32 and A.stats(restored).hp==138)
    restored.ship=5
    restored.special["5"]=true
    assert(A.stats(restored).armor==278 and A.stats(restored).hp==300)
    print("PASS distinct armor progression: zero light hulls, paid plating, caps, save")
end
do
    local w,s,p=launch()
    s.shield=1
    w:command(s,"power")
    w:command(s,"power")
    assert(s.shield==1 and s.power==2)
    tick(w,30)
    assert(math.abs(s.shield-16)<.001 and w:snapshot(s).switchIn==7)
    tick(w,212)
    w:command(s,"power")
    assert(s.power==3)
    w:input(s,{1})
    local speed=s.vel.Magnitude
    w:step(1/30)
    assert(math.abs(s.vel.Magnitude-speed-(164-speed)*(1-math.exp(-1.8*1.2/30)))<.001)
    for i,cost in ipairs({4,5,5,3}) do
        s.energy,s.power,s.fire=60,i,0
        w:input(s,{0,0,0,0,false,false,true})
        Combat.fire(w,s)
        assert(s.energy==60-cost)
    end
    p.ship=2
    w:dock(s)
    assert(s.power==1)
    print("PASS power: acceleration, regeneration, cost, cooldown and hull reset")
end
do
    local w,s,p=launch()
    for _,id in ipairs({"lab","gate","belt","ice"}) do
        for j=0,40 do
            s.pos=A.byId[id].pos*(j/40)
            assert(A.protected(w.system,s.pos))
        end
    end
    local zone=A.patrols[1]
    local start=zone.pos+V(0,0,1940)
    assert(not A.warning(p,start,V(0,0,-300),3600))
    p.ship=3
    assert(A.warning(p,start,V(0,0,-300),3600))
    p.ship=1
    s.pos,s.vel=V(0,0,-570),Vector3.zero
    tick(w,35)
    assert(#w:contacts()==1 and w:snapshot(s).safe)
    local other=w:add(21,"Two",Profile.new(),"test")
    w:command(other,"launch")
    other.pos,other.vel=A.enemies[1].home+Vector3.yAxis*3200,Vector3.zero
    s.pos=zone.pos+V(0,0,290)
    tick(w,1)
    local e=w.enemies[1]
    assert(e.hp>0 and e.inbound and w.enemies[2].hp==0)
    assert((e.pos-s.pos).Magnitude>=3050 and (e.pos-other.pos).Magnitude>=3050)
    local first=e.pos
    tick(w,85)
    assert((e.pos-e.spec.home).Magnitude<(first-e.spec.home).Magnitude and s.shield==28)
    w:dock(other)
    w:dock(s)
    tick(w,365)
    assert(w.enemies[1].hp==0 and #w:contacts()==0)
    print("PASS safe lanes, 4/6 s warnings, two observers, inbound distance and cleanup")
end
do
    local w,s,p=launch()
    s.pos,s.vel=A.byId.rift.pos+V(0,0,290),Vector3.zero
    tick(w,1)
    local other=w:add(20,"Two",Profile.new(),"test")
    local function finish(i)
        local e=w.enemies[i]
        assert(e.hp>0)
        e.hit,e.hp,e.shield,e.armor=w.time,1,0,0
        e.pos=s.pos+s.dir*55
        e.attackers[other]=w.time
        s.fire=0
        w:input(s,{0,0,0,0,false,false,true})
        Combat.fire(w,s)
        w:input(s,{})
        assert(e.cleared)
    end
    finish(1)
    assert(p.progress==1 and p.credits==115 and other.p.credits==115)
    tick(w,232)
    assert(w.enemies[2].hp==0)
    tick(w,12)
    finish(2)
    assert(p.progress==2 and p.credits+other.p.credits==270)
    tick(w,990)
    assert(w.enemies[1].hp==0 and w.enemies[2].hp==0)
    p=Profile.read(p)
    s.p=p
    w:dock(s)
    tick(w,365)
    w:command(s,"launch")
    s.pos,s.vel=A.byId.rift.pos,Vector3.zero
    tick(w,1)
    finish(1)
    assert(p.credits==135 and p.progress==2)
    w:dock(s)
    w:command(s,"job",1)
    w:command(s,"job",1)
    assert(p.credits==230 and p.completed.hunt)
    print("PASS staggered waves, shared budget, cooldown after reload, distinct hunt and one payout")
end
do
    local w,s,p=launch()
    w:command(s,"find",1)
    assert(p.credits==100)
    s.pos,s.vel=A.byId.beltOuter.pos+V(0,0,126),Vector3.zero
    w:command(s,"use")
    tick(w,1)
    assert(w.enemies[4].hp>0 and w.enemies[5].hp==0 and s.research)
    s.pos+=V(0,0,300)
    tick(w,1)
    assert(not s.research and p.credits==100)
    s.pos-=V(0,0,300)
    -- A bare hull has no armor to repair. Salvage must not create it.
    assert(s.stats.armor==0 and s.armor==0)
    w:command(s,"use")
    tick(w,121)
    assert(w:snapshot(s).research==1)
    w:command(s,"use")
    w:command(s,"use")
    assert(s.armor==0 and p.credits==120 and Profile.read(p).survey.found.beltOuter)
    tick(w,650)
    assert(w.enemies[4].leaving)
    local r=Profile.new()
    assert(not A.available(A.signals[4],3599) and A.available(A.signals[4],3600))
    assert(not Profile.find(r,4,"space",A.signals[4].pos,3599))
    for _,i in ipairs({4,3,2,1}) do
        local pos=A.signals[i].pos
        Profile.find(r,i,"space",pos,3600)
        r=Profile.read(r)
        Profile.find(r,i,"space",pos,3601)
    end
    assert(r.credits==160 and r.survey.coupon and r.relic and r.survey.paid==60)
    Profile.find(r,1,"space",A.signals[1].pos,4500)
    assert(r.credits==170 and r.survey.paid==10)
    r.owned["3"],r.ship,r.credits=true,3,500
    Profile.port(r,"special",3)
    assert(r.credits==240 and not r.survey.coupon)
    print("PASS timed survey, abort, salvage, 60 cap, anomaly windows, logs, voucher and replay")
end
do
    local total=0
    for id,group in pairs(field) do
        assert(#group>0)
        total+=#group
        local sites=A.systems[id].sites
        for _,rock in ipairs(group) do
            for i,a in ipairs(sites) do
                for j=1,i-1 do
                    local b=sites[j]
                    local d=rock.pos-a.pos
                    local axis=b.pos-a.pos
                    local t=math.clamp(d:Dot(axis)/axis:Dot(axis),0,1)
                    assert((d-axis*t).Magnitude>350+rock.size*.7)
                end
            end
        end
    end
    print(("PASS %d rocks and wreck fragments, protected lanes in 3 systems"):format(total))
end

-- Pirate groups are additional to story contacts, never a new mandatory quest.
do
    local allZones,allSlots,roles=0,0,{}
    for _,z in ipairs(A.patrols) do
        if z.optional then
            allZones+=1
            local sys=A.systems[z.system]
            assert(sys.courses[z.site.index]==z.site and sys.byId[z.id]==z.site)
            assert(not A.protected(sys,z.pos))
            if sys.peaceful then
                for i,site in ipairs(sys.sites) do
                    for j=1,i-1 do
                        for k=0,10 do assert(A.protected(sys,site.pos:Lerp(sys.sites[j].pos,k/10))) end
                    end
                end
            end
        end
    end
    for i,e in ipairs(A.enemies) do
        if A.patrols[e.zone].optional then
            allSlots+=1
            roles[e.role]=true
            assert(e.cooldown==900 and e.variant and e.leader<=i and e.home.Magnitude<A.systems[A.patrols[e.zone].system].edge)
        end
    end
    assert(allZones==7 and allSlots==18 and roles.interceptor and roles.raider and roles.warden and roles.ambusher)
    for _,id in ipairs({"nacre","thalas","rune"}) do
        local w=World.new(id)
        local p=Profile.new()
        p.system=id
        local s=w:add(51,"PirateQA",p,"test")
        w:command(s,"launch")
        tick(w,30)
        for _,e in ipairs(w.enemies) do assert(e.hp==0) end
        local zone
        for _,z in ipairs(A.patrols) do if z.optional and z.system==id then zone=z break end end
        assert(zone)
        s.pos,s.vel=zone.pos+V(0,0,100),Vector3.zero
        local name,inside,risk=A.warning(p,s.pos,s.vel,3600)
        assert(name==zone.name and inside and risk==zone.risk)
        assert(not A.protected(w.system,s.pos))
        tick(w,1)
        local active=0
        for _,e in ipairs(w.enemies) do
            if e.hp>0 and A.patrols[e.spec.zone].optional then
                active+=1
                assert(A.patrols[e.spec.zone].system==id and (s.pos-e.pos).Magnitude>=3050)
            end
        end
        assert(active>=1 and active<=A.optionalEncounterCap)
        tick(w,160)
        local ships,seen=0,{}
        for _,e in ipairs(w.enemies) do
            if e.hp>0 and e.spec.zone==table.find(A.patrols,zone) then ships+=1 seen[e.spec.role]=true end
        end
        assert(ships>=2 and ships<=3)
        assert((seen.interceptor or seen.ambusher or seen.warden))
        w:dock(s)
        tick(w,365)
        for _,e in ipairs(w.enemies) do assert(e.hp==0) end
    end
    local w=World.new("nacre")
    local slots={}
    for i,z in ipairs(A.patrols) do
        if z.optional and z.system==w.system.id then
            local p=Profile.new()
            local s=w:add(60+i,"Crowd",p,"test")
            w:command(s,"launch")
            s.pos,s.vel=z.pos+V(0,0,180),Vector3.zero
            table.insert(slots,s)
        end
    end
    tick(w,320)
    local live=0
    for _,e in ipairs(w.enemies) do
        if e.hp>0 and A.patrols[e.spec.zone].optional then live+=1 end
    end
    assert(live==A.optionalEncounterCap)
    local p=Profile.new()
    p.bounties["6"]=os.time()+800
    local saved=Profile.read(p)
    assert(saved.bounties["6"]>=os.time()+795)
    print("PASS seven optional pirate sectors, 18 slots, four roles, safe lanes, staggered groups, cap and cleanup")
end
