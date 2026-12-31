-- Isolated server-only freight route proof. No wallet, payout, remote command,
-- persistent state, crew or public-game integration. Trusted caller must
-- authorize durable manifest/ship/rental separately before invoking start.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Rules=require(game.ReplicatedStorage.Perigee.SettlementRules)
local Profile=require(script.Parent.Profile)
local Flight=require(script.Parent.Flight)
local Obstacles=require(script.Parent.Obstacles)
local Collisions=require(script.Parent.Collisions)
local Freight={}
local MAX_ACTIVE,MAX_SUBSTEPS=8,6
local proofBook=setmetatable({},{__mode="k"})
local FIXED=1/30
local MAX_LEG_SECONDS=600
local HULL=4 -- existing cargo hull, no new combat or economy values
local zero=Vector3.zero
local MAX_ID=9007199254740991
local function actorId(id)
    return type(id)=="number" and id~=0 and id>=-MAX_ID and id<=MAX_ID and id%1==0
end
local function manifestId(id)
    return type(id)=="string" and #id>=1 and #id<=96 and string.match(id,"^[A-Za-z0-9_:%-]+$")~=nil
end
local function active(r)
    return r.status=="flying"
end
local function fail(r,reason)
    r.status,r.reason="failed",reason
    r.body.vel=zero;r.body.nav=nil
end
local function protectedSegment(sys,a,b)
    -- Same protected predicate as the world. Sample short swept segments so
    -- an actor cannot hop through an unsafe pocket between snapshots.
    local length=(b-a).Magnitude
    if not (length<math.huge) then return false end
    for i=0,math.max(1,math.ceil(length/10)) do
        if not A.protected(sys,a:Lerp(b,i/math.max(1,math.ceil(length/10)))) then return false end
    end
    return true
end
local function route()
    local cfg=A.settlement
    if not cfg or not cfg.enabled then return end
    local out,nacre=A.systems[cfg.system],A.systems.nacre
    local gate=out and out.byId[cfg.returnGate]
    local entry=nacre and nacre.byId[cfg.entry.id]
    if not out or not nacre or not gate or not entry or gate.to~=nacre.id or gate.arrival~=entry.id
        or entry.to~=out.id or not out.byId.port or not nacre.byId.port then return end
    return {
        {system=out.id,target=gate.id,nextSystem=nacre.id,arrival=entry.id},
        {system=nacre.id,target="port",delivery=true},
    }
end
local function context(system)
    -- Intentionally not registered in World.players/haulers: no profile
    -- rewards, target selection, PvP or griefing physics. Static server
    -- geometry and the exact flight/collision routines are still used.
    local w={system=system,zones=Obstacles.forSystem(system),time=0,enemies={}}
    function w:note(body,message) body.message=message end
    function w:effect() end
    return w
end
local function makeBody(system)
    -- A synthetic private kinematic profile; never the actual player's
    -- wallet, hold, inventory, wear, or purchased ship record.
    local p=Profile.new()
    p.system,p.sail,p.ship=system.id,true,HULL
    p.owned[tostring(HULL)]=true
    local w=context(system)
    local s={world=w,p=p,mode="dock"}
    Flight.launch(s)
    return s
end
local function validArrival(s,site)
    return s.mode=="space" and s.hp>0 and s.vel.Magnitude<=A.surveySpeed
        and (s.pos-site.pos).Magnitude<=A.arrivalRadius(site)
        and A.protected(s.world.system,s.pos)
end
local function nextLeg(r)
    r.leg+=1
    r.legSeconds=0
    local leg=r.legs[r.leg]
    if not leg then return end
    if r.body.p.system~=leg.system then fail(r,"route_mismatch");return end
    r.body.nav=leg.target
end
local function rentalManifest(actor,id)
    local p=type(actor)=="table" and actor.p
    local c=p and p.tycoon and p.tycoon.carriers[2]
    local m=c and c.kind=="rental" and c.manifest
    return m and m.id==id and m or nil
end
local function waitProof(r,stage,index)
    local p=table.freeze({owner=r.owner,manifest=r.manifest,stage=stage,index=index,system=r.body.p.system,pos=r.body.pos,flightSeconds=r.simSeconds,travelled=r.travelled})
    proofBook[p]=r;r.pending=p;r.status="await_"..stage;r.acc=0
end
function Freight.validProof(proof,actor,stage)
    local r=type(proof)=="table" and proofBook[proof]
    if not r or r.pending~=proof or r.actor~=actor or r.owner~=actor.id or proof.stage~=stage then return false end
    local m=rentalManifest(actor,r.manifest)
    local ok,current=pcall(r.resolveOwner,r.owner)
    if not ok or current~=actor or not m then return false end
    if stage=="depart" then return m.phase=="reserved" end
    if stage=="gate" then return m.phase=="outbound" and m.checkpoint==0 end
    if stage=="arrival" then return m.phase=="outbound" and m.checkpoint==1 end
    return false
end
local function transition(r,leg,site,result)
    local s=r.body
    if site.id=="port" then
        if result~="dock" or not validArrival(s,site) then fail(r,"invalid_dock");return end
        s.vel=zero;s.mode="dock";s.nav=nil
        if leg.delivery then
            if r.proof or r.deliveryCount~=0 then fail(r,"duplicate_delivery");return end
            r.deliveryCount=1
            r.proof=table.freeze({kind="freight_delivery_v1",owner=r.owner,manifest=r.manifest,
                from=r.legs[1].system,to=leg.system,site="port",gate=r.legs[1].target,
                reached=s.pos,flightSeconds=r.simSeconds,travelled=r.travelled})
            waitProof(r,"arrival",2)
        else fail(r,"unexpected_dock") end
        return
    end
    if result~="arrival" or not validArrival(s,site) or not leg.nextSystem
        or site.to~=leg.nextSystem then fail(r,"invalid_gate");return end
    local dest=A.systems[leg.nextSystem]
    local arrival=dest and dest.byId[leg.arrival]
    if not arrival or arrival.to~=leg.system or arrival.pos.Magnitude<.01 then fail(r,"invalid_reciprocal_gate");return end
    -- The same charted reciprocal arrival geometry as World.jump. Gate
    -- transfer is permitted only from an actual stopped arrival above.
    local dir=-arrival.pos.Unit
    local pos=arrival.pos+dir*arrival.stop
    if not A.protected(dest,pos) then fail(r,"unsafe_gate_exit");return end
    s.world=context(dest)
    s.p.system=dest.id
    s.pos,s.vel,s.dir=pos,zero,dir
    s.nav,s.target,s.track,s.lock,s.bank=nil,nil,false,0,0
    s.input={};s.yawRate,s.pitchRate=0,0
    nextLeg(r)
    if r.status~="failed" then waitProof(r,"gate",1) end
end
local function flightStep(r)
    local s=r.body
    local leg=r.legs[r.leg]
    local sys=A.systems[leg.system]
    local site=sys and sys.byId[leg.target]
    if not site or s.world.system~=sys or s.p.system~=sys.id or s.nav~=site.id
        or s.mode~="space" or s.hp<=0 then fail(r,"invalid_motion_state");return end
    r.legSeconds+=FIXED;r.simSeconds+=FIXED;s.world.time+=FIXED
    if r.legSeconds>MAX_LEG_SECONDS then fail(r,"route_timeout");return end
    local from=s.pos
    local result=Flight.step(s,FIXED,s.world.time,s.world.enemies)
    local projected=s.pos
    local hp,armor,shield=s.hp,s.armor,s.shield
    local impact=Collisions.move(s.world,s,from)
    -- No route proof from colliding or damaging travel. A normal docking
    -- contact is accepted only with the same stopped port guard as above.
    if s.mode=="down" or s.hp<hp or s.armor<armor or s.shield<shield
        or (s.pos-projected).Magnitude>.001 and impact~="dock" then fail(r,"obstacle_contact");return end
    if not protectedSegment(sys,from,s.pos) then fail(r,"left_protected_route");return end
    r.travelled+=(s.pos-from).Magnitude
    result=impact or result
    if result then transition(r,leg,site,result)
    elseif not s.nav then fail(r,"lost_navigation") end
end

-- resolveOwner is a trusted server closure that returns the current exact
-- live pilot object for a UserId across worlds. An old Player/lease may
-- never silently attach itself to a newly joined pilot's route.
function Freight.new(resolveOwner)
    assert(type(resolveOwner)=="function","trusted owner lookup required")
    local records,ownerActive={},{}
    local sequence=0
    local manager={}
    local function get(owner,id)local r=records[id];return r and r.owner==owner and r or nil end
    local function view(r)
        local s=r.body
        return table.freeze({owner=r.owner,manifest=r.manifest,status=r.status,reason=r.reason,system=s.p.system,pos=s.pos,dir=s.dir,vel=s.vel,leg=r.leg,target=s.nav,travelled=r.travelled,flightSeconds=r.simSeconds,deliveryCount=r.deliveryCount})
    end
    local function discard(r)
        if r.pending then proofBook[r.pending]=nil end
        records[r.manifest]=nil;ownerActive[r.owner]=nil
    end
    function manager.start(owner,actor,id)
        if not actorId(owner) or not manifestId(id) then return nil,"invalid_contract" end
        if records[id] or ownerActive[owner] then return nil,"active" end
        local count=0;for _ in pairs(ownerActive) do count+=1 end;if count>=MAX_ACTIVE then return nil,"actor_cap" end
        local legs=route();local ok,current=pcall(resolveOwner,owner);local profile=type(actor)=="table" and actor.p
        local m=profile and rentalManifest(actor,id)
        if not legs or not ok or current~=actor or actor.id~=owner or not m or (m.phase~="reserved" and m.phase~="outbound")
            or not actor.world or actor.world.system~=A.systems[legs[1].system] or profile.system~=legs[1].system or actor.mode~="dock" or not (actor.hp and actor.hp>0)
            or not A.settlementAccess(profile) or not (Rules.level(profile) and Rules.level(profile)>=1) or not A.settlement.districtById[profile.settlementDistrict] then return nil,"not_owned_station" end
        local body=makeBody(A.systems[legs[1].system]);local leg=1
        if m.phase=="outbound" and m.checkpoint==1 then
            -- Rebind ONLY from the already durable actual reciprocal gate ACK.
            local dest=A.systems[legs[2].system];local arrival=dest.byId[legs[1].arrival];local dir=-arrival.pos.Unit
            body.world=context(dest);body.p.system=dest.id;body.pos,body.vel,body.dir=arrival.pos+dir*arrival.stop,zero,dir;leg=2
        elseif m.checkpoint~=0 then return nil,"invalid_checkpoint" end
        body.nav=legs[leg].target
        if not A.protected(body.world.system,body.pos) then return nil,"unsafe_departure" end
        sequence+=1
        local r={owner=owner,actor=actor,manifest=id,body=body,legs=legs,leg=leg,legSeconds=0,status="flying",simSeconds=0,travelled=0,acc=0,deliveryCount=0,publicId="freight:"..sequence,resolveOwner=resolveOwner}
        records[id]=r;ownerActive[owner]=r
        if m.phase=="reserved" then waitProof(r,"depart",0) end
        return view(r),"started"
    end
    function manager.pending(owner,id)local r=get(owner,id);return r and r.pending or nil end
    function manager.ack(owner,id)
        local r=get(owner,id);if not r or not r.pending then return false end
        local m=rentalManifest(r.actor,id);local p=r.pending;local ok,current=pcall(resolveOwner,owner)
        if not ok or current~=r.actor or not m then return false end
        local matched=p.stage=="depart" and m.phase=="outbound" and m.checkpoint==0
            or p.stage=="gate" and m.phase=="outbound" and m.checkpoint==1
            or p.stage=="arrival" and m.phase=="arrived" and m.checkpoint==2
        if not matched then return false end
        proofBook[p]=nil;r.pending=nil;r.status=p.stage=="arrival" and "delivered" or "flying";r.acc=0;return true
    end
    function manager.retry(owner,id)
        local r=get(owner,id);if not r or r.status~="failed" then return false end
        local ok,current=pcall(resolveOwner,owner);if not ok or current~=r.actor or not rentalManifest(current,id) then return false end
        discard(r);return true
    end
    function manager.step(dt)
        if type(dt)~="number" or dt~=dt or dt<=0 or dt==math.huge then return end
        local bounded=math.min(dt,FIXED*MAX_SUBSTEPS)
        for owner,r in pairs(ownerActive) do
            local ok,current=pcall(resolveOwner,owner)
            -- Off owner/base: discard volatile motion/proof only, never the
            -- durable manifest. New live actor resumes last acknowledged stage.
            if not ok or current~=r.actor or not rentalManifest(current,r.manifest) then discard(r)
            elseif r.status=="flying" then
                r.acc=math.min(r.acc+bounded,FIXED*MAX_SUBSTEPS)
                for _=1,MAX_SUBSTEPS do
                    if r.acc+1e-10<FIXED or not active(r) then break end
                    r.acc-=FIXED;flightStep(r)
                end
            end
        end
    end
    function manager.snapshot(owner,id)local r=get(owner,id);return r and view(r) or nil end
    function manager.contacts(system)
        local list={}
        for _,r in pairs(ownerActive) do local s=r.body
            if r.status=="flying" and s.p.system==system and s.mode=="space" then
                table.insert(list,table.freeze({id=r.publicId,hull=HULL,pos=s.pos,dir=s.dir,vel=s.vel,mode="space",freight=true,rental=true}))
            end
        end
        return table.freeze(list)
    end
    return table.freeze(manager)
end
return table.freeze(Freight)
