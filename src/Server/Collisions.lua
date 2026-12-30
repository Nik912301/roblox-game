local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Obstacles=require(script.Parent.Obstacles)
local Collisions={}
-- Minimum closing speed, damage per unit over it, catastrophic impact speed.
local rules={
    planet={30,1.8,145,"Планета"},rock={24,1.15,205,"Астероид или обломок"},
    station={35,.74,285,"Конструкция"},gate={32,1,245,"Обод врат"},
    ship={45,.56,410,"Корабль"},beacon={15,.85,120,"Маяк"},crystal={12,1.2,100,"Кристалл"},
}
local function impact(w,b,kind,speed)
    local rule=rules[kind]
    if b.cargo or b.hp<=0 or speed<=rule[1] then return end
    local fatal=speed>=rule[3]
    if not fatal and w.time<(b.impactAt or 0) then return end
    b.impactAt,b.hit=w.time+.6,w.time
    local amount=math.ceil((speed-rule[1])*rule[2])
    if fatal then amount=b.shield+b.armor+b.hp end
    -- A convoy impact can damage its hull, but only a verified combat defeat opens cargo.
    if b.spec and b.spec.raid then amount=math.min(amount,math.max(0,b.shield+b.armor+b.hp-1)) end
    if amount<=0 then return end
    local left=amount
    for _,field in ipairs({"shield","armor","hp"}) do
        local n=math.min(left,b[field])
        b[field]-=n
        left-=n
        if left<=0 then break end
    end
    if b.hp<=0 then
        b.vel=Vector3.zero
        w:effect("boom",b.pos,b.pos)
        if b.p then
            b.mode,b.recover="down",w.time+4
            b.nav,b.scan,b.input=nil,nil,{}
            w:note(b,rule[4].."  /  корабль потерян  •  эвакуация в порт")
        else
            b.crashed=true
            b.respawn=w.time+32
        end
    else
        w:effect("impact",b.pos,b.pos)
        if b.p then w:note(b,rule[4].."  /  удар  −"..amount) end
    end
end

function Collisions.move(w,b,from)
    b.previous=from
    return Obstacles.resolve(w,b,from,b.p and 6 or 7,impact)
end

local function pair(w,a,b)
    if a.cargo and b.cargo then return end
    local diff=a.pos-b.pos
    local reach=(a.cargo and 9 or 7)+(b.cargo and 9 or 7)
    local start=a.previous-b.previous
    local change=diff-start
    local t=math.clamp(-start:Dot(change)/math.max(.0001,change:Dot(change)),0,1)
    if (start+change*t).Magnitude>=reach then return end
    -- First time of contact in relative motion, including two fast crossing ships.
    local normal=start
    if start.Magnitude>=reach then
        local h=math.sqrt(math.max(0,reach*reach-(start+change*t):Dot(start+change*t)))
        normal=start+change*math.max(0,t-h/math.max(.001,change.Magnitude))
    end
    normal=normal.Magnitude>.01 and normal.Unit or Vector3.xAxis
    local depth=math.max(0,reach-diff:Dot(normal))+.02
    local closing=math.max(0,-(a.vel-b.vel):Dot(normal))
    local share=if a.cargo then 0 elseif b.cargo then 1 else .5
    a.pos+=normal*depth*share
    b.pos-=normal*depth*(1-share)
    a.vel+=normal*closing*1.25*share
    b.vel-=normal*closing*1.25*(1-share)
    impact(w,a,"ship",closing)
    impact(w,b,"ship",closing)
end

local function gateTraffic(w)
    local route=w.system.byId.gate.pos
    local side=route.Unit:Cross(Vector3.yAxis)
    -- Keep both trade lanes on the far side of the port's -Z launch corridor.
    if side.Z<0 then side=-side end
    for i=1,2 do
        local rate=.084/math.sqrt(A.spacing)
        local a=w.time*rate+(i-1)*math.pi
        -- Leave the centreline clear for traffic entering the system.
        local pos=route*(.54+.35*math.cos(a))+side*(245+175*math.sin(a))
        -- The new civilian districts approach the return gate from both sides.
        -- Keep their charted routes clear by separating the two orbital lanes
        -- above/below the district flight plane; retain the physical hulls.
        if A.settlement and A.settlement.enabled and w.system.id==A.settlement.system then
            pos+=Vector3.yAxis*(i==1 and 900 or -900)
        end
        local tangent=side*(175*math.cos(a))-route*(.35*math.sin(a))
        local b=w.haulers[i] or {id="cargo"..i,cargo=true,mode="space",name="Артель 0"..i}
        b.previous,b.pos,b.dir,b.vel=b.pos or pos,pos,tangent.Unit,tangent*rate
        w.haulers[i]=b
    end
end

-- Distinct local service shuttles, in protected orbital lanes separated
-- from the old charted freight ellipse. No cargo, radio receipt or rewards.
function Collisions.traffic(w)
    if w.system.peaceful then gateTraffic(w) end
    local id=w.system.id
    if id~="nacre" and id~="thalas" and id~="rune" then return end
    local offset=w.system.peaceful and 2 or 0
    local height=id=="nacre" and 470 or 800
    local radius,rate=480,25/480
    for i=1,2 do
        local a=w.time*rate+(i-1)*math.pi
        local y=i==1 and height or -height
        local pos=Vector3.new(radius*math.cos(a),y,radius*math.sin(a))
        local tangent=Vector3.new(-math.sin(a),0,math.cos(a))
        local index=offset+i
        local b=w.haulers[index] or {id="service"..i,cargo=true,service=true,mode="space",name="Техслужба 0"..i}
        b.previous,b.pos,b.dir,b.vel=b.pos or pos,pos,tangent,tangent*25
        w.haulers[index]=b
    end
end

function Collisions.ships(w)
    local list={}
    for _,s in pairs(w.players) do
        if s.mode=="space" or s.mode=="surface" then table.insert(list,s) end
    end
    local playerCount=#list -- Player pairs are already unconditionally ghosted below.
    for _,e in ipairs(w.enemies) do if e.hp>0 then table.insert(list,e) end end
    for _,b in ipairs(w.haulers) do table.insert(list,b) end
    for i,a in ipairs(list) do
        for j=math.max(i+1,playerCount+1),#list do
            local b=list[j]
            if (a.mode or "space")== (b.mode or "space") and (a.cargo or a.hp>0) and (b.cargo or b.hp>0) then
                -- Player contact outside PvP must never grief cooperative
                -- launch, landing or protected traffic. Ghost only this pair.
                if a.p and b.p then continue end
                local convoy=if a.spec and a.spec.raid then a elseif b.spec and b.spec.raid then b else nil
                if convoy then
                    local pilot=if convoy==a then b else a
                    -- The raid convoy belongs only to actively consenting participants in its arena.
                    -- Other ships neither damage nor displace it; legacy pairs remain unchanged.
                    if not pilot.p or not (A.raid and A.raid.enabled) or not require(script.Parent.Raid).canFight(w,pilot,convoy) then continue end
                end
                pair(w,a,b)
            end
        end
    end
end

-- Every player must be outside the 2,850 m render envelope. If the
-- approaches are occupied, postpone this slot instead of teleporting it.
function Collisions.inbound(w,e)
    local best=-1
    local home=e.spec.home
    for _,axis in ipairs({Vector3.yAxis,-Vector3.yAxis,(Vector3.yAxis+Vector3.xAxis*.47).Unit,(-Vector3.yAxis-Vector3.xAxis*.47).Unit}) do
        local pos=home+axis*3200
        if pos.Magnitude>=w.system.edge then continue end
        local distance=math.huge
        for _,s in pairs(w.players) do
            if s.mode=="space" then distance=math.min(distance,(pos-s.pos).Magnitude) end
        end
        if distance<3050 then continue end
        for _,other in ipairs(w.enemies) do
            if other.hp>0 and (other.pos-pos).Magnitude<560 then distance=-1 end
        end
        -- Prefer a vertical entry so the return leg avoids the launch
        -- corridor, planets and the protected gateways.
        if distance>best then best=distance e.pos=pos end
        if best>=3200 then break end
    end
    if best<0 then return false end
    e.previous,e.dir,e.inbound=e.pos,(home-e.pos).Unit,true
    return true
end
return Collisions
