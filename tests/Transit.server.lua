-- Time instrumented from the same world ticks that advance live ships.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local times={}
do
    local p=Profile.new()
    local stats=A.stats(p)
    local port=A.byId.port
    local s={p=p,mode="space",nav="port",pos=Vector3.new(0,0,-4000),speed=0,vel=Vector3.zero,energy=100,drive="cruise"}
    local function read() return A.transit(s,stats) end
    local left,phase,eta=read()
    assert(left==4000-port.radius and phase=="cruise" and not eta,"stationary ETA")
    s.speed=680
    s.vel=Vector3.new(680,0,0)
    assert(not select(3,read()),"transverse movement")
    s.vel=Vector3.new(0,0,-680)
    assert(not select(3,read()),"moving away")
    s.vel=Vector3.new(0,0,680)
    local _,_,cruise=read()
    s.drive="boost"
    local _,boost,quick=read()
    assert(boost=="boost" and quick<cruise)
    s.energy=0
    assert(select(3,read())==cruise,"empty boost")
    s.drive=nil
    s.pos=Vector3.new(0,0,-port.radius)
    local at,approach,arrived=read()
    assert(at==0 and approach=="approach" and not arrived)
    s.nav="unknown"
    assert(read()==nil)
    s.mode="surface" s.nav="sample"
    assert(read()==nil)
    print("PASS ETA guards: port radius, stationary, transverse, reverse, charge, arrival, surface")
end
local function fly(id,destination,boost,ship)
    local p=Profile.new()
    p.system,p.ship=id,ship or 1
    local net=World.new(id)
    local s=net:add(21,"Transit",p,"test")
    local site=net.system.byId[destination]
    net:command(s,"launch")
    net:command(s,"nav",site.index)
    local peak,used=0,0
    local reports={}
    for tick=1,1500 do
        if boost then net:input(s,{0,0,0,0,false,true}) end
        net:step(1/30)
        peak=math.max(peak,s.vel.Magnitude)
        used=math.max(used,100-s.energy)
        if s.nav and tick%15==0 then
            local snap=net:snapshot(s)
            local left,phase,eta,zoneHint=A.transit(snap,s.stats)
            local radius=site.id=="port" and site.radius or site.stop+4
            assert(math.abs(left-math.max(0,(snap.pos-site.pos).Magnitude-radius))<.01)
            assert(phase and (not snap.drive or phase==snap.drive))
            if destination=="belt" then assert(not eta and zoneHint=="belt") end
            if eta then
                assert(eta>=1 and eta%1==0)
                table.insert(reports,{at=tick/30,estimate=eta})
            end
        end
        if not s.nav then
            assert(s.mode=="space" and A.near(s.pos,net.system)==site and s.vel.Magnitude<1,destination)
            assert(not s.impactAt,"impact "..destination)
            assert(A.transit(net:snapshot(s),s.stats)==nil,"old ETA after arrival")
            assert((#reports>0)==(destination~="belt"),destination)
            local worst=0
            for _,r in ipairs(reports) do
                local err=math.abs(r.estimate+r.at-tick/30)
                table.insert(times,err)
                worst=math.max(worst,err)
            end
            if worst>2 then print(("ETA deviation: %s %s %.1f"):format(destination,tostring(boost),worst)) end
            return tick/30,peak,used
        end
    end
    error("timeout "..destination)
end
for _,id in ipairs(A.guideOrder) do
    local sys=A.systems[id]
    assert(sys.sun.Magnitude>sys.edge+1500,"star inside sector")
    assert(sys.edge+1000<A.surface.Y,"surface too close")
    if sys.peaceful then assert(sys.safe==sys.edge) end
    for i,site in ipairs(sys.sites) do
        assert(site.pos.Magnitude+site.radius<sys.edge)
        assert(site.stop<site.radius and (not site.solid or site.solid<site.stop))
        for j=1,i-1 do
            local other=sys.sites[j]
            local gap=(site.pos-other.pos).Magnitude-site.radius-other.radius
            assert(gap>2000,"crowded sites "..site.id.."/"..other.id)
        end
    end
    for _,v in ipairs(sys.sites) do
        if v.id=="port" or v.id=="rift" or v.id=="wreck" then continue end
        local time,peak=fly(id,v.id,false)
        local quick,top,energy=fly(id,v.id,true)
        assert(energy>0 and top>peak and quick<time and peak<=950 and top<=1130)
        print(("%s %s %.0f m %.1f/%.1f s %.0f/%.0f m/s -%.0f energy"):format(id,v.id,v.pos.Magnitude,time,quick,peak,top,energy))
    end
end
for ship=1,#A.ships do
    local p=Profile.new()
    p.ship,p.system=ship,"thalas"
    local w=World.new(p.system)
    local s=w:add(31,"Brake",p,"test")
    w:command(s,"launch")
    w:command(s,"nav",w.system.byId.jade.index)
    for _=1,300 do
        w:input(s,{0,0,0,0,false,true})
        w:step(1/30)
        if s.drive=="boost" and s.vel.Magnitude>2.65*s.stats.speed then break end
    end
    local v=s.vel.Magnitude
    assert(s.drive=="boost" and v>2.65*s.stats.speed and s.energy<100)
    for _=1,18 do w:input(s,{0,0,0,0,true}) w:step(1/30) end
    assert(not s.nav and not s.drive and s.vel.Magnitude<v*.01,"manual brake")
    assert(A.transit(w:snapshot(s),s.stats)==nil,"old ETA after cancel")
    w:command(s,"nav",w.system.byId.gate.index)
    w:input(s,{0,1,0})
    w:step(1/30)
    assert(not s.nav and not s.drive,"manual turn")
end
table.sort(times)
assert(times[math.ceil(#times*.9)]<2,"drift on station departures")
print(("PASS ETA on %d snapshots: median %.2f s, p90 %.2f s, worst %.2f s"):format(#times,times[math.ceil(#times*.5)],times[math.ceil(#times*.9)],times[#times]))
print("PASS transit: clearances, 12 destinations, 5 ships, boost, brake, override")
