local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local V=Vector3.new
local function near(a,b) return math.abs(a-b)<.001 end
local function setup(i)
    local p=Profile.new()
    p.ship,p.owned[tostring(i)],p.system=i,true,"thalas"
    local w=World.new(p.system)
    local s=w:add(i,"Acceleration",p,"test")
    w:command(s,"launch")
    s.pos,s.vel=V(0,1000,0),Vector3.zero
    return w,s
end
local function step(w,s,boost)
    w:input(s,{1,0,0,0,false,boost})
    w:step(1/30)
end
for i=1,#A.ships do
    local w,s=setup(i)
    local base=s.stats.speed
    local maximum=base*1.45
    s.energy=50
    step(w,s,false)
    assert(near(s.vel.Magnitude,base*(1-math.exp(-1.8/30))))
    assert(near(s.energy,50+13/30))
    s.pos,s.vel,s.energy=V(0,1000,0),s.dir*base,100
    local reached
    for tick=1,105 do
        step(w,s,true)
        local extra=s.vel:Dot(s.dir)-base
        assert(near(extra,(maximum-base)*(1-math.exp(-.85*tick/30))))
        assert(near(s.energy,100-28*tick/30))
        if not reached and extra>=.9*(maximum-base) then reached=tick/30 end
    end
    assert(reached and reached>=2.7 and reached<=2.75)
    assert(s.vel.Magnitude>=.98*maximum and s.vel.Magnitude<maximum)
    local endSpeed=s.vel.Magnitude
    step(w,s,false)
    assert(near(s.vel.Magnitude,base+(endSpeed-base)*math.exp(-1.8/30)))
    assert(near(s.energy,2+13/30))
    -- Boost still preserves lateral steering and reverse braking dynamics.
    w,s=setup(i)
    s.vel=s.dir*base+V(50,0,0)
    step(w,s,true)
    assert(near(s.vel.X,50*math.exp(-1.35/30)))
    w,s=setup(i)
    s.vel=-s.dir*base
    step(w,s,true)
    assert(near(s.vel:Dot(s.dir),maximum+(-base-maximum)*math.exp(-4.1/30)))
    print(("%s: normal %.0f, target %.0f, t90 old %.2fs / new %.2fs"):format(A.ships[i].name,base,maximum,math.log(10)/1.35,reached))
end
local s=A.ships
assert(s[1].armor==0 and s[1].rockets==0 and s[1].shield<s[2].shield and s[1].gun<s[2].gun)
assert(s[4].speed<s[1].speed*.5 and s[4].turn<s[1].turn*.5 and s[4].hold>s[1].hold*3)
assert(A.special[4].hold>0 and A.special[4].penalty>0)
print("PASS manual boost, unchanged hull roles, steering, coast, reserve energy and regen")
