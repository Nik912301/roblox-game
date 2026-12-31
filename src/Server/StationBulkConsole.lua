-- Isolated prototype: authorize one exact loading action from the active
-- controller, before Storage locks the profile. Never call with client position.
local Walk=require(script.Parent.StationWalkRules)
local Console={}
local tickets=setmetatable({},{__mode="k"})
local function check(kind,room,w,s,position)
    if kind=="load" then return Walk.canLoad(room,w,s,position) end
    if kind=="hire" then return Walk.canHire(room,w,s,position) end
    if kind=="build" and type(Walk.canBuild)=="function" then return Walk.canBuild(room,w,s,position) end
    return false
end
function Console.prepare(controller,player,w,s,kind)
    kind=kind or "load"
    local e=controller.entries[player]
    if not e or e.s~=s or e.cancelled or e.phase~="active" or not e.avatar
        or not controller.adapter.connected(player) then return nil end
    local position=controller.adapter.position(player,e.avatar)
    if not position or not check(kind,e.ticket,w,s,position) then return nil end
    local at=controller.adapter.now();if type(at)~="number" or at~=at or math.abs(at)==math.huge then return nil end
    local t=table.freeze({kind=kind,at=at,controller=controller,player=player,entry=e,room=e.ticket,world=w,pilot=s,profile=s.p,rev=s.p.rev})
    tickets[t]=true
    return t
end
-- Must be immediately before taking the Storage lock (no yield), not after
-- saving=true, because Walk.canLoad already rejects a pending transaction.
function Console.consume(t,kind)
    if type(t)~="table" or not tickets[t] then return false end
    tickets[t]=nil
    if t.kind~=(kind or "load") then return false end
    local now=t.controller.adapter.now()
    if type(now)~="number" or now~=now or now<t.at or now-t.at>.5 then return false end
    local s=t.pilot
    if s.p~=t.profile or s.p.rev~=t.rev or t.controller.entries[t.player]~=t.entry
        or t.entry.ticket~=t.room or t.entry.cancelled or t.entry.phase~="active"
        or not t.controller.adapter.connected(t.player) then return false end
    local position=t.controller.adapter.position(t.player,t.entry.avatar)
    return position~=nil and check(t.kind,t.room,t.world,s,position)
end
return table.freeze(Console)
