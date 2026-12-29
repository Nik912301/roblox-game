local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Obstacles=require(script.Parent.Obstacles)
local Flight={}
local V=Vector3.new
local zero=Vector3.zero
local front=V(0,0,-1)

function Flight.loss(s)
    if s.mode=="down" and not s.lossApplied then
        s.p.ore=s.rescuedOre or s.p.ore
        s.world:note(s,"Эвакуация в порт  /  груз спасён")
        s.lossApplied=true
    end
end

function Flight.reset(s)
    Flight.loss(s)
    s.lossApplied=nil
    local stats=A.stats(s.p)
    s.stats=stats
    s.shield,s.hp,s.armor=stats.shield,stats.hp,stats.armor
    s.energy,s.ammo=100,A.rockets
    s.pos,s.vel,s.dir=zero,zero,front
    s.mode,s.nav,s.target,s.track="dock",nil,nil,false
    s.scan=nil
    s.input={}
    s.hit,s.fire,s.rocket,s.lock=-100,0,0,0
    s.bank,s.yawRate,s.pitchRate=0,0,0
    s.recover,s.impactAt=nil,nil
    s.drive,s.cooling=nil,false
end

function Flight.launch(s)
    Flight.reset(s)
    s.mode="space"
    s.pos=V(0,0,-115)
    s.vel=front*42
end

function Flight.land(s)
    s.mode,s.pos,s.vel,s.dir="surface",A.surface,zero,front
    s.target,s.nav,s.track=nil,nil,false
    s.input={}
    s.bank,s.yawRate,s.pitchRate=0,0,0
end

function Flight.leave(s)
    local site=s.p.system=="rune" and A.systems.rune.byId.amber or A.byId.ice
    s.mode,s.pos,s.vel,s.dir="space",site.pos-site.pos.Unit*site.stop,zero,-site.pos.Unit
    s.bank,s.yawRate,s.pitchRate=0,0,0
    s.input={}
    s.nav=nil
    s.scan=nil
end

local function approach(value,target,step)
    return value+math.clamp(target-value,-step,step)
end

local function turn(s,goal,yaw,pitch,dt)
    local rate=s.stats.turn*dt
    local h=math.atan2(s.dir.X,-s.dir.Z)
    local p=math.asin(math.clamp(s.dir.Y,-1,1))
    if goal then
        local delta=math.atan2(goal.X,-goal.Z)-h
        yaw=math.clamp(math.atan2(math.sin(delta),math.cos(delta))/rate,-1,1)
        pitch=math.clamp((math.asin(math.clamp(goal.Y,-1,1))-p)/rate,-1,1)
    else
        local blend=1-math.exp(-dt*10)
        yaw=s.yawRate+(yaw-s.yawRate)*blend
        pitch=s.pitchRate+(pitch-s.pitchRate)*blend
    end
    s.yawRate,s.pitchRate=yaw,s.mode=="surface" and 0 or pitch
    h+=yaw*rate
    p=s.mode=="surface" and 0 or math.clamp(p+pitch*rate,-1.535,1.535)
    s.dir=V(math.sin(h)*math.cos(p),math.sin(p),-math.cos(h)*math.cos(p))
    s.bank=approach(s.bank,-yaw*.58,dt*3)
end

local function confine(s,center,r)
    local d=s.pos-center
    if d.Magnitude>r then
        local normal=d.Magnitude<.001 and front or d.Unit
        s.pos=center+normal*r
        s.vel-=normal*s.vel:Dot(normal)
    end
end

function Flight.step(s,dt,t,enemies)
    if s.mode=="dock" or s.mode=="down" then return end
    local system=A.systems[s.p.system]
    local surface=s.mode=="surface"
    local u=s.input
    if t-(u.time or -10)>.55 then u={} end
    local thrust,yaw,pitch=u.thrust or 0,u.yaw or 0,u.pitch or 0
    local brake=u.brake
    if thrust~=0 or yaw~=0 or pitch~=0 or brake then s.nav=nil end
    if yaw~=0 or pitch~=0 then s.track=false end
    local target=enemies[s.target]
    if not target or target.hp<=0 or (s.pos-target.pos).Magnitude>1900 then
        s.target,s.track,s.lock=nil,false,0
        target=nil
    end
    local goal
    local speed=surface and 86 or s.stats.speed
    local autoVelocity
    s.drive=nil
    if s.energy>=30 then s.cooling=false end
    if s.nav then
        local site=system.byId[s.nav]
        if surface then
            site=s.nav=="sample" and {pos=A.surface+A.samples[s.sample],stop=42} or A.beacons[s.p.beacons+1]
        end
        if not site then s.nav=nil return end
        local d=site.pos-s.pos
        if d.Magnitude<=A.arrivalRadius(site) then
            local dock=s.nav=="port"
            s.nav=nil
            s.vel=zero
            if dock then return "dock" end
            return "arrival"
        end
        local limit,clear
        goal,limit,clear=Obstacles.course(s,d.Unit,d.Magnitude-site.stop)
        local cruise=s.p.sail and not surface and 1.6875 or 1.35
        local top=speed*cruise
        if not surface then
            top,s.drive=A.driveLimit(top,clear,limit,u.boost and not s.cooling and s.energy>1)
        end
        autoVelocity=goal*math.min(top,(d.Magnitude-site.stop)*2.5,limit)
    elseif target and s.track then
        local delta=target.pos-s.pos
        if delta.Magnitude>.01 then goal=delta.Unit end
    end
    turn(s,goal,yaw,pitch,dt)
    local boost=u.boost and thrust>0 and s.energy>1 and not surface
    if s.drive=="boost" then
        s.energy=math.max(0,s.energy-dt*28)
        if s.energy<=1 then s.cooling=true end
    elseif boost then
        speed*=1.75
        s.energy=math.max(0,s.energy-dt*28)
    else
        s.energy=math.min(100,s.energy+dt*13)
    end
    if t-s.hit>5 then s.shield=math.min(s.stats.shield,s.shield+dt*12) end
    if autoVelocity then
        s.vel=s.vel:Lerp(autoVelocity,1-math.exp(-dt*5))
    elseif brake then
        s.vel*=math.exp(-dt*9.5)
        if s.vel.Magnitude<.5 then s.vel=zero end
    else
        local v=s.dir*thrust
        local response=thrust==0 and .82 or (s.vel:Dot(v)<0 and 4.1 or 3.2)
        s.vel=s.vel:Lerp(v*speed,1-math.exp(-dt*response))
    end
    s.pos+=s.vel*dt
    if surface then
        confine(s,A.surface,740)
    else
        confine(s,zero,system.edge)
        if target then
            local d=target.pos-s.pos
            if d.Magnitude>.01 and d.Magnitude<A.rocketRange and d.Unit:Dot(s.dir)>.85 then
                s.lock=math.min(1,s.lock+dt*1.5)
            else s.lock=0 end
        end
    end
end
return Flight
