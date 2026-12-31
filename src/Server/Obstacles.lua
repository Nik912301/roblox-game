local A=require(game.ReplicatedStorage.Perigee.Atlas)
local rocks=require(game.ReplicatedStorage.Perigee.DebrisField)
local PortHubGeometry=require(game.ReplicatedStorage.Perigee.PortHubGeometry)
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local Obstacles={}
local cache={}
-- Outer bounds are used for course changes. Narrow checks keep the tunnels open.
function Obstacles.forSystem(sys)
    if cache[sys.id] then return cache[sys.id] end
    local zones={space={},surface={}}
    cache[sys.id]=zones
    local zone
    local function add(pos,r,kind,id,mode)
        zone={pos=pos,r=r,kind=kind,id=id}
        table.insert(zones[mode or "space"],zone)
    end
    local function box(cf,size)
        zone.parts=zone.parts or {}
        table.insert(zone.parts,{cf=cf,half=size*.5})
    end
    local function ring(axis,r,width,height,n)
        for i=1,n do
            box(axis*R(0,i*math.pi*2/n,0)*C(0,0,r),V(2.02*r*math.tan(math.pi/n),height,width))
        end
    end
    add(V(0,0,45),sys.id=="rune" and 300 or 206,"station","port")
    local physicalR2=PortHubGeometry.enabled and sys.id=="outlands"
    local dockZone=zone
    if not physicalR2 then
    for _,part in ipairs(workspace.Haven:GetChildren()) do
        if part:IsA("BasePart") and part.Material~=Enum.Material.Neon then box(part.CFrame,part.Size) end
    end
    box(C(75,35,-8),V(56,20,33))
    box(C(0,0,122),V(24,24,36))
    ring(C(0,0,122)*R(math.pi/2,0,0),39,8,7,24)
    if sys.id=="thalas" then
        ring(C(0,0,53)*R(math.pi/2,0,0),189,5,12,32)
        for i=-1,1,2 do
            for j=-1,1,2 do box(C(i*96,j*90,45)*R(0,0,-i*j*.68),V(26,158,36)) end
        end
    elseif sys.id=="rune" then
        ring(C(0,0,56)*R(math.pi/2,0,0),190,5,4,24)
        for i=1,8 do
            box(C(0,0,56)*R(0,0,i*math.pi/4)*C(0,213,0),V(16,142,28))
        end
    end
    end
    -- Every opaque exterior box is shared by the client and the server.
    -- Never use port's ID: collision there is an intentional dock shortcut.
    if PortHubGeometry.enabled==true then
        for _,row in ipairs(PortHubGeometry[sys.id] or {}) do
            if row.dock then zone=dockZone else add(row.center,row.size.Magnitude*.5,"station",row.id) end
            box(row.cf or C(row.center),row.size)
            if row.shape=="disc" then zone.parts[#zone.parts].cylinder=true end
        end
    end
    for _,site in ipairs(sys.sites) do
        local id,p=site.id,site.pos
        if site.solid then
            add(p,site.solid,"planet",id)
            if id=="amber" then add(p+V(-6,20,0)*site.solid/16,2.5*site.solid/16,"rock") end
        elseif site.to then
            local axis=CFrame.lookAt(p,Vector3.zero)*R(math.pi/2,0,0)
            add(p,site.tag=="ГАЛАКТИКА" and 135 or 120,"gate",id)
            box(axis*C(91,23,0)*R(-math.pi/2,0,0),V(19,22,8))
            ring(axis,89,21,24,24)
            for i=0,5 do box(axis*R(0,i*math.pi/3,0)*C(0,0,98),V(23,44,37)) end
            if site.tag=="ГАЛАКТИКА" then
                ring(axis*C(0,-14,0),116,4,4,12)
                ring(axis*C(0,14,0),128,3,7,12)
            end
        elseif id=="lab" then
            add(p,100,"station",id)
            local cf=C(p)*R(.32,-.6,.18)
            box(cf*C(0,-66,0),V(43,38,19))
            box(cf*C(0,62,0),V(68,10,19))
            ring(cf,81,12,14,24)
            box(cf,V(18,107,18))
            box(cf,V(34,34,34))
            for i=0,3 do
                local base=cf*R(0,i*math.pi/2,0)
                box(base*C(43,0,0),V(80,7,11))
                box(base*C(0,34,48),V(34,4,83))
            end
        elseif id=="garden" then
            add(p,103,"station",id)
            local farm=C(p)*R(.2,-.4,.28)
            for i=1,3 do box(farm*R(0,math.pi*2*i/3,0)*C(0,14,48),V(24,16,33)) end
            ring(farm,77,16,14,24)
            box(farm,V(44,76,44))
            box(farm,V(192,17,14))
        elseif id=="echo" then
            add(p,90,"station",id)
            box(C(p),V(28,28,28))
            for i=0,2 do ring(C(p)*R(0,i*math.pi/3,.88),66+i*7,6,8,16) end
        elseif id=="wreck" then
            add(p,114,"rock",id)
            local wreck=C(p)*R(.34,1.8,.72)
            box(wreck,V(54,53,184))
            for i=0,11 do
                if i~=3 and i~=4 and i~=8 then box(wreck*R(0,0,i*math.pi/6)*C(0,58,0),V(30,8,12)) end
            end
        end
    end
    if sys.id=="nacre" then
        local pos=A.byId.beltOuter.pos
        add(pos,66,"rock","beltOuter")
        for i=-1,1 do box(C(pos)*R(-.26,.5,.1)*C(i*29,0,0)*R(.18*i,0,-.7*i),V(25,21,40)) end
    end
    for _,pirates in ipairs(A.patrols) do
        if pirates.base and pirates.system==sys.id then add(pirates.pos,68,"station",pirates.id) end
    end
    for _,rock in ipairs(rocks[sys.id]) do add(rock.pos,rock.size*.70,"rock") end
    if sys.id=="rune" then
        for _,b in ipairs(A.beacons) do add(b.pos,21,"beacon",nil,"surface") end
    elseif sys.id=="nacre" then
        for _,p in ipairs(A.samples) do add(A.surface+p,15,"crystal",nil,"surface") end
    end
    return zones
end

-- Steer toward the closest clear tangent before the velocity response catches up.
function Obstacles.course(s,goal,distance)
    local nearest,avoid,limit=math.huge,goal,math.huge
    local clear=distance
    local rockGap,away=56,nil
    local margin=s.mode=="surface" and 12 or math.max(29,s.vel.Magnitude*.12)
    for _,zone in ipairs(s.world.zones[s.mode]) do
        if zone.id and zone.id==s.nav then continue end
        local delta=zone.pos-s.pos
        local gap=delta.Magnitude-zone.r
        clear=math.min(clear,gap)
        if zone.kind=="rock" and gap<rockGap and delta.Magnitude>.01 then
            rockGap,away=gap,-delta.Unit
        end
        local along=delta:Dot(goal)
        if zone.kind=="rock" and along>=-zone.r then
            -- In a cluster a turn around one stone can expose another.
            limit=math.min(limit,math.max(48,gap*1.65))
        end
        if along<=0 then continue end
        local radius=zone.r+margin
        local side=goal*along-delta
        local offset=side.Magnitude
        if offset>=radius or along-radius>distance or along-radius>nearest then continue end
        if offset<.1 then
            side=goal:Cross(Vector3.yAxis)
            if side.Magnitude<.01 then side=Vector3.xAxis end
        end
        local tangent=math.sqrt(math.max(0,delta:Dot(delta)-radius*radius))
        local angle=math.atan2(radius,tangent)-math.atan2(offset,along)
        avoid=goal*math.cos(angle)+side.Unit*math.sin(angle)
        nearest=along-radius
    end
    -- The tangent past one rock may point into its neighbour. Slide along the
    -- nearest surface before the six-metre hull reaches it, even on a side pass.
    if away then
        local outward=avoid:Dot(away)
        local minimum=math.clamp((20-rockGap)/36,-1,.7)
        if outward<minimum then
            local tangent=avoid-away*outward
            if tangent.Magnitude<.001 then tangent=away:Cross(Vector3.yAxis) end
            if tangent.Magnitude<.001 then tangent=Vector3.xAxis end
            avoid=tangent.Unit*math.sqrt(1-minimum*minimum)+away*minimum
        end
    end
    return avoid,limit,clear
end

local function push(pos,part,r)
    local q=part.cf:PointToObjectSpace(pos)
    local h=part.half
    if part.cylinder then
        local y,z=math.abs(q.Y),math.abs(q.Z)
        local a,b=h.Y,h.Z;local aa,bb=a*a,b*b
        local f=(y/a)^2+(z/b)^2
        local x=math.clamp(q.X,-h.X,h.X);local cy,cz=y,z
        if f>1 then
            local lo,hi=0,math.sqrt(aa*y*y+bb*z*z)
            for _=1,16 do
                local t=(lo+hi)*.5
                if (a*y/(aa+t))^2+(b*z/(bb+t))^2>1 then lo=t else hi=t end
            end
            cy=aa*y/(aa+hi);cz=bb*z/(bb+hi)
        end
        local closest=Vector3.new(x,q.Y<0 and -cy or cy,q.Z<0 and -cz or cz)
        local off=q-closest;local d=off.Magnitude
        if d>=r then return end
        if d>1e-5 then return part.cf:VectorToWorldSpace(off/d),r-d end
        local radial=math.sqrt(f)
        local sy,sz
        if radial>1e-5 then sy,sz=q.Y/radial,q.Z/radial else sy,sz=0,b end
        local delta=Vector3.new(0,sy-q.Y,sz-q.Z);local edge=delta.Magnitude
        local cap=h.X-math.abs(q.X)
        if cap<=edge then return part.cf:VectorToWorldSpace(q.X<0 and -Vector3.xAxis or Vector3.xAxis),r+cap end
        local n=edge>1e-5 and delta/edge or Vector3.new(0,sy/aa,sz/bb).Unit
        return part.cf:VectorToWorldSpace(n),r+edge
    end
    local offset=q-q:Max(-h):Min(h)
    local d=offset.Magnitude
    if d>=r then return end
    if d>.0001 then return part.cf:VectorToWorldSpace(offset/d),r-d end
    local gap=h-q:Abs()
    local m=math.min(gap.X,gap.Y,gap.Z)
    local normal=if m==gap.X then Vector3.xAxis elseif m==gap.Y then Vector3.yAxis else Vector3.zAxis
    return part.cf:VectorToWorldSpace(q:Dot(normal)<0 and -normal or normal),r+m
end

-- Substeps are shorter than the hull radius even at maximum cruise speed.
function Obstacles.resolve(w,body,from,r,impact)
    local step=body.pos-from
    local count=math.max(1,math.ceil(step.Magnitude/(r*.75)))
    local pos=from
    step/=count
    local zones=w.zones[body.mode or "space"]
    -- A first genuine overlap always returns from this move; before it,
    -- pos follows the original unmodified substeps. Cull only zones whose
    -- enclosing sphere misses that complete swept bounding box, in original
    -- order. Use the same repeated Vector3 additions as the narrow loop,
    -- with a one-metre guard for float rounding at ordinary map coordinates.
    if count>=3 and count<=64 and from.Magnitude<100000 and body.pos.Magnitude<100000 then
        local last=from
        for _=1,count do last+=step end
        local lo,hi=from:Min(last),from:Max(last)
        local nearby={}
        for _,zone in ipairs(zones) do
            local q,reach=zone.pos,zone.r+r+1
            if q.X<lo.X-reach or q.X>hi.X+reach or q.Y<lo.Y-reach or q.Y>hi.Y+reach
                or q.Z<lo.Z-reach or q.Z>hi.Z+reach then continue end
            table.insert(nearby,zone)
        end
        zones=nearby
    end
    for _=1,count do
        pos+=step
        for _,zone in ipairs(zones) do
            local delta=pos-zone.pos
            local d=delta.Magnitude
            if d>=zone.r+r then continue end
            if zone.parts then
                -- Resolve the most head-on panel first, then any adjacent seams.
                local strongest
                for _=1,3 do
                    local normal,depth,speed
                    for _,part in ipairs(zone.parts) do
                        local n,overlap=push(pos,part,r)
                        if n then
                            local closing=math.max(0,-body.vel:Dot(n))
                            if not speed or closing>speed or (closing==speed and overlap>depth) then
                                normal,depth,speed=n,overlap,closing
                            end
                        end
                    end
                    if not normal then break end
                    if zone.id=="port" and body.nav=="port" then return "dock" end
                    strongest=strongest or speed
                    pos+=normal*(depth+.025)
                    body.vel+=normal*(1.25*speed)
                end
                if not strongest then continue end
                body.pos=pos
                impact(w,body,zone.kind,strongest)
                return
            end
            local normal=if d>.001 then delta/d else Vector3.xAxis
            pos+=normal*(zone.r+r-d+.025)
            local speed=math.max(0,-body.vel:Dot(normal))
            body.vel+=normal*(1.25*speed)
            body.pos=pos
            impact(w,body,zone.kind,speed)
            return
        end
    end
end
return Obstacles
