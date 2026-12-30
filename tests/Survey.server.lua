local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local dt=1/30

local old=Profile.new()
old.visits=nil
for version=1,2 do
    old.version=version
    assert(A.surveyProgress(Profile.read(old))==0)
end
old.visits={garden=true,gate=true,unknown=true,gas=1,ice=false}
local clean=Profile.read(old)
assert(next(clean.visits)=="garden" and A.surveyProgress(clean)==1)
assert(not clean.visits.unknown and not clean.visits.gate and not clean.visits.gas)
local p=Profile.new()
assert(A.surveyLeg(p,"rune","echo").id=="lab")
p.seen.lab=true
assert(A.surveyLeg(p,"rune","echo").id=="gate")
p.system="thalas"
assert(A.surveyLeg(p,"rune","amber").id=="jade")
assert(A.surveyLeg(p,"nacre","ice").to=="nacre")
p.seen.jade=true
assert(A.surveyLeg(p,"rune","amber").id=="arch")
p.system="rune"
assert(A.surveyLeg(p,"nacre","ice").to=="thalas")

local w=World.new("thalas")
local scout=w:add(9,"Scout",Profile.new(),"test")
scout.p.system="thalas"
local garden=w.system.byId.garden
local function near(d)
    scout.pos=garden.pos+Vector3.new(0,d,0)
    scout.vel=Vector3.zero
end
near(garden.stop)
w:step(dt)
assert(not scout.p.visits.garden,"dock")
w:command(scout,"launch")
near(garden.radius+1)
w:step(dt)
assert(not scout.p.visits.garden,"outside radius")
near(garden.stop)
scout.vel=Vector3.new(0,20,0)
w:step(dt)
assert(not scout.p.visits.garden,"too fast")
w:input(scout,{0,0,0,0,true})
for _=1,3 do w:step(dt) end
assert(scout.p.visits.garden and scout.p.silk==0,"manual discovery")
local once=scout.seq
w:step(dt)
assert(scout.seq==once,"repeated notice")

local count=0
p=Profile.new()
p.seen.lab=true
for _,id in ipairs(A.guideOrder) do
    p.system=id
    if id=="rune" then p.seen.jade=true end
    for _,place in ipairs(A.guides[id].places) do
        local world=World.new(id)
        local s=world:add(10,"Explorer",p,"test")
        local site=A.surveyLeg(p,id,place.id)
        assert(site.id==place.id and not p.visits[site.id])
        world:command(s,"launch")
        world:command(s,"nav",site.index)
        for _=1,1200 do
            world:step(dt)
            if not s.nav then break end
            assert(not p.visits[site.id],"early discovery")
        end
        count+=1
        assert(s.mode=="space" and not s.nav and p.visits[site.id],"arrival "..site.id)
        assert(A.near(s.pos,world.system)==site and s.vel.Magnitude<=A.surveySpeed)
        assert(world:snapshot(s).p.visits[site.id] and string.find(s.message,"Атлас"))
        assert(not p.seen[site.id] and p.credits==100 and p.progress==0 and not next(p.chapter2.done),"quest state "..site.id)
        local seq=s.seq
        world:step(dt)
        assert(s.seq==seq)
        p=Profile.read(p)
        assert(A.surveyProgress(p)==count and p.system==id)
    end
    assert(A.surveyProgress(p,id)==2)
end
local n,total=A.surveyProgress(p)
assert(n==6 and n==total)
print("PASS Atlas: 6 routes, speed, range, manual stop, 1 notice, gate hints, profiles v1/v2, no quest or credit awards")

for i,stats in ipairs(A.ships) do
    local pilot=Profile.new()
    pilot.system,pilot.ship="thalas",i
    local world=World.new("thalas")
    local s=world:add(i,"Test",pilot,"test")
    world:command(s,"launch")
    s.pos,s.vel=Vector3.new(0,1000,0),Vector3.zero
    local function fly(frames,input)
        for _=1,frames do world:input(s,input) world:step(dt) end
        return s.vel:Dot(s.dir)/stats.speed
    end
    local forward=fly(9,{1})
    assert(math.abs(forward-(1-math.exp(-.30*1.8)))<.001)
    local drift=fly(3,{0})
    assert(math.abs(drift-forward*math.exp(-.082))<.001)
    assert(fly(5,{-1})<0,"reverse")
    local top=fly(95,{1})
    assert(top>.99 and top<=1.0001)
    assert(fly(10,{0,0,0,0,true})<.045,"brake")
    assert(fly(12,{0,0,0,0,true})==0,"rest")
end
print("PASS manual flight: 5 ships, 41-42% in 0.30s, same coast and top speed, reverse, brake, rest")
