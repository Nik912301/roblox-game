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
        elseif id==4 then assert(spec.hold==50 and spec.speed==72)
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
    for id=3,5 do
        local w,s,p=launch(id)
        local mod=A.special[id]
        local rare=mod.rare
        p.credits=5000
        w:dock(s)
        w:command(s,"specialRare",id)
        assert(p.credits==5000 and A.specialTier(p,id)==0,"Cannot skip ordinary slot")
        w:command(s,"special",id)
        local spent=p.credits
        assert(spent==5000-mod.price and A.specialTier(p,id)==1 and p.special[tostring(id)]==true)
        local ordinary=Profile.read(p)
        assert(A.specialTier(ordinary,id)==1)
        p.rep[rare.faction]=rare.rep
        w:command(s,"specialRare",id)
        assert(p.credits==spent and A.specialState(p,id)=="contract")
        p.completed[rare.unlock]=true
        p.rep[rare.faction]=rare.rep-1
        w:command(s,"specialRare",id)
        assert(p.credits==spent and A.specialState(p,id)=="rep")
        p.rep[rare.faction]=rare.rep
        w:command(s,"special",id) -- Replay cannot spend on rare tier.
        w:command(s,"specialRare",id==5 and 3 or 5)
        assert(p.credits==spent and A.specialTier(p,id)==1)
        p.credits=rare.price-1
        w:command(s,"specialRare",id)
        assert(p.credits==rare.price-1 and A.specialTier(p,id)==1)
        p.credits=spent
        p.survey.coupon=true
        w:command(s,"launch")
        w:command(s,"specialRare",id)
        assert(p.credits==spent and A.specialTier(p,id)==1)
        w:dock(s)
        w:command(s,"specialRare",id)
        assert(p.credits==spent-rare.price and p.survey.coupon and A.specialTier(p,id)==2)
        w:command(s,"specialRare",id) w:command(s,"special",id)
        assert(p.credits==spent-rare.price and math.floor(A.loadout(p)/100000)==2)
        assert(s.energy==100 and s.stats.rockets==A.ships[id].rockets)
        if id==3 then
            assert(s.stats.shield==95 and A.duration(p,A.signals[4])==3)
            local probe=A.patrols[1].pos+V(0,0,2510)
            assert(not A.warning(ordinary,probe,V(0,0,-300),3600) and A.warning(p,probe,V(0,0,-300),3600))
        elseif id==4 then
            assert(s.stats.hold==58 and s.stats.speed==68 and math.abs(s.stats.turn-.8)<.001)
            p.cells=58
        else
            assert(s.stats.armor==275 and s.stats.speed==117 and math.abs(s.stats.turn-1.2)<.001)
        end
        p.rep[rare.faction]=-100
        local loaded=Profile.read(p)
        assert(A.specialTier(loaded,id)==2 and A.specialState(loaded,id)=="done" and loaded.credits==p.credits)
        assert(A.loadout(loaded)==A.loadout(p) and A.stats(loaded).hold==s.stats.hold)
        if id==4 then
            assert(loaded.cells==58)
            Profile.port(loaded,"ship",1)
            assert(loaded.ship==4,"Cargo cannot shrink into a smaller ship")
            loaded.cells=0
        end
        Profile.port(loaded,"ship",1)
        assert(loaded.ship==1 and A.loadout(loaded)<100000 and A.stats(loaded).armor==0 and A.stats(loaded).rockets==0)
        Profile.port(loaded,"ship",id)
        assert(A.specialTier(loaded,id)==2 and math.floor(A.loadout(loaded)/100000)==2)
        p.completed[rare.unlock]=nil
        local bad=Profile.read(p)
        assert(A.specialTier(bad,id)==1,"No rare tier without faction receipt")
        p.owned[tostring(id)]=nil
        bad=Profile.read(p)
        assert(A.specialTier(bad,id)==0,"No module on an unowned hull")
    end
    print("PASS 3 rare modules: contracts, reputation, dock, price, replay, effects, old saves, fitting and hull switch")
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
    local function nonServiceContacts()
        local count,services=0,{}
        for _,contact in ipairs(w:contacts()) do
            if contact.service then
                assert(contact.courier and (contact.id=="service1" or contact.id=="service2") and not services[contact.id])
                services[contact.id]=true
            else count+=1 end
        end
        assert(services.service1 and services.service2,"missing local service traffic")
        return count
    end
    assert(nonServiceContacts()==1 and w:snapshot(s).safe)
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
    assert(w.enemies[1].hp==0 and nonServiceContacts()==0)
    print("PASS safe lanes, 4/6 s warnings, two observers, inbound distance and cleanup")
end
do
    local w,s,p=launch()
    -- This scenario deliberately uses an existing combat contract, not the new starter default.
    p.job,p.jobId=1,"hunt"
    s.pos,s.vel=A.byId.rift.pos+V(0,0,290),Vector3.zero
    tick(w,1)
    local other=w:add(20,"Two",Profile.new(),"test")
    local function finish(i)
        local e=w.enemies[i]
        assert(e.hp>0)
        e.hit,e.hp,e.shield,e.armor=w.time,e.spec.hp,e.spec.shield,e.spec.armor
        e.pos=s.pos+s.dir*55
        for _=1,100 do
                if e.hp<=0 then break end
            s.fire,s.energy=0,100
            w:input(s,{0,0,0,0,false,false,true})
            Combat.fire(w,s)
        end
        w:input(s,{})
        assert(e.cleared)
    end
    finish(1)
    assert(p.progress==1 and p.credits==130 and other.p.credits==100)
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
    assert(p.credits==170 and p.progress==2)
    w:dock(s)
    w:command(s,"job",1)
    w:command(s,"job",1)
    assert(p.credits==265 and p.completed.hunt)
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
    for _,id in ipairs({"nacre","thalas","rune"}) do
        assert(A.systems[id] and field[id] and #field[id]>0,"missing legacy field "..id)
    end
    if A.settlement.enabled then
        local id=A.settlement.system
        assert(A.systems[id] and type(field[id])=="table" and next(field[id])==nil,
            "settlement sector must have an explicit empty debris field")
    else
        assert(field[A.settlement.system]==nil)
    end
    local raid=A.raid and A.raid.enabled and A.raid
    if raid then
        assert(raid.system=="cinderReach" and A.systems[raid.system] and A.systems.nacre.byId.raidGate==raid.entry)
        local expected={dustLedger=9,blackLens=11,cinderRings=8}
        local group=assert(field[raid.system])
        assert(#group==28,"raid scenery count changed")
        for _,rock in ipairs(group) do
            assert(rock.size>0 and expected[rock.cluster],"unknown raid cluster")
            expected[rock.cluster]-=1
        end
        for k,left in pairs(expected) do assert(left==0,"raid cluster mismatch "..k) end
    else
        assert(not field.cinderReach and not A.systems.cinderReach and not A.systems.nacre.byId.raidGate)
    end
    local ashPairs={}
    for id,group in pairs(field) do
        if id==A.settlement.system then
            assert(A.settlement.enabled and next(group)==nil)
            continue
        end
        assert(#group>0)
        total+=#group
        local sites=A.systems[id].sites
        local gateMargins={}
        for _,rock in ipairs(group) do
            for i,a in ipairs(sites) do
                for j=1,i-1 do
                    local b=sites[j]
                    local d=rock.pos-a.pos
                    local axis=b.pos-a.pos
                    local t=math.clamp(d:Dot(axis)/axis:Dot(axis),0,1)
                    if a.raid or b.raid then
                        assert(raid and id=="nacre" and (a.raid and a or b)==raid.entry)
                        local other=a.raid and b or a
                        ashPairs[other.id]=true
                        assert((d-axis*t).Magnitude>350+rock.size*.7,"Ash chord near "..other.id)
                    elseif a.settlement or b.settlement then
                        -- DebrisField preserves the old seed. Report the new chord separately.
                        local other=a.settlement and b or a
                        assert(id=="nacre" and (a.settlement and a or b).id=="settlementGate")
                        local margin=(d-axis*t).Magnitude-rock.size*.7
                        gateMargins[other.id]=math.min(gateMargins[other.id] or math.huge,margin)
                    else
                        assert((d-axis*t).Magnitude>350+rock.size*.7)
                    end
                end
            end
        end
        if id=="nacre" and A.settlement.enabled then
            local checked=0
            for _,site in ipairs(sites) do
                if site.settlement or site.raid then continue end
                local margin=assert(gateMargins[site.id])
                print(("Nacre settlementGate <-> %s minimum debris margin %.6f"):format(site.id,margin))
                assert(margin>0,"new gate chord crosses debris at "..site.id)
                checked+=1
            end
            assert(checked==8)
        else
            assert(next(gateMargins)==nil)
        end
    end
    if raid then
        local checked=0
        for _,site in ipairs(A.systems.nacre.sites) do
            if site~=raid.entry then assert(ashPairs[site.id]) checked+=1 end
        end
        assert(checked==9 and ashPairs.settlementGate)
        print("PASS 9 Ash gate chords, 28 pieces in 3 Cinder clusters")
    else
        assert(next(ashPairs)==nil)
    end
    print(("PASS %d rocks and wreck fragments, protected legacy lanes in 3 systems"):format(total))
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
        if A.patrols[e.zone].optional and not e.boss and not e.reserve then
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
    assert(live>=A.optionalEncounterCap and live<=A.optionalCap(#slots))
    local p=Profile.new()
    p.bounties["6"]=os.time()+800
    local saved=Profile.read(p)
    assert(saved.bounties["6"]>=os.time()+795)
    print("PASS seven optional pirate sectors, 18 slots, four roles, safe lanes, staggered groups, cap and cleanup")
end

-- Radio excursions are optional, cannot be forged, and pay once even after reload.
do
    assert(#A.rareEvents==3)
    local counted=0
    for i,row in ipairs(A.rareEvents) do
        local sys=A.systems[row.system]
        local p=Profile.new()
        p.system=row.system
        if row.system~="nacre" then p.seen.lab=true end
        if row.system=="rune" then p.seen.jade=true end
        assert(not A.protected(sys,row.pos) and A.protected(sys,sys.byId[row.retreat].pos))
        assert(A.rareOpen(p,3600+row.offset)==row and not A.rareOpen(p,3840+row.offset))
        local w=World.new(row.system)
        w.rareNow=function() return 3600+row.offset end
        local s=w:add(100+i,"RadioQA",p,"test")
        w:command(s,"rare",i)
        assert(p.credits==100 and not p.completed["rare:"..row.id])
        w:command(s,"launch")
        w:command(s,"nav",row.site.index)
        assert(s.nav==row.id)
        w.rareNow=function() return 3840+row.offset end
        w:step(1/30)
        assert(not s.nav)
        w.rareNow=function() return 3600+row.offset end
        s.pos,s.vel=row.pos,Vector3.zero
        w:command(s,"use")
        assert(s.rare and s.rare.stage=="scan")
        -- One quick motion invalidates the scan; a forged remote receipt cannot pay.
        s.pos=row.pos+Vector3.new(0,row.radius+20,0)
        w:step(1/30)
        assert(not s.rare and p.credits==100)
        s.pos,s.vel=row.pos,Vector3.zero
        w:command(s,"use")
        w.time+=row.seconds+.01
        w:command(s,"use")
        assert(s.rare.stage=="return" and s.nav==row.retreat and p.credits==100)
        w:command(s,"rare",i)
        assert(p.credits==100)
        -- The signal may close while a pilot is safely retreating.
        w.rareNow=function() return 3840+row.offset end
        if row.retreat=="port" then w:dock(s)
        else
            s.pos,s.vel=sys.byId[row.retreat].pos,Vector3.zero
            w:command(s,"use")
        end
        assert(not s.rare and p.completed["rare:"..row.id] and p.credits==100+row.reward)
        local loaded=Profile.read(p)
        assert(loaded.completed["rare:"..row.id] and loaded.credits==p.credits)
        Profile.encounter(loaded,i,s.mode,s.pos)
        assert(loaded.credits==p.credits and not A.rareOpen(loaded,3600+row.offset))
        local lost=Profile.new()
        lost.system=row.system
        local dead=w:add(150+i,"LostRadioQA",lost,"test")
        dead.rare={index=i,stage="return"}
        dead.mode,dead.hp,dead.recover="down",0,w.time+1
        w:step(1/30)
        assert(not dead.rare)
        w:dock(dead)
        assert(lost.credits==100 and not lost.completed["rare:"..row.id])
        counted+=1
    end
    print("PASS "..counted.." rotating radio events, distinct safe returns, expired courses, interrupted scans, death and one-time rewards")
end

-- Difficulty is a fictional gameplay contract: higher tiers hit harder,
-- stationary starter pilots lose prolonged battles; heavy ships can endure.
do
    local tiers={}
    for i,e in ipairs(A.enemies) do
        if e.tier then
            tiers[e.tier]=tiers[e.tier] or {}
            tiers[e.tier][e.role]=e
        end
    end
    for _,role in ipairs({"interceptor","raider","warden","ambusher"}) do
        for tier=3,4 do
            local before,after=tiers[tier-1] and tiers[tier-1][role],tiers[tier] and tiers[tier][role]
            if before and after then assert(after.dmg>before.dmg and after.hitChance>before.hitChance and after.rate<before.rate) end
        end
    end
    local function encounter(tier,ship,upgraded)
        local w=World.new("nacre")
        local zone,zoneId
        for i,z in ipairs(A.patrols) do if z.optional and z.system==w.system.id and z.risk==tier then zone,zoneId=z,i break end end
        local p=Profile.new()
        p.ship=ship
        p.owned[tostring(ship)]=true
        if upgraded then for k in pairs(p.level) do p.level[k]=4 end end
        local s=w:add(192,"ThreatQA",p,"test")
        w:command(s,"launch")
        s.grace=0
        s.pos,s.vel=zone.pos+V(0,0,290),Vector3.zero
        w.time=12
        local group={}
        for i,spec in ipairs(A.enemies) do
            if spec.zone==zoneId and not spec.reserve then
                local e=Combat.spawn(i,0)
                e.pos=s.pos+V(#group*110-110,0,370)
                w.enemies[i]=e
                table.insert(group,e)
            end
        end
        local before=s.hp+s.shield+s.armor
        local elapsed=0
        for i=1,20*30 do
            elapsed=i/30
            w.time=12+elapsed
            for _,e in ipairs(group) do Combat.patrol(w,e,1/30) end
            if s.mode=="down" then break end
        end
        return s,elapsed,before,group,w,zone
    end
    local weak3,time3=encounter(3,1,false)
    local weak4,time4=encounter(4,1,false)
    assert(weak3.mode=="down" and weak4.mode=="down" and time4<time3)
    -- Compare same initial engagement, not a claim of PvE win probability.
    local strong,elapsed,start=encounter(3,5,true)
    assert(strong.mode=="space" and strong.hp+strong.shield+strong.armor<start and elapsed>=20)
    local w=World.new("nacre")
    local p=Profile.new()
    local s=w:add(195,"WarnQA",p,"test")
    w:command(s,"launch")
    s.grace=0
    local e
    for i,spec in ipairs(A.enemies) do
        if spec.tier==4 and spec.specialDamage and A.patrols[spec.zone].system=="nacre" then
            e=Combat.spawn(i,0);w.enemies[i]=e;break
        end
    end
    assert(e)
    local zone=A.patrols[e.spec.zone]
    s.pos,s.vel=zone.pos+V(0,0,320),Vector3.zero
    e.pos=s.pos+V(0,0,300)
    w.time=12
    Combat.patrol(w,e,1/30)
    assert(e.specialTarget==s.id and w:snapshot(s).rocketAlert>2)
    local hp=s.hp+s.shield+s.armor
    s.pos=w.system.byId.port.pos
    w.time+=3
    Combat.patrol(w,e,1/30)
    assert(not e.specialUntil and not w:snapshot(s).rocketAlert and s.hp+s.shield+s.armor==hp)
    -- The same abstract effect lands if a stationary pilot ignores the alert.
    s.pos=zone.pos+V(0,0,320)
    e.pos=s.pos+V(0,0,300)
    w.time=e.specialAt
    Combat.patrol(w,e,1/30)
    assert(e.specialUntil and s.hp+s.shield+s.armor==hp)
    w.time=e.specialUntil+.01
    Combat.patrol(w,e,1/30)
    assert(not e.specialUntil and s.hp+s.shield+s.armor==hp-e.spec.specialDamage)
    print(("PASS pirate tiers: stationary starter P3 %.1fs P4 %.1fs; heavy P3 survived 20s; special alert, escape and damage"):format(time3,time4))
end

-- Optional elite: an actual attack cycle and only one opt-in owner. No cash
-- is awarded in combat; the persistent receipt is delivered at the port.
do
    local rules=A.bossChallenge
    local w=World.new("rune")
    local p=Profile.new()
    p.system="rune"
    local s=w:add(301,"EliteQA",p,"test")
    w:command(s,"launch")
    s.pos,s.vel=rules.pos,Vector3.zero
    assert(not A.protected(w.system,s.pos) and not A.bossEligible(p))
    w:command(s,"use")
    assert(not w.bossOwner and w.enemies[rules.id].hp==0)
    -- Explicit opt-in and ordinary clearance, not a forced encounter on a route.
    p.ship,p.owned["5"]=5,true
    for k in pairs(p.level) do p.level[k]=4 end
    w:dock(s)
    w:command(s,"launch")
    s.pos,s.vel=rules.pos,Vector3.zero
    w:command(s,"use")
    assert(not w.bossOwner)
    for i,e in ipairs(w.enemies) do
        if e.spec.zone==rules.zone and not e.spec.boss then e.hp,e.engaged,e.cleared=0,true,true end
    end
    local credits=p.credits
    w:command(s,"use")
    assert(w.bossOwner==s)
    tick(w,1)
    local e=w.enemies[rules.id]
    assert(e.hp==rules.hp and e.inbound and (s.pos-e.pos).Magnitude>=3050)
    local n=0
    for _,actor in ipairs(w.enemies) do if actor.hp>0 and A.patrols[actor.spec.zone].optional then n+=1 end end
    assert(n<=A.optionalEncounterCap)
    -- Synthetic settled encounter: the player reads the telegraph, avoids
    -- the area effect, then spends the short weak window inside its radius.
    e.pos,e.vel,e.inbound=rules.pos,Vector3.zero,false
    e.bossCycleAt=w.time
    local function shot(pilot)
        pilot.pos,pilot.dir,pilot.vel=e.pos-V(0,0,250),Vector3.zAxis,Vector3.zero
        pilot.input={fire=true,time=w.time}
        pilot.fire=0
        Combat.fire(w,pilot)
    end
    Combat.patrol(w,e,1/30)
    shot(s)
    assert(e.hp==rules.hp and e.bossPhase=="shield")
    local stranger=w:add(302,"Observer",Profile.new(),"test")
    stranger.mode="space"
    -- Staying close during the announced pulse does damage, but an upgraded
    -- hull is not defeated instantly. The next cycles demonstrate avoidance.
    w.time=e.bossCycleAt+6.01
    s.pos=e.pos+V(0,0,250)
    Combat.patrol(w,e,1/30)
    local hp=s.hp+s.shield+s.armor
    w.time=e.bossCycleAt+9.01
    Combat.patrol(w,e,1/30)
    assert(s.mode=="space" and s.hp+s.shield+s.armor==hp-rules.pulseDamage)
    for cycle=1,6 do
        local t=e.bossCycleAt+cycle*13
        w.time=t+6.01
        s.pos=e.pos+V(0,0,560)
        Combat.patrol(w,e,1/30)
        assert(e.bossPhase=="recover" and w:snapshot(s).eliteTimer>2)
        local hp=s.hp+s.shield+s.armor
        w.time=t+9.01
        Combat.patrol(w,e,1/30)
        assert(e.bossPhase=="weak" and s.hp+s.shield+s.armor==hp)
        local previous=e.hp
        shot(stranger)
        assert(e.hp==previous)
        s.energy=100
        for i=1,16 do
            w.time=t+9.01+i*.21
            shot(s)
            if e.hp<=0 then break end
        end
        if e.hp<=0 then break end
    end
    assert(e.hp==0 and s.mode=="space" and p.completed[rules.receipt] and p.credits==credits and not w.bossOwner)
    assert(Profile.read(p).completed[rules.receipt])
    s.pos,s.vel=rules.pos,Vector3.zero
    w:command(s,"use")
    assert(not w.bossOwner)
    -- Retreat, death and a lost session cannot generate a victory receipt.
    for _,reason in ipairs({"leave","down","disconnect"}) do
        local q=Profile.new();q.system="rune";q.ship=5;q.owned["5"]=true
        local test=World.new("rune")
        local pilot=test:add(400,"RetreatQA",q,"test")
        pilot.mode,pilot.pos,pilot.vel="space",rules.pos,Vector3.zero
        test.bossOwner=pilot
        local actor=Combat.spawn(rules.id,0)
        actor.previous=actor.pos -- actual inbound assigns this before a live slot
        test.enemies[rules.id]=actor
        if reason=="leave" then pilot.pos=Vector3.zero elseif reason=="down" then pilot.mode,pilot.hp,pilot.recover="down",0,100 else test.players[pilot.id]=nil end
        tick(test,1)
        assert(not test.bossOwner and not q.completed[rules.receipt] and q.credits==100 and actor.leaving)
    end
    print("PASS elite P4: explicit clearance, starter gate, capped inbound, shield/telegraph/weak, observer immunity, skilled synthetic victory, abort and no combat payout")
end

-- MULTIPLAYER/PVP: distinct profiles and shared worlds, no accidental friendly damage.
do
    local net=World.network()
    local w=net.rune
    local function pilot(id,sys)
        local p=Profile.new()
        p.system=sys
        local s=net[sys]:add(id,"Pilot "..id,p,"test")
        net[sys]:command(s,"launch")
        s.grace=0
        return s,p
    end
    local a,pa=pilot(201,"rune")
    local b,pb=pilot(202,"rune")
    local c,pc=pilot(203,"nacre")
    local d,pd=pilot(204,"rune")
    local priorCredits,priorKills=pa.credits,pa.kills
    w.time=100
    c.world.time=100
    assert(pa~=pb and pa.completed~=pb.completed and pa.rep~=pb.rep)
    pa.completed.temp=true assert(not pb.completed.temp)
    local seen={}
    for _,e in ipairs(w:contacts()) do seen[e.id]=e end
    assert(seen.p201 and seen.p202 and seen.p204 and not seen.p203)
    local port=w.system.byId.port
    a.pos,b.pos=port.pos,port.pos
    a.previous,b.previous=port.pos,port.pos
    d.pos,d.previous,d.vel=port.pos+V(0,100,0),port.pos+V(0,100,0),Vector3.zero
    a.vel,b.vel=V(100,0,0),V(-100,0,0)
    local hp=b.hp+b.shield+b.armor
    w:command(a,"pvp")
    w:input(a,{0,0,0,0,false,false,true})
    Combat.fire(w,a)
    require(script.Parent.Collisions).ships(w)
    assert(not a.pvpTarget and b.hp+b.shield+b.armor==hp,"friendly damage at port")
    local zone=A.patrols[10]
    assert(zone.system=="rune" and zone.risk==3 and A.pvpSector(w.system,zone.pos)==zone)
    d.pos=port.pos
    d.vel=Vector3.zero
    a.pos,b.pos=zone.pos,zone.pos+V(0,80,0)
    a.vel,b.vel=Vector3.zero,Vector3.zero
    a.previous,b.previous=a.pos,b.pos
    a.fire=0
    w:command(a,"pvp")
    assert(a.pvpTarget==b and w:snapshot(a).pvpTarget=="p202")
    w:input(a,{0,0,0,0,false,false,true})
    Combat.fire(w,a)
    assert(b.hp+b.shield+b.armor<hp and pa.credits==priorCredits and pa.kills==priorKills)
    hp=b.hp+b.shield+b.armor
    b.pos=port.pos
    w.time+=1
    w:input(a,{0,0,0,0,false,false,true})
    Combat.fire(w,a)
    assert(not a.pvpTarget and b.hp+b.shield+b.armor==hp,"damage leaked into safety")
    b.pos=A.patrols[11].pos
    w:command(a,"pvp")
    assert(not a.pvpTarget,"other pocket targeted")
    b.pos=a.pos+V(0,80,0)
    w:command(a,"pvp")
    assert(a.pvpTarget==b)
    w.bossOwner=b
    w:input(a,{0,0,0,0,false,false,true})
    Combat.fire(w,a)
    assert(not a.pvpTarget and b.hp+b.shield+b.armor==hp,"boss challenge disrupted")
    w.bossOwner=nil
    w:command(a,"pvp")
    local old=b
    w.players[b.id]=nil
    b,pb=pilot(202,"rune")
    b.pos=old.pos b.grace=0
    local newhp=b.hp+b.shield+b.armor
    w.time+=1
    w:input(a,{0,0,0,0,false,false,true})
    Combat.fire(w,a)
    assert(not a.pvpTarget and b.hp+b.shield+b.armor==newhp,"stale identity attacked reconnect")
    w:command(a,"pvp")
    assert(a.pvpTarget==b)
    b.hp=1 b.armor=0 b.shield=0
    w.time+=1
    w:input(a,{0,0,0,0,false,false,true})
    Combat.fire(w,a)
    assert(b.mode=="down" and not a.pvpTarget and pa.credits==priorCredits and pa.kills==priorKills)
    w:command(a,"pvp")
    assert(not a.pvpTarget,"downed pilot can be farmed")
    w.time=b.recover
    w:step(1/30)
    assert(b.mode=="dock" and not b.pvpTarget)
    w:command(b,"launch")
    assert(b.grace>w.time)
    b.pos=a.pos+V(0,80,0)
    w:command(a,"pvp")
    assert(not a.pvpTarget,"respawn grace ignored")
    b.grace=0
    w:command(a,"pvp")
    assert(a.pvpTarget==b)
    b.mode="surface"
    w:input(a,{0,0,0,0,false,false,true})
    Combat.fire(w,a)
    assert(not a.pvpTarget,"surface contact attacked")
    b.mode="dock"
    -- Re-join ordinary flight through actual command; the starter worlds remain cooperative.
    assert(A.pvpSector(net.nacre.system,c.pos)==nil and A.pvpSector(net.thalas.system,Vector3.zero)==nil)
    print("PASS multiplayer same-world contacts and isolated profiles, explicit Rune PvP, safety, reconnect and zero rewards")
end

-- COOP PARTICIPATION: exercise the existing game command and HP accounting.
do
    local function team()
        local w=World.new("nacre")
        local pilots={}
        for i=1,4 do
            local p=Profile.new()
            p.job,p.jobId=1,"hunt" -- explicit cooperative combat contract
            local s=w:add(i,"Fleet "..i,p,"test")
            w:command(s,"launch")
            s.pos=A.enemies[1].home+V(0,0,-55)
            s.dir=Vector3.zAxis
            pilots[i]=s
        end
        w.time=100
        return w,pilots
    end
    local function spawn(w)
        local e=Combat.spawn(1,w.time)
        w.enemies[1]=e
        e.pos=A.enemies[1].home
        return e
    end
    local function hit(w,s,n)
        for _=1,n do
            s.fire,s.energy=0,100
            w:input(s,{0,0,0,0,false,false,true})
            Combat.fire(w,s)
        end
        w:input(s,{})
    end
    local function earned(pilots)
        local total=0
        for _,s in ipairs(pilots) do total+=s.p.credits-100 end
        return total
    end
    local w,p=team()
    local e=spawn(w)
    hit(w,p[1],4)
    hit(w,p[2],4)
    assert(e.hp==0 and p[1].p.credits==115 and p[2].p.credits==115 and earned(p)==30)
    assert(p[1].p.progress==1 and p[2].p.progress==1 and p[3].p.progress==0)
    local kills=p[1].p.kills
    e=spawn(w)
    hit(w,p[1],4)
    hit(w,p[2],4)
    assert(e.hp==0 and earned(p)==30 and p[1].p.kills==kills and p[1].p.progress==1,"cooldown farm")
    w,p=team()
    e=spawn(w)
    hit(w,p[1],1)
    hit(w,p[2],7)
    assert(e.hp==0 and p[1].p.credits==104 and p[2].p.credits==126 and earned(p)==30,"weighted share")
    w,p=team()
    e=spawn(w)
    hit(w,p[3],1)
    hit(w,p[4],1)
    p[3].mode="surface"
    w:dock(p[4])
    hit(w,p[1],3)
    hit(w,p[2],3)
    assert(e.hp==0 and p[3].p.credits==100 and p[4].p.credits==100)
    assert(p[3].p.kills==0 and p[4].p.progress==0 and earned(p)==22,"inactive share redistributed")
    w,p=team()
    e=spawn(w)
    hit(w,p[4],2)
    w.time+=13
    hit(w,p[3],2)
    p[3].pos=e.pos+V(0,0,-2000)
    hit(w,p[1],2)
    hit(w,p[2],2)
    assert(e.hp==0 and p[3].p.credits==100 and p[4].p.credits==100 and earned(p)==15,"stale/far")
    w,p=team()
    e=spawn(w)
    e.hp,e.shield,e.armor=5,0,0
    hit(w,p[1],1)
    assert(e.hp==0 and earned(p)==0 and p[1].p.progress==0,"token finish collected bounty")
    print("PASS PvE weighted participation: 4 profiles, exact capped budget, small contribution, inactive/stale/far, cooldown and token finish")
end

-- FIELD ROUTE: actual voluntary command, sequential stopped visits and existing faction claim.
do
    local net=World.network()
    local p=Profile.new()
    p.rep["Спектр"]=3
    p.seen.lab,p.seen.jade=true,true
    for _,guide in pairs(A.guides) do
        for _,place in ipairs(guide.places) do p.visits[place.id]=true end
    end
    local w=net.nacre
    local s=w:add(71,"Explorer",p,"test")
    local row=A.fieldContract
    assert(A.factionState(p,row)=="prereq" and A.fieldProgress(p)==0)
    w:command(s,"fieldStart")
    assert(not p.completed[A.fieldStart])
    for _,entry in ipairs(A.archiveTrail) do p.completed[A.archiveKey(entry)]=true end
    assert(A.factionState(p,row)=="start")
    w:command(s,"faction",8)
    assert(p.credits==100 and not p.completed[A.factionKey(row)])
    w:command(s,"fieldStart")
    assert(p.completed[A.fieldStart] and A.factionState(p,row)=="goal")
    w:command(s,"fieldStart")
    w:command(s,"launch")
    local function at(id,speed)
        local site=w.system.byId[id]
        s.pos=site.pos-site.pos.Unit*site.stop
        s.vel=V(speed or 0,0,0)
        s.nav=nil
        s.input={}
        w:step(1/30)
    end
    at("gas",0)
    assert(A.fieldProgress(p)==0,"old atlas visit counted")
    at("belt",60)
    assert(A.fieldProgress(p)==0,"moving pilot counted")
    at("belt",0)
    assert(A.fieldProgress(p)==1 and string.find(s.message,"Россыпь",1,true))
    at("belt",0)
    assert(A.fieldProgress(p)==1,"repeat stop")
    local function transfer(id,nextSystem)
        at(id,0)
        w.time=math.max(w.time,s.nextJump)
        w:command(s,"use")
        assert(s.world==net[nextSystem] and p.system==nextSystem)
        w=s.world
    end
    transfer("gate","thalas")
    at("garden",0)
    assert(A.fieldProgress(p)==1)
    at("jade",0)
    assert(A.fieldProgress(p)==2 and string.find(s.message,"Нефрит",1,true))
    local saved=Profile.read(p)
    assert(A.fieldProgress(saved)==2 and saved.completed[A.fieldStart])
    local gap=Profile.read(p)
    gap.completed[A.fieldKey(A.fieldRoute[2])]=nil
    gap.completed[A.fieldKey(A.fieldRoute[3])]=true
    assert(A.fieldProgress(Profile.read(gap))==1 and not Profile.read(gap).completed[A.fieldKey(A.fieldRoute[3])])
    transfer("arch","rune")
    at("amber",0)
    assert(A.fieldProgress(p)==3 and string.find(s.message,"Янтарь",1,true))
    assert(p.credits==100)
    w:dock(s)
    assert(A.factionState(p,row)=="ready")
    w:command(s,"faction",8)
    assert(p.credits==180 and p.rep["Спектр"]==5 and p.completed[A.factionKey(row)])
    w:command(s,"faction",8)
    w:command(s,"fieldStart")
    assert(p.credits==180 and A.factionState(p,row)=="done" and not A.fieldNext(p))
    local restored=Profile.read(p)
    assert(restored.credits==180 and A.factionState(restored,row)=="done")
    print("PASS field atlas voluntary route: prerequisite, no old visits, stop/order, gates, save, one-time 80 credits")
end

-- STARTER ROUTE: actual default, protected course, collection, return, one-time reward and old saves.
do
    local p=Profile.read(nil)
    assert(p.job==A.jobIndex.ore and p.jobId=="ore" and p.progress==0 and p.credits==100)
    local legacy=Profile.new()
    legacy.version,legacy.job,legacy.jobId,legacy.progress=1,1,nil,1
    legacy.distinct["1"]=true
    local old=Profile.read(legacy)
    assert(old.job==1 and old.jobId=="hunt" and old.progress==1 and old.distinct["1"],"v1 contract overwritten")
    legacy.version,legacy.jobId,legacy.job=2,"hunt",2
    old=Profile.read(legacy)
    assert(old.job==1 and old.jobId=="hunt" and old.progress==1,"v2 contract overwritten")
    legacy.completed.hunt=true
    old=Profile.read(legacy)
    assert(old.job==0 and old.completed.hunt and old.progress==0,"completed old contract resurrected")
    local w=World.new()
    local s=w:add(91,"New pilot",p,"test")
    w:command(s,"launch")
    w:command(s,"nav",A.byId.belt.index)
    local function course()
        for _=1,2100 do
            w:step(1/30)
            if not s.nav then break end
        end
        assert(not s.nav,"starter course never arrived")
    end
    course()
    assert(s.mode=="space" and A.near(s.pos,w.system)==A.byId.belt and A.protected(w.system,s.pos))
    w:command(s,"use")
    assert(p.ore==3 and p.progress==3)
    w:command(s,"use")
    assert(p.ore==3 and p.progress==3,"collection cooldown bypassed")
    p.collectAt=0 -- advance the wall-clock cooldown in this isolated mock
    w:command(s,"use")
    assert(p.ore==6 and p.progress==6 and p.credits==100)
    w:command(s,"home")
    course()
    assert(s.mode=="dock" and p.credits==100)
    w:command(s,"job",2)
    assert(p.completed.ore and p.job==0 and p.credits==155)
    w:command(s,"job",2)
    assert(p.credits==155 and Profile.read(p).job==0)
    print("PASS starter ore contract: actual protected flight, collection cooldown, return and one claim; v1/v2 hunt preserved")
end

-- CIVIL RADIO: existing neutral moving traffic, genuine proximity and independent one-time logs.
do
    local net=World.network()
    local w=net.thalas
    local rule=A.civilRelay
    local pilots={}
    for i=1,2 do
        local p=Profile.new()
        p.system="thalas"
        p.seen.lab=true
        local s=w:add(100+i,"Pilot "..i,p,"test")
        w:command(s,"launch")
        pilots[i]=s
    end
    local a,b=pilots[1],pilots[2]
    local cargo=w.haulers[1]
    local original=cargo.pos
    local side=w.system.byId.gate.pos.Unit:Cross(Vector3.yAxis)
    if side.Z<0 then side=-side end
    local safe=original-side*200
    assert(A.protected(w.system,safe) and not A.near(safe,w.system),"mock not in safe transit")
    local function move(s,pos)
        s.pos,s.vel,s.nav=pos,Vector3.zero,nil
    end
    move(a,safe)
    move(b,safe)
    assert(w:snapshot(a).civilRelay==cargo.name and w:snapshot(b).civilRelay==cargo.name)
    -- Only protected ordinary transit courses can be hailed in flight.
    a.nav="rareCourier"
    assert(not w:snapshot(a).civilRelay)
    w:command(a,"use")
    assert(not a.p.completed[rule.receipt] and a.nav=="rareCourier")
    move(a,original-side*20)
    assert(not w:snapshot(a).civilRelay)
    w:command(a,"use")
    assert(not a.p.completed[rule.receipt],"too-close relay")
    move(a,original-side*600)
    assert(not w:snapshot(a).civilRelay)
    w:command(a,"use")
    assert(not a.p.completed[rule.receipt],"far relay")
    local unsafe=A.patrols[8].pos
    assert(not A.protected(w.system,unsafe))
    cargo.pos=unsafe+side*200
    move(a,unsafe)
    assert(not w:snapshot(a).civilRelay,"unsafe contact prompted")
    w:command(a,"use")
    assert(not a.p.completed[rule.receipt])
    cargo.pos=w.system.byId.port.pos+side*200
    move(a,w.system.byId.port.pos)
    assert(not w:snapshot(a).civilRelay,"port interaction displaced")
    w:command(a,"use")
    assert(a.mode=="dock" and not a.p.completed[rule.receipt])
    w:command(a,"launch")
    a.p.completed[A.archiveKey(A.archiveTrail[1])]=true
    local archive=A.archiveTrail[2]
    cargo.pos=archive.pos+side*200
    move(a,archive.pos)
    assert(not w:snapshot(a).civilRelay,"archive interaction displaced")
    w:command(a,"use")
    assert(a.archiveScan and not a.p.completed[rule.receipt])
    a.archiveScan=nil
    cargo.pos=original
    move(a,safe)
    move(b,safe)
    assert(w:snapshot(a).civilRelay==cargo.name)
    w:command(a,"civil")
    assert(not a.p.completed[rule.receipt],"invalid remote accepted")
    w.players[a.id]=nil
    w:command(a,"use")
    assert(not a.p.completed[rule.receipt],"stale pilot received contact")
    w.players[a.id]=a
    w:command(a,"use")
    assert(a.p.completed[rule.receipt] and not b.p.completed[rule.receipt])
    assert(a.p.credits==100 and a.p.rep["Артель"]==0 and not w:snapshot(a).civilRelay)
    w:command(a,"use")
    assert(a.p.credits==100 and a.p.rep["Артель"]==0)
    w:command(b,"use")
    assert(b.p.completed[rule.receipt] and b.p.credits==100 and b.p.rep["Артель"]==0)
    local saved=Profile.read(a.p)
    assert(saved.completed[rule.receipt] and saved.credits==100)
    assert(not Profile.read(nil).completed[rule.receipt])
    print("PASS civil relay: two profiles, safe 120-320, active nav/port/archive preserved, no rewards, one-time save")
end

-- COOP WAYPOINT: anonymous current-system ordinary sites, never an automatic course.
do
    local net=World.network()
    local w=net.nacre
    local function pilot(id,sys)
        local p=Profile.new()
        p.system=sys
        local s=net[sys]:add(id,"Pilot "..id,p,"test")
        net[sys]:command(s,"launch")
        return s,p
    end
    local a,pa=pilot(201,"nacre")
    local b,pb=pilot(202,"nacre")
    local c,pc=pilot(203,"nacre")
    local d,pd=pilot(204,"thalas")
    local belt,port=w.system.byId.belt,w.system.byId.port
    -- Reject locked gates, unknown landmarks/discoveries, temporary markers and stale actor.
    w:command(a,"waypoint",w.system.byId.gate.index)
    w:command(a,"waypoint",w.system.byId.ice.index)
    w:command(a,"waypoint",w.system.byId.lab.index)
    w:command(a,"waypoint",127)
    w:command(a,"waypoint",124)
    w:command(a,"waypoint",101)
    w:command(a,"waypoint",0)
    w.players[a.id]=nil
    w:command(a,"waypoint",belt.index)
    assert(not w.waypoint)
    w.players[a.id]=a
    a.nav="port"
    a.target=1
    w:command(a,"waypoint",belt.index)
    assert(a.nav=="port" and a.target==1 and w:snapshot(b).waypointSite=="belt" and w:snapshot(c).waypointSeconds==8)
    local answer=w:snapshot(b)
    assert(answer.waypointSender==nil and answer.waypointPosition==nil and not d.world:snapshot(d).waypointSite)
    w:command(b,"waypoint",port.index)
    assert(w:snapshot(a).waypointSite=="belt","world spam")
    w.time=8
    assert(not w:snapshot(a).waypointSite,"marker did not expire")
    w:command(b,"waypoint",port.index)
    assert(not w:snapshot(a).waypointSite,"world cooldown")
    w.time=12
    w:command(a,"waypoint",port.index)
    assert(not w:snapshot(a).waypointSite,"pilot cooldown")
    local old=a
    w.players[a.id]=nil
    a,pa=pilot(201,"nacre")
    w:command(a,"waypoint",port.index)
    assert(not w:snapshot(a).waypointSite,"reconnect bypassed pilot cooldown")
    w:command(old,"waypoint",belt.index)
    assert(not w:snapshot(a).waypointSite,"old actor bypassed identity")
    pb.visits.ice=true pc.visits.ice=true
    w:command(b,"waypoint",w.system.byId.ice.index)
    assert(w:snapshot(c).waypointSite=="ice" and not w:snapshot(a).waypointSite,"undiscovered receiver")
    w.time=24
    w:command(a,"waypoint",port.index)
    assert(w:snapshot(a).waypointSite=="port")
    pa.seen.lab=true
    local gate=w.system.byId.gate
    a.pos,a.vel,a.nav=gate.pos-gate.pos.Unit*gate.stop,Vector3.zero,nil
    net.thalas.time=w.time -- shared server heartbeat advances all systems together
    w:command(a,"use")
    assert(a.world==net.thalas and not a.world:snapshot(a).waypointSite,"marker survived gate transition")
    a.world:command(a,"waypoint",a.world.system.byId.port.index)
    assert(not a.world:snapshot(a).waypointSite,"cross-system cooldown bypass")
    -- A new system and PvP pockets remain isolated from cooperative markers.
    local rune=net.rune
    local x,px=pilot(301,"rune")
    local y,py=pilot(302,"rune")
    x.pos=A.patrols[10].pos
    assert(A.pvpSector(rune.system,x.pos))
    rune:command(x,"waypoint",rune.system.byId.port.index)
    assert(not rune.waypoint)
    rune:command(y,"waypoint",rune.system.byId.port.index)
    assert(rune:snapshot(y).waypointSite=="port" and not rune:snapshot(x).waypointSite)
    x.pos=Vector3.zero
    assert(rune:snapshot(x).waypointSite=="port")
    x.pos=A.patrols[10].pos
    assert(not rune:snapshot(x).waypointSite,"marker survived PvP entry")
    x.mode="surface"
    assert(not rune:snapshot(x).waypointSite)
    x.mode="dock"
    rune:command(x,"waypoint",rune.system.byId.port.index)
    assert(not rune:snapshot(x).waypointSite)
    print("PASS cooperative waypoint: 4 profiles, known site, anonymous TTL8, world12/player20, old actor/rejoin, PvP/surface/system isolation, no nav")
end


do
    local c=A.chronicle
    local net=World.network()
    local function veteran(id)
        local p=Profile.new()
        p.sail=true p.system="rune" p.seen.lab,p.seen.jade,p.seen.echo=true,true,true
        for i=1,10 do p.chapter2.done[string.format("C%02d",i)]=true end
        p.chapter2.choice="artel"
        p=Profile.read(p)
        assert(A.chronicleStage(p)==1)
        return net.rune:add(id,"Pilot",p,"test"),p
    end
    local s,p=veteran(11)
    local t,other=veteran(12)
    local credits=p.credits
    net.rune:command(s,"chronicle",2) assert(A.chronicleStage(p)==1)
    net.rune:command(s,"chronicle",1) assert(A.chronicleStage(p)==2 and A.chronicleStage(other)==1)
    net.rune:command(s,"chronicle",4) assert(A.chronicleStage(p)==2)
    net.rune:command(t,"chronicle",1)
    local function jumpTo(pilot,id)
        local w=pilot.world
        if pilot.mode=="dock" then w:command(pilot,"launch") end
        local gate=w.system.byId[id]
        pilot.pos,pilot.vel,pilot.nav,pilot.nextJump=gate.pos,V(0,0,0),nil,0
        w:command(pilot,"use")
        assert(pilot.world.system.id==gate.to)
    end
    for i,pilot in ipairs({s,t}) do
        jumpTo(pilot,"gate") jumpTo(pilot,"gate")
        local w=pilot.world
        local site=w.system.byId.lab
        pilot.pos,pilot.vel=V(0,0,0),V(0,0,0)
        w:command(pilot,"chronicle",1+i) assert(A.chronicleStage(pilot.p)==2)
        pilot.pos,pilot.vel=site.pos,V(100,0,0)
        w:command(pilot,"chronicle",1+i) assert(A.chronicleStage(pilot.p)==2)
        pilot.vel=V(0,0,0) pilot.nav="lab"
        w:command(pilot,"chronicle",1+i) assert(A.chronicleStage(pilot.p)==2)
        pilot.nav=nil
        w:command(pilot,"chronicle",1+i) assert(A.chronicleStage(pilot.p)==3)
        assert(A.chronicleStage(Profile.read(pilot.p))==3)
        jumpTo(pilot,"gate")
        w=pilot.world
        w:command(pilot,"chronicle",3+i) assert(A.chronicleStage(pilot.p)==3)
        pilot.pos,pilot.vel=V(0,0,0),V(0,0,0) w:command(pilot,"use")
        assert(pilot.mode=="dock")
        w:command(pilot,"chronicle",3+i) assert(A.chronicleStage(pilot.p)==4)
        w:command(pilot,"chronicle",i==1 and 5 or 4)
        assert(pilot.p.completed[i==1 and c.amend or c.record] and not pilot.p.completed[i==1 and c.record or c.amend])
        local saved=Profile.read(pilot.p)
        assert(A.chronicleStage(saved)==4 and saved.credits==credits)
        for k,v in pairs(pilot.p.rep) do assert(saved.rep[k]==v and v==0) end
        w.players[pilot.id]=nil
        local replacement=w:add(pilot.id,"Rejoin",saved,"test")
        w:command(pilot,"chronicle",5)
        assert(A.chronicleStage(replacement.p)==4)
    end
    local invalid=Profile.new() invalid.completed[c.accepted]=true invalid.completed[c.verified]=true invalid.completed[c.amend]=true
    assert(A.chronicleStage(Profile.read(invalid))==0)
    p.completed[c.record]=true assert(A.chronicleStage(Profile.read(p))==3,"ambiguous final rejected")
    print("PASS chronicle both endings, two actors, actual gate transitions, stopped verification, sealed progression, rejoin")
end
