local A,World,Profile=modules.Atlas,modules.World,modules.Profile
local Collisions=modules.Collisions
assert(A.settlement.enabled and A.settlement.arena.enabled)
local diagnostic=false
local sys=A.systems.outlands
local minClear=math.huge
local hits,legs,eligibleFailures=0,0,0
local logs={}
local function log(line) table.insert(logs,line) end
local function run(a,b,setting,sail,phase)
    local fast=string.find(setting,"fast",1,true)
    local boost=string.find(setting,"boost",1,true)
    local p=Profile.new()
    p.system="outlands"; p.sail=sail
    if sail then p.seen.lab=true; p.seen.jade=true; p.chapter2.done.C03=true end
    if fast then p.ship=2; p.level.speed=4; p.sail=true end
    local net=World.new(sys.id)
    net.time=phase
    Collisions.traffic(net)
    local s=net:add(21,"qa",p,"test")
    net:command(s,"launch")
    if a.id~="port" then s.pos=a.pos-a.pos.Unit*a.stop s.vel=Vector3.zero end
    net:command(s,"nav",b.index)
    assert(s.nav==b.id,"route was not set")
    legs+=1
    for i=1,1300 do
        if boost then net:input(s,{0,0,0,0,false,true}) end
        local prev=s.pos
        net:step(1/30)
        local nearest=math.huge
        local nearId
        for _,h in ipairs(net.haulers) do
            local delta0=prev-h.previous
            local delta1=s.pos-h.pos
            local delta=delta1-delta0
            local t=math.clamp(-delta0:Dot(delta)/math.max(.0001,delta:Dot(delta)),0,1)
            local d=(delta0+delta*t).Magnitude
            if d<nearest then nearest,nearId=d,h.id end
        end
        minClear=math.min(minClear,nearest-16)
        if s.impactAt then
            hits+=1
            if sail then eligibleFailures+=1 end
            log(("IMPACT %s>%s %s sail=%s phase=%d t=%.2f x=%.1f y=%.1f z=%.1f nearest=%s %.2fm hp=%d shield=%d"):format(a.id,b.id,setting,tostring(sail),phase,i/30,s.pos.X,s.pos.Y,s.pos.Z,nearId or "none",nearest,s.hp,s.shield))
            -- Collisions.move checks static geometry first; the reported pair is
            -- only 16 meters apart, while every static obstacle is hundreds away.
            if diagnostic then
                local c=net.debugContact
                assert(c and (c.a=="cargo1" or c.a=="cargo2" or c.b=="cargo1" or c.b=="cargo2"),"not a traffic contact: "..(s.message or "").." nearest="..nearest)
                log(("PAIR %s/%s true sweep %.2fm closure %.1fm/s"):format(tostring(c.a),tostring(c.b),c.d,c.closing))
            end
            if not diagnostic then error("damaging traffic contact") end
            return
        end
        if not s.nav then
            assert(s.mode~="down" and A.near(s.pos,sys)==b,"route did not arrive")
            return
        end
    end
    error("route stalled "..a.id..">"..b.id)
end

-- Exact original route fixture conditions; then real eligible pilots at
-- different world times where cargo drift can cross the approach.
for _,setting in ipairs({"base","boost"}) do
    run(sys.byId.logistics,sys.byId.gate,setting,false,0)
end
for _,phase in ipairs({0,5,10,20,30,45,60,90,120}) do
    for _,setting in ipairs({"base","fast","boost","fast boost"}) do
        run(sys.byId.logistics,sys.byId.gate,setting,true,phase)
    end
end
if not diagnostic then
    for _,a in ipairs(sys.sites) do
        for _,b in ipairs(sys.sites) do
            if a~=b then
                for _,setting in ipairs({"base","fast","boost","fast boost"}) do
                    run(a,b,setting,true,0)
                end
            end
        end
    end
    assert(hits==0 and minClear>100,"insufficient physical separation")
    -- Entire orbital period, not merely the specific planned routes.
    local w=World.new(sys.id)
    local period=2*math.pi/(.084/math.sqrt(A.spacing))
    local siteClear=math.huge
    for i=0,720 do
        w.time=period*i/720
        Collisions.traffic(w)
        local contacts=w:contacts()
        for j,h in ipairs(w.haulers) do
            assert(contacts[j].id==h.id and (contacts[j].pos-h.pos).Magnitude==0 and (contacts[j].dir-h.dir).Magnitude==0,
                "render contacts diverged from physical hulls")
            assert(not A.pvpSector(sys,h.pos),"cargo entered PvP arena")
            assert((h.pos-A.settlement.arena.pos).Magnitude>A.settlement.arena.r+A.settlement.arena.buffer+9,"cargo entered arena buffer")
            for _,site in ipairs(sys.sites) do
                siteClear=math.min(siteClear,(h.pos-site.pos).Magnitude-site.radius-9)
                if site.previewPos then siteClear=math.min(siteClear,(h.pos-site.previewPos).Magnitude-200-9) end
            end
            for _,project in pairs(A.settlement.projects) do
                siteClear=math.min(siteClear,(h.pos-project.pos).Magnitude-project.radius-9)
            end
        end
    end
    assert(siteClear>100,"cargo entered a district, project, dock or gate envelope")
    log(("PASS 721 full-orbit samples / 2 haulers, minimum site/project clearance %.1fm, server contacts exactly match hull positions"):format(siteClear))
    -- Old civil paths must remain byte-equivalent to the original formula.
    for id,system in pairs(A.systems) do
        if id=="outlands" or not system.peaceful then continue end
        local w=World.new(id)
        local route=system.byId.gate.pos
        local side=route.Unit:Cross(Vector3.yAxis)
        if side.Z<0 then side=-side end
        for _,t in ipairs({0,10,30,60,120}) do
            w.time=t Collisions.traffic(w)
            for i,h in ipairs(w.haulers) do
                local rate=.084/math.sqrt(A.spacing)
                local a=t*rate+(i-1)*math.pi
                local expected=route*(.54+.35*math.cos(a))+side*(245+175*math.sin(a))
                assert((h.pos-expected).Magnitude<.001,"old traffic path changed")
                assert((h.vel-(side*(175*math.cos(a))-route*(.35*math.sin(a)))*rate).Magnitude<.001,"old traffic velocity changed")
            end
        end
    end
    log(("PASS %d new routes, zero impacts, minimum swept cargo hull clearance %.1fm, old civil paths unchanged"):format(legs,minClear))
else
    assert(hits>=2 and eligibleFailures>0,"did not reproduce fixture and real eligible pilot collision")
    log(("REPRODUCED %d of %d routes, %d legally eligible failures; min swept clearance %.2fm"):format(hits,legs,eligibleFailures,minClear))
end
return table.concat(logs,"\n").."\nPASS settlement traffic regression"
