-- Server-side prototype only. No character spawning, remote, wallet or persistence.
-- This module reserves unique room slots; the future controller must assign
-- the returned ticket to s.stationWalkTicket before any yielding character load.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Settlement=require(game.ReplicatedStorage.Perigee.SettlementRules)
local Walk={}
local V=Vector3.new
Walk.maxSlots=64
-- R2 industrial shipyard: long X axis, with wide structural clearance between
-- independent virtual interiors. Interior geometry follows these server bounds.
Walk.roomHalf=V(210,24,125)
Walk.slotSpacing=768
Walk.spawn=V(187,3,104)
Walk.spawnFacing=V(187,3,15)
Walk.door=V(187,3,112)
Walk.loadingConsole=V(172,3,-27)
Walk.factoryConsole=V(101,3,-27)
Walk.factoryRadius=5
Walk.doorRadius=6
Walk.consoleRadius=5
-- Same fixed footprint as Room.setPrices: pads are outside locked doors.
Walk.purchasePads=table.freeze({factory=V(101,3,-6.5),crew1=V(-145,3,6.5)})
local function onPad(center,position,point)
    local d=position-center-point
    return math.abs(d.X)<=3 and math.abs(d.Z)<=2.5 and math.abs(d.Y)<=1.75
end
local issued,occupied,byPilot={},{},{} -- bounded by maxSlots
local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end
local function vector(v)
    return typeof(v)=="Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
end
local function pending(s)
    if s.saving or s.stationProductionUncertain or s.stationWalkUncertain or s.tycoonQueued or s.tycoonUncertain or s.tycoonOperation then return true end
    if s.claimPending then local ok,result=pcall(s.claimPending);return not ok or result~=false end
    return false
end
local function liveOwner(w,s)
    local cfg=A.settlement
    if not cfg or not cfg.enabled or not w or not s or type(s.p)~="table"
        or s.world~=w or w.system~=A.systems[cfg.system] or w.players[s.id]~=s
        or s.p.system~=cfg.system or not A.settlementAccess(s.p)
        or not finite(s.hp) or s.hp<=0 or s.hull~=s.p.ship or not A.ships[s.hull]
        or not s.p.owned or s.p.owned[tostring(s.hull)]~=true then return end
    local level=Settlement.level(s.p)
    local district=cfg.districtById[s.p.settlementDistrict]
    if not district or not level or level<1 then return end
    return district
end
-- A purchased, owner-specific industrial wing is accessible from the actual
-- main Outlands dock. Space-side legacy entry remains at the pilot's own berth.
-- Projection models, foreign worlds, moving ships and opt-in PvP cannot enter.
function Walk.canEnter(w,s)
    local district=liveOwner(w,s)
    if not district then return false,"station_required" end
    if (s.mode~="dock" and s.mode~="space") or s.nav or s.stationArenaOptIn or s.stationWalkTicket
        or not vector(s.pos) or not vector(s.dir) or not vector(s.vel) or s.vel.Magnitude>A.surveySpeed
        or not A.protected(w.system,s.pos) then
        return false,"park_at_own_station"
    end
    local berth=if s.mode=="dock" then w.system.byId.port else district
    if not berth or (s.pos-berth.pos).Magnitude>berth.radius then return false,"park_at_own_station" end
    if pending(s) then return false,"pending" end
    return true,district
end
-- Fixed grid outside normal orbital coordinates. Caller owns exclusive slots.
-- This is physical separation, not a guarantee of replicated object privacy.
function Walk.center(slot)
    if type(slot)~="number" or slot%1~=0 or slot<1 or slot>Walk.maxSlots then return nil end
    return V(36000+((slot-1)%8)*Walk.slotSpacing,12000,math.floor((slot-1)/8)*Walk.slotSpacing)
end
function Walk.issue(w,s,slot)
    local ok,district=Walk.canEnter(w,s)
    local center=Walk.center(slot)
    if not ok or not center then return nil,ok and "slot_unavailable" or district end
    if occupied[slot] or byPilot[s] then return nil,"slot_unavailable" end
    -- Do not snapshot money/cargo or write health back: future console transactions
    -- must stay on the one authoritative live profile, never a parking copy.
    local ticket=table.freeze({world=w,pilot=s,profile=s.p,id=s.id,district=district.id,
        ship=s.hull,parkedMode=s.mode,parkedPos=s.pos,parkedDir=s.dir,center=center,slot=slot})
    issued[ticket],occupied[slot],byPilot[s]=true,ticket,ticket
    return ticket
end
function Walk.inside(center,position)
    if not vector(center) or not vector(position) then return false end
    local d=position-center
    -- Floor at local Y=0, ceiling at 2*roomHalf.Y; margin excludes wall penetrations.
    local standard=math.abs(d.X)<=Walk.roomHalf.X-1 and math.abs(d.Z)<=Walk.roomHalf.Z-1
        and d.Y>=.5 and d.Y<=2*Walk.roomHalf.Y-1
    -- Narrow approved bridge nose extends 20 studs west; do not broaden
    -- containment elsewhere or alter room allocation/slot spacing.
    local noseWidth
    if d.X<=-227 then noseWidth=7.5+(d.X+230)*(3.2/3)
    elseif d.X<=-220 then noseWidth=10.7+(d.X+227)*(2.0/7)
    else noseWidth=12.7+(d.X+220)*(2.3/12) end
    local bridgeNose=d.X>=-229 and d.X<=-209 and math.abs(d.Z)<=noseWidth-.6 and d.Y>=.5 and d.Y<=21
    return standard or bridgeNose
end
function Walk.contain(ticket,position)
    if not ticket or not issued[ticket] then return false end
    if Walk.inside(ticket.center,position) then return true end
    return false,ticket.center+Walk.spawn
end
local function active(ticket,w,s)
    if type(ticket)~="table" or not issued[ticket] or not s or occupied[ticket.slot]~=ticket or byPilot[s]~=ticket or s.stationWalkTicket~=ticket
        or ticket.world~=w or ticket.pilot~=s or ticket.profile~=s.p or ticket.id~=s.id
        or s.mode~="walk" or s.hull~=ticket.ship or s.p.settlementDistrict~=ticket.district
        or not liveOwner(w,s) or pending(s) then return false end
    return true
end
local function near(ticket,position,point,radius)
    return Walk.inside(ticket.center,position) and (position-ticket.center-point).Magnitude<=radius
end
function Walk.canLoad(ticket,w,s,serverAvatarPosition)
    -- Only access to a console, NOT an entitlement, cargo claim or loading action.
    return active(ticket,w,s) and near(ticket,serverAvatarPosition,Walk.loadingConsole,Walk.consoleRadius)
end
function Walk.padAt(ticket,position)
    if not ticket or not issued[ticket] or not Walk.inside(ticket.center,position) then return nil end
    for id,point in pairs(Walk.purchasePads) do
        if onPad(ticket.center,position,point) then return id end
    end
end
function Walk.canHire(ticket,w,s,serverAvatarPosition)
    return active(ticket,w,s) and Walk.padAt(ticket,serverAvatarPosition)=="crew1"
        and s.p.stationCrew==nil and s.p.completed["crew:pilot:1"]==nil
end
function Walk.canFactoryPad(ticket,w,s,serverAvatarPosition)
    return active(ticket,w,s) and ticket.district=="logistics" and s.p.tycoon==nil
        and Walk.padAt(ticket,serverAvatarPosition)=="factory"
end
function Walk.canBuild(ticket,w,s,serverAvatarPosition)
    -- Physical access to the build/order terminal only; no receipt or price.
    return active(ticket,w,s) and (s.p.tycoon and s.p.tycoon.factory==1 and near(ticket,serverAvatarPosition,Walk.factoryConsole,Walk.factoryRadius) or Walk.canFactoryPad(ticket,w,s,serverAvatarPosition))
end
function Walk.canReboard(ticket,w,s,serverAvatarPosition)
    return active(ticket,w,s) and near(ticket,serverAvatarPosition,Walk.door,Walk.doorRadius)
end
function Walk.revoke(ticket)
    if not ticket or not issued[ticket] then return end
    issued[ticket]=nil
    if occupied[ticket.slot]==ticket then occupied[ticket.slot]=nil end
    if byPilot[ticket.pilot]==ticket then byPilot[ticket.pilot]=nil end
end
return table.freeze(Walk)
