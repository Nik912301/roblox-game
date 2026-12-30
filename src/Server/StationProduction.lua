-- Server-only, synchronous commissioning helper. No save, wallet mutation,
-- reward, network, World command, or durable-acknowledgement logic lives here.
local shared=game.ReplicatedStorage.Perigee
local A=require(shared.Atlas)
local Pilot=require(shared.StationPilotRules)
local Production={}
local MAX=9007199254740991
local issued=setmetatable({},{__mode="k"}) -- opaque server-issued ticket identity

local function revision(value)
    return type(value)=="number" and value>=0 and value<=MAX and value%1==0
end
local function actorId(value)
    -- Real UserIds are positive; trusted Studio session identities may be negative.
    return type(value)=="number" and value~=0 and value>=-MAX and value<=MAX and value%1==0
end
local function same(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function stepFor(action)
    for _,row in ipairs(Pilot.steps) do if row.action==action then return row end end
end

local function proofAt(w,s,id,action)
    local cfg=A.settlement
    local row=stepFor(action)
    if not row then return nil,"unknown_action" end
    if not cfg or not cfg.enabled or not actorId(id) or type(w)~="table"
        or type(s)~="table" or type(s.p)~="table" or s.id~=id or s.world~=w
        or type(w.players)~="table" or w.players[id]~=s or w.system~=A.systems[cfg.system]
        or s.p.system~=cfg.system or not cfg.districtById[s.p.settlementDistrict]
        or not A.settlementAccess(s.p) then return nil,"access" end
    if not revision(s.productionEpoch) or s.nav or type(s.hp)~="number" or not (s.hp>0 and s.hp<math.huge)
        or typeof(s.vel)~="Vector3" or typeof(s.pos)~="Vector3" or not (s.vel.Magnitude<=A.surveySpeed)
        or not A.ships[s.p.ship] or s.hull~=s.p.ship then return nil,"moving_or_inactive" end
    local point
    if action=="craft" then
        point=w.system.byId and w.system.byId.port
        if not point or point.id~=row.site then return nil,"invalid_site" end
    else
        -- The two public commissioning points are fixed; the personal plot
        -- remains the original district. Do not accept a client-selected point.
        local project=action=="collect" and "survey" or "terminal"
        point=cfg.projects[project]
        if not point or point.site~=row.site or not cfg.districtById[row.site] then return nil,"invalid_site" end
    end
    if typeof(point.pos)~="Vector3" or type(point.radius)~="number" or not (point.radius>0 and point.radius<math.huge)
        or s.mode~=row.mode or not ((s.pos-point.pos).Magnitude<=point.radius)
        or not A.protected(w.system,s.pos) then return nil,"site" end
    return {actor=tostring(id),present=true,alive=true,site=row.site,mode=row.mode,system=cfg.system}
end

-- Trusted caller resolves World, pilot and authenticated identity. Untrusted
-- input may only name an action and expected revisions; no proof, position,
-- owner, district, resources or receipt is accepted from a remote payload.
function Production.prepare(w,s,id,action,profileRev,orderRev)
    local proof,err=proofAt(w,s,id,action)
    if not proof then return nil,err end
    if not revision(profileRev) or profileRev~=s.p.rev then return nil,"profile_revision" end
    if not revision(orderRev) then return nil,"order_revision" end
    local nextState,status,key=Pilot.propose(s.p,proof.actor,action,orderRev,proof)
    if not nextState then return nil,status,key end
    local ticket=table.freeze({world=w,pilot=s,profile=s.p,id=id,epoch=s.productionEpoch,
        district=s.p.settlementDistrict,ship=s.p.ship,profileRev=profileRev,orderRev=orderRev,
        action=action,claim=key})
    issued[ticket]=true
    return ticket,"prepared"
end

-- Read-only current eligibility; no ticket allocation for per-player HUD.
function Production.ready(w,s,id,action)
    local proof=proofAt(w,s,id,action)
    if not proof then return false end
    local live=Pilot.snapshot(s.p,proof.actor)
    return live~=nil and live.nextStep~=nil and live.nextStep.action==action
end
-- Re-evaluate the exact ticket on the conditional write transform. If the
-- receipt was already durably accepted, Storage reconciles it before this.
function Production.recheck(ticket)
    if type(ticket)~="table" or not issued[ticket] then return false end
    local s=ticket.pilot
    if s.p~=ticket.profile or s.productionEpoch~=ticket.epoch or s.p.settlementDistrict~=ticket.district or s.p.ship~=ticket.ship or s.p.rev~=ticket.profileRev then return false end
    local proof=proofAt(ticket.world,s,ticket.id,ticket.action)
    if not proof then return false end
    local live=Pilot.snapshot(s.p,proof.actor)
    return live~=nil and live.revision==ticket.orderRev and live.nextStep~=nil and live.nextStep.receipt==ticket.claim
end

-- Called under the owning profile lease, after pending-save reconciliation.
-- candidate MUST be an independent canonical Profile.read copy of live p.
-- The ticket is opaque and can be re-staged only while all context/revisions
-- remain current. Storage must still serialize exact claim/commit and ACK.
function Production.stage(ticket,candidate)
    if type(ticket)~="table" or not issued[ticket] then return nil,"invalid_ticket" end
    local s=ticket.pilot
    if s.p~=ticket.profile or s.productionEpoch~=ticket.epoch or s.p.settlementDistrict~=ticket.district
        or s.p.ship~=ticket.ship then return nil,"cancelled" end
    local proof,err=proofAt(ticket.world,s,ticket.id,ticket.action)
    if not proof then return nil,err end
    if s.p.rev~=ticket.profileRev or type(candidate)~="table" or candidate==s.p
        or candidate.rev~=ticket.profileRev or candidate.system~=s.p.system or candidate.ship~=ticket.ship
        or candidate.settlementDistrict~=ticket.district or candidate.credits~=s.p.credits
        or candidate.ore~=s.p.ore or candidate.cells~=s.p.cells or candidate.silk~=s.p.silk
        or candidate.legacyHold~=s.p.legacyHold or not same(candidate.stationPilot,s.p.stationPilot) then
        return nil,"profile_changed"
    end
    local live=Pilot.snapshot(s.p,proof.actor)
    if not live or live.revision~=ticket.orderRev then return nil,"order_changed" end
    local nextState,status,key=Pilot.propose(candidate,proof.actor,ticket.action,ticket.orderRev,proof)
    if not nextState then return nil,status,key end
    if key~=ticket.claim then return nil,"claim_mismatch" end
    -- Exactly this bound state changes. No money or ordinary cargo is modified.
    candidate.stationPilot=nextState
    return key,"staged"
end

-- Guard for all canonical writes, after Storage's own lease/revision checks.
-- Ordinary unrelated writes may preserve an existing field even while the
-- station gate is unavailable, but can never alter it. Profile.read must
-- separately reject malformed/unknown stationPilot schemas at load time.
function Production.permits(old,nextProfile,id,claim)
    if not actorId(id) or type(old)~="table" or type(nextProfile)~="table" then return false end
    local internal=type(claim)=="string" and string.sub(claim,1,14)=="station:pilot:"
    if not internal then
        if old.stationPilot==nil and nextProfile.stationPilot==nil then return true end
        return old.settlementDistrict==nextProfile.settlementDistrict and same(old.stationPilot,nextProfile.stationPilot)
            and type(old.stationPilot)=="table" and old.stationPilot.owner==tostring(id)
            and old.stationPilot.district==old.settlementDistrict
    end
    local owner=tostring(id)
    local before,after=Pilot.snapshot(old,owner),Pilot.snapshot(nextProfile,owner)
    if not before or not after or old.settlementDistrict~=nextProfile.settlementDistrict then return false end
    return before.nextStep~=nil and claim==before.nextStep.receipt and after.revision==before.revision+1
end
return table.freeze(Production)
