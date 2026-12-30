-- Local Studio only. No live player state or production storage.
local World=require(script.Parent.World)
local Profile=require(script.Parent.Profile)
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Http=game:GetService("HttpService")
local V=Vector3.new
local function run()
    local function reload(p) return Profile.read(Http:JSONDecode(Http:JSONEncode(p))) end
    local p=Profile.new()
    p.completed=nil
    p=reload(p)
    assert(p.job==A.jobIndex.ore and p.jobId=="ore","starter contract")
    Profile.progress(p,"ore",6)
    p=reload(p)
    Profile.port(p,"cancel",2)
    assert(p.progress==6 and p.job==2,"claim lost")
    Profile.port(p,"job",2)
    p=reload(p)
    Profile.port(p,"job",2)
    Profile.progress(p,"ore",6)
    Profile.port(p,"job",2)
    assert(p.completed.ore and p.job==0 and p.credits==155,"duplicate payout")
    print("[FlightQA] PASS claim before/after reload")
    local w=World.new()
    local s=w:add(31,"QA",p,"test")
    local function step(n)
        for _=1,n or 1 do w:step(1/30) end
    end
    w:command(s,"launch")
    w:input(s,{0,1,0,1})
    step()
    assert(s.dir.X>0 and s.dir.X<.04 and s.pos.Y==0,"turn smoothing / lift")
    step(8)
    assert(s.dir.X>.3 and s.pos.Y==0)
    local function hit(pos,vel)
        s.pos,s.vel,s.input,s.impactAt=pos,vel,{},nil
        s.shield,s.armor,s.hp=s.stats.shield,s.stats.armor,s.stats.hp
        step()
        return s.stats.shield-s.shield+s.stats.armor-s.armor+s.stats.hp-s.hp
    end
    local wall=hit(V(45,0,-66),V(0,0,100))
    assert(wall>0 and s.vel.Z<0,("station rim %g / %g / %g"):format(wall,s.pos.Z,s.vel.Z))
    local stone=require(game.ReplicatedStorage.Perigee.DebrisField).nacre[1]
    local rock=hit(stone.pos+V(0,0,stone.size*.7+7),V(0,0,-100))
    assert(rock>wall and s.vel.Z>0,"rock severity")
    local gate=A.byId.gate
    local dir=gate.pos.Unit
    assert(hit(gate.pos-dir*2,dir*160)==0,"gate opening")
    local rim=CFrame.lookAt(gate.pos,Vector3.zero).RightVector
    assert(hit(gate.pos+rim*90-dir*24,dir*550)>0,"swept gate")
    if s.mode=="down" then step(122) w:command(s,"launch") end
    p.cells,p.ore,p.silk=4,4,4
    local ice=A.byId.ice
    hit(ice.pos+V(0,0,730),V(0,0,-190))
    assert(s.mode=="down" and s.hp==0 and s.vel.Magnitude==0,"planet")
    assert(p.ore==4 and p.cells==4 and p.silk==4 and w:snapshot(s).recoverIn==4,("evacuation state %d %d %d %s"):format(p.ore,p.cells,p.silk,tostring(w:snapshot(s).recoverIn)))
    step(118)
    assert(s.mode=="down")
    step(5)
    assert(s.mode=="dock" and s.hp==math.ceil(s.stats.hp*.25) and s.shield==s.stats.shield and not s.nav and not s.recover)
    assert(p.ore==4 and p.cells==4 and p.silk==4 and p.completed.ore,"recovery")
    print("[FlightQA] PASS controls, hull, gate, rock, planet, recovery")
    local e=w.enemies[1]
    e.hp,e.respawn=0,w.time
    w:command(s,"launch")
    s.pos=e.spec.home
    step()
    e=w.enemies[1]
    local distance=(s.pos-e.pos).Magnitude
    assert(distance>=3000,"popped into patrol")
    step(35)
    assert((s.pos-e.pos).Magnitude<distance,"not inbound")
    local other=w:add(32,"other",Profile.new(),"test")
    w:command(other,"launch")
    other.pos,other.vel=V(20,800,400),V(-510,0,0)
    s.pos,s.vel=V(-20,800,400),V(510,0,0)
    local hpA,hpB,armorA,armorB,shieldA,shieldB=s.hp,other.hp,s.armor,other.armor,s.shield,other.shield
    step()
    assert(s.mode=="space" and other.mode=="space" and s.hp==hpA and other.hp==hpB and s.armor==armorA and other.armor==armorB and s.shield>=shieldA and other.shield>=shieldB,"cooperative crossing hulls must not cause damage")
    local t=World.new("thalas")
    local a=t:add(41,"test",Profile.new(),"test")
    a.p.system="thalas"
    t:command(a,"launch")
    local b=t.haulers[1]
    a.pos,a.vel=b.pos+V(0,18,0),V(0,-120,0)
    t:step(1/30)
    assert((a.pos-b.pos).Magnitude>=15.99 and a.shield<a.stats.shield,"traffic")
    print("[FlightQA] PASS inbound NPC, two ships, civilian traffic")
    local iceWorld=World.new()
    local guest=iceWorld:add(52,"sample",Profile.new(),"test")
    iceWorld:command(guest,"launch")
    guest.pos=ice.pos-ice.pos.Unit*ice.stop
    iceWorld:command(guest,"use")
    iceWorld:command(guest,"sample")
    for _=1,180 do iceWorld:step(1/30) end
    assert(guest.mode=="surface" and not guest.nav and (guest.pos-A.surface-A.samples[1]).Magnitude<66)
    iceWorld:command(guest,"use")
    assert(guest.sample==2,"quick sample")
    guest.pos,guest.vel=A.surface+A.samples[2]+V(22,0,0),V(-80,0,0)
    iceWorld:step(1/30)
    assert(guest.vel.X>0 and guest.shield<guest.stats.shield,"surface collision")
    print("[FlightQA] PASS sample navigation and surface collision")
    for id,system in pairs(A.systems) do
        for _,site in ipairs(system.sites) do
            if site.id=="port" or site.id=="rift" or site.id=="wreck" then continue end
            local net=World.new(id)
            local pilot=net:add(50,"route",Profile.new(),"test")
            pilot.p.system=id
            net:command(pilot,"launch")
            net:command(pilot,"nav",site.index)
            for _=1,1300 do
                net:step(1/30)
                if not pilot.nav then break end
            end
            assert(pilot.mode=="space" and A.near(pilot.pos,system)==site,"failed route "..id.."/"..site.id)
            net:command(pilot,"home")
            for _=1,1300 do
                net:step(1/30)
                if not pilot.nav then break end
            end
            assert(pilot.mode=="dock" and pilot.hp>=math.ceil(pilot.stats.hp*.25),"return "..site.id)
        end
    end
    print("[FlightQA] PASS all port departures and returns")
end
local ok,msg=xpcall(run,debug.traceback)
if not ok then warn("[FlightQA] FAIL "..tostring(msg)) end
