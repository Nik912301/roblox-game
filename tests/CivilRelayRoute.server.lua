-- Actual first arrival to Thalas and protected port route at three phases.
-- No direct position/health writes in the route itself; explicit F only.
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local rule=A.civilRelay
assert(rule.minimum==120 and rule.maximum==520)
for case,phase in ipairs({0,20,40}) do
    local net=World.network();local p=Profile.new();p.seen.lab=true
    local n,t=net.nacre,net.thalas;t:step(phase)
    local s=n:add(41,"Pilot",p,"test")
    n:command(s,"launch");n:command(s,"nav",n.system.byId.gate.index)
    for i=1,3000 do if not s.nav then break end;n:step(1/30) end
    assert(not s.nav and s.mode=="space")
    n:command(s,"use");assert(s.world==t and p.system=="thalas")
    t:command(s,"nav",t.system.byId.port.index)
    local frames=0;local hailed=false
    for i=1,3000 do
        if not s.nav then break end
        t:step(1/30)
        local snap=t:snapshot(s)
        if snap.civilRelay then
            frames+=1
            assert(s.nav=="port" and snap.safe and not A.near(s.pos,t.system))
            assert(not p.completed[rule.receipt]) -- no automatic grant
            -- First route leaves the choice untouched; other phases explicitly hail.
            if case>1 and not hailed then
                local nav=s.nav;local cash=p.credits;local rep=p.rep["Артель"]
                t:command(s,"use")
                assert(p.completed[rule.receipt] and s.nav==nav and s.mode=="space")
                assert(p.credits==cash and p.rep["Артель"]==rep)
                assert(not t:snapshot(s).civilRelay)
                hailed=true
            end
        end
    end
    assert(frames>0 and s.mode=="dock" and not s.impactAt and p.credits==100 and p.rep["Артель"]==0)
    assert((p.completed[rule.receipt]==true)==(case>1))
    local read=Profile.read(p);assert((read.completed[rule.receipt]==true)==(case>1))
    print(("phase=%d offered=%d explicit=%s returned without impact"):format(phase,frames,tostring(hailed)))
end
-- Existing manual contact and high-priority interactions are unchanged.
local w=World.network().thalas;local p=Profile.new();p.system="thalas";p.seen.lab=true
local s=w:add(51,"Pilot",p,"test");w:command(s,"launch")
local b=w.haulers[1];local original=b.pos
local side=w.system.byId.gate.pos.Unit:Cross(Vector3.yAxis);if side.Z<0 then side=-side end
local function move(pos,nav) s.pos,s.vel,s.nav=pos,Vector3.zero,nav end
move(original-side*200,nil);assert(w:snapshot(s).civilRelay==b.name)
move(original-side*480,"port");assert(w:snapshot(s).civilRelay==b.name)
move(original-side*600,"port");assert(not w:snapshot(s).civilRelay)
move(original-side*20,"port");assert(not w:snapshot(s).civilRelay)
move(original-side*200,"rareCourier");assert(not w:snapshot(s).civilRelay)
w:command(s,"use");assert(not p.completed[rule.receipt] and s.nav=="rareCourier")
local unsafe=A.patrols[8].pos;b.pos=unsafe+side*200;move(unsafe,"port");assert(not A.protected(w.system,unsafe) and not w:snapshot(s).civilRelay)
b.pos=w.system.byId.port.pos+side*200;move(w.system.byId.port.pos,"port");assert(not w:snapshot(s).civilRelay)
w:command(s,"use");assert(s.mode=="dock" and not p.completed[rule.receipt])
w:command(s,"launch");p.completed[A.archiveKey(A.archiveTrail[1])]=true
local archive=A.archiveTrail[2];b.pos=archive.pos+side*200;move(archive.pos,nil);assert(not w:snapshot(s).civilRelay)
w:command(s,"use");assert(s.archiveScan and not p.completed[rule.receipt])
print("PASS real safe route radio, no auto receipt, explicit hail preserves nav, zero cash/rep, original fallback priority, reload and disallowed courses")
