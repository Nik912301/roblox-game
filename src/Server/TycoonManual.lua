-- Manual-only station tycoon bridge, feature gated off until full integration.
-- No hired/rented/escort endpoints or real money. All route proofs below are
-- issued by actual World events, never by client payload or elapsed time alone.
local shared=game.ReplicatedStorage.Perigee
local A=require(shared.Atlas)
local Rules=require(shared.TycoonDeliveryRules)
local Settlement=require(shared.SettlementRules)
local Pilot=require(shared.StationPilotRules)
local Manual={}
local policy={id="tycoon-manual-preview-1",manufactureCost=25,autoFee=25,salePrice=150,escortCount=2,maxEscorts=2,escortHirePrice=200,defensePrices={100,200},escortPrices={80,160},routeId="outlands-nacre-port",outbound=2,returning=2,
 factory={{stationLevel=1,commissioned=false,cap=2,batch=1,cycleSeconds=120,price=0}},
 slots={{rentLevel=1,pilotLevel=2,commissioned=false,rentPrice=60,pilotPrice=600}}}
local tickets=setmetatable({},{__mode="k"})
local flights=setmetatable({},{__mode="k"})
local function same(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function actorId(id) return type(id)=="number" and id~=0 and id%1==0 and math.abs(id)<=9007199254740991 end
function Manual.enabled() return A.settlement and A.settlement.enabled==true and A.settlement.tycoon==true end
function Manual.rentalEnabled() return Manual.enabled() and A.settlement.tycoonRental==true and A.settlement.rentalEscortsReady==true end
local function rental(p) local c=p.tycoon and p.tycoon.carriers[2];return c and c.kind=="rental" and c or nil end
local function eligible(p,id)
    return actorId(id) and type(p)=="table" and Settlement.eligible(p) and (Settlement.level(p) or 0)>=1
        and A.settlement.districtById[p.settlementDistrict]~=nil
end
local function gate(p,id)
    local commissioned=p.stationPilot and Pilot.snapshot(p,tostring(id))
    return {owner=tostring(id),online=true,stationLevel=Settlement.level(p),commissioned=commissioned and commissioned.installed==true or false,
        selfShip=p.ship,owned=p.owned,freighters={},escorts={}}
end
local function manifest(p) return p.tycoon and p.tycoon.carriers[1].manifest end
-- Validate even when flag off. In this manual release no rental/owned/escort
-- or upgrade state is accepted: hidden state cannot activate unimplemented code.
function Manual.profileValid(p,id)
    if not actorId(id) or type(p)~="table" then return false end
    if p.tycoon==nil then return p.version~=6 and p.version~=7 and p.tycoonFactoryEnabled==nil and p.tycoonManualHull==nil end
    if type(p.tycoon)~="table" or (p.version~=6 and p.version~=7) or (p.version==6 and p.tycoon.schema~=1 or p.version==7 and p.tycoon.schema~=2) or not eligible(p,id) or type(p.tycoonFactoryEnabled)~="boolean" or not Rules.valid(p.tycoon,policy)
        or p.tycoon.owner~=tostring(id) or p.tycoon.factory~=1 or next(p.tycoon.defenseByShip) then return false end
    for i=2,#p.tycoon.carriers do local c=p.tycoon.carriers[i];if (c.kind~="empty" and c.kind~="rental") or c.kind=="rental" and not c.manifest then return false end end
    local m=manifest(p)
    return m and p.tycoonManualHull==p.ship and type(p.owned)=="table" and p.owned[tostring(p.tycoonManualHull)]==true
        or not m and p.tycoonManualHull==nil
end
local function live(w,s,id)
    return Manual.enabled() and actorId(id) and type(w)=="table" and type(s)=="table" and type(s.p)=="table"
        and w.players[id]==s and s.id==id and s.world==w and s.p.system==w.system.id and s.hp>0
        and eligible(s.p,id) and Manual.profileValid(s.p,id)
end
local function dockAt(w,s,system)
    local port=w.system.byId.port
    return w.system.id==system and port and s.mode=="dock" and not s.nav and s.vel.Magnitude<=A.surveySpeed
        and (s.pos-port.pos).Magnitude<=port.radius and A.protected(w.system,s.pos)
end
function Manual.rentalOwner(w,s,id)
    return Manual.rentalEnabled() and live(w,s,id) and dockAt(w,s,A.settlement.system) and rental(s.p)~=nil
end
local function flightValid(s,m)
    local f=s.tycoonFlight
    return type(f)=="table" and flights[f]==true and f.actor==s and f.profile==s.p and f.id==m.id and f.hull==s.p.ship
end
-- Called ONLY immediately after the World has successfully launched from its
-- actual Outlands port. Rejoin/respawn port appearance never calls this hook.
function Manual.launched(w,s,fromDock)
    local m=manifest(s.p)
    s.tycoonFlight=nil
    if not fromDock or not m or not live(w,s,s.id) or w.system.id~=A.settlement.system or s.mode~="space"
        or (m.phase~="reserved" and m.phase~="outbound") then return false end
    local f={actor=s,profile=s.p,id=m.id,hull=s.p.ship,origin=true,gate=false,arrived=false};flights[f]=true;s.tycoonFlight=f
    return m.phase=="reserved"
end
-- Called after an actual successful gate transition. The World supplies the
-- authoritative old World, exact old gate and destination, not a remote arg.
function Manual.crossed(old,s,gate)
    local m=manifest(s.p);local f=s.tycoonFlight
    if not m or not flightValid(s,m) or not live(s.world,s,s.id) or m.phase~="outbound" or old.system.id~=A.settlement.system
        or gate~=old.system.byId[A.settlement.returnGate] or s.world.system.id~="nacre" then s.tycoonFlight=nil;return end
    f.gate=true
end
-- Called BEFORE Flight.reset only on real space proximity docking. Down or
-- fabricated dock state never marks arrival. One live origin+gate+destination.
function Manual.docked(w,s)
    local m=manifest(s.p);local f=s.tycoonFlight;local port=w.system.byId.port
    if not m or not flightValid(s,m) or not f.gate or not live(w,s,s.id) or m.phase~="outbound" or w.system.id~="nacre" or s.mode~="space"
        or not port or (s.pos-port.pos).Magnitude>port.radius or not A.protected(w.system,s.pos) then s.tycoonFlight=nil;return false end
    f.arrived=true;return true
end
function Manual.invalidate(s) s.tycoonFlight=nil end
function Manual.workNeeded() return policy.factory[1].cycleSeconds end
function Manual.canWork(w,s,id)
    if A.settlement.tycoonBulk then return false end -- one confirmed order at a time
    local p=s.p;local occupied=p.tycoon and #p.tycoon.stock or 0
    if p.tycoon then for _,c in ipairs(p.tycoon.carriers) do if c.manifest and c.manifest.phase=="reserved" then occupied+=c.manifest.batches and #c.manifest.batches or 1 end end end
    return live(w,s,id) and dockAt(w,s,A.settlement.system) and p.tycoon~=nil and p.tycoonFactoryEnabled==true
        and occupied<policy.factory[1].cap
        and s.p.credits>=policy.manufactureCost
end
local function validatedContext(w,s,id,op,rentalProof)
    local p=s.p;local m=manifest(p)
    if A.settlement.tycoonBulk then
        if op=="enable" or op=="pause" or op=="load" or op=="unload" or op=="produce" then return false end
        if op=="workshop" or op=="bulkLoad" then
            if s.mode~="walk" or not rentalProof or rentalProof.room~=s.stationWalkTicket or rentalProof.pilot~=s
                or p.settlementDistrict~="logistics" or m then return false end
            if op=="workshop" then
                return p.credits>=policy.manufactureCost and (not p.tycoon or #p.tycoon.stock<policy.factory[1].cap)
            end
            return p.tycoon~=nil and #p.tycoon.stock>0 and A.capacity(p,p.ship)-A.cargo(p)>=4
        end
    end
    if op=="enable" then return dockAt(w,s,A.settlement.system) and (not p.tycoon or not p.tycoonFactoryEnabled) end
    if op=="pause" then return dockAt(w,s,A.settlement.system) and p.tycoon~=nil and p.tycoonFactoryEnabled==true end
    if op=="produce" then return Manual.canWork(w,s,id) and (s.tycoonWork or 0)>=Manual.workNeeded() end
    if op=="load" then return p.version~=7 and not A.settlement.tycoonBulk and dockAt(w,s,A.settlement.system) and p.tycoon~=nil and not m and #p.tycoon.stock>0 end
    if op=="unload" then return dockAt(w,s,A.settlement.system) and m and m.phase=="reserved" end
    if op=="depart" then return m and m.phase=="reserved" and flightValid(s,m) and s.tycoonFlight.origin and w.system.id==A.settlement.system and s.mode=="space" end
    if op=="arrive" then return m and m.phase=="outbound" and flightValid(s,m) and s.tycoonFlight.gate and s.tycoonFlight.arrived and dockAt(w,s,"nacre") end
    if op=="sell" then return m and m.phase=="arrived" and dockAt(w,s,"nacre") end
    if not Manual.rentalEnabled() or not dockAt(w,s,A.settlement.system) or not p.tycoon then return false end
    local c=rental(p);local cargo=c and c.manifest
    if op=="rent" then return not c and #p.tycoon.stock>0 and p.credits>=policy.slots[1].rentPrice end
    if op=="rentalCancel" then return cargo and cargo.phase=="reserved" and not s.tycoonRentalLaunching end
    if op=="rentalSale" then return cargo and cargo.phase=="arrived" and p.credits<=1e9-policy.salePrice end
    local stage=op=="rentalDepart" and "depart" or op=="rentalGate" and "gate" or op=="rentalArrive" and "arrival"
    if stage and cargo then return require(script.Parent.FreightRoute).validProof(rentalProof,s,stage)==true end
    return false
end
local function context(w,s,id,op,rentalProof)
    if not live(w,s,id) then return false end
    return validatedContext(w,s,id,op,rentalProof)
end
function Manual.ready(w,s,id,op,rentalProof) return context(w,s,id,op,rentalProof)==true end
function Manual.prepare(w,s,id,op,rentalProof)
    if not context(w,s,id,op,rentalProof) then return nil,"context" end
    if op=="workshop" or op=="bulkLoad" then
        local Console=require(script.Parent.StationBulkConsole)
        if not Console.consume(rentalProof,op=="workshop" and "build" or "load") then return nil,"stale terminal" end
    end
    local t=table.freeze({world=w,pilot=s,profile=s.p,id=id,op=op,expected=s.p.rev,flight=s.tycoonFlight,hull=s.p.ship,rentalProof=rentalProof})
    tickets[t]=true;return t
end
function Manual.recheck(t)
    if type(t)~="table" or not tickets[t] then return false end
    local s=t.pilot
    return s.p==t.profile and s.p.rev==t.expected and s.p.ship==t.hull and (t.op~="depart" and t.op~="arrive" or s.tycoonFlight==t.flight)
        and context(t.world,s,t.id,t.op,t.rentalProof)==true
end
local function proof(g,m,stage,index) return {owner=g.owner,delivery=m.id,route=m.route,stage=stage,checkpoint=index,observed=true,online=true} end
local function plan(p,t)
    local g=gate(p,t.id);local m=manifest(p);local n,result;local enabled=p.tycoonFactoryEnabled;local hull=p.tycoonManualHull
    if t.op=="workshop" or t.op=="bulkLoad" then
        local ledger=p.tycoon or Rules.new(g,policy)
        if not ledger then return nil end
        ledger=Rules.migrateBulk(ledger,policy)
        if not ledger then return nil end
        if t.op=="workshop" then
            -- Install the first line and manufacture one batch in a single transaction.
            local cycle=ledger.cycle+1
            n,result=Rules.produce(ledger,policy,g,p.credits,cycle,{owner=g.owner,cycle=cycle,observed=true,online=true})
            enabled=false
        else
            local free=math.max(0,math.min(A.capacity(p,p.ship),A.hold(p,p.ship))-A.cargo(p))
            n,result=Rules.reserve(ledger,policy,g,p.credits,0,"manual",free)
            hull=p.ship
        end
    elseif t.op=="enable" then
        if p.tycoon then n=p.tycoon;result={receipt="tycoon:"..g.owner..":enable:"..(p.rev+1),debit=0,credit=0}
        else n=Rules.new(g,policy);result={receipt="tycoon:"..g.owner..":activate",debit=0,credit=0} end;enabled=true
    elseif t.op=="pause" then n=p.tycoon;enabled=false;result={receipt="tycoon:"..g.owner..":pause:"..(p.rev+1),debit=0,credit=0}
    elseif t.op=="produce" then local cycle=p.tycoon.cycle+1;n,result=Rules.produce(p.tycoon,policy,g,p.credits,cycle,{owner=g.owner,cycle=cycle,observed=true,online=true})
    elseif t.op=="load" then n,result=Rules.reserve(p.tycoon,policy,g,p.credits,0,"manual");hull=p.ship
    elseif t.op=="unload" then n,result=Rules.cancel(p.tycoon,policy,g,0,"manual",m.id);hull=nil
    elseif t.op=="depart" then n,result=Rules.depart(p.tycoon,policy,g,0,"manual",m.id,proof(g,m,"departure",0))
    elseif t.op=="arrive" then
        -- Both canonical checkpoints proved by World; no time-only payout.
        local staged=p.tycoon
        for i=m.checkpoint+1,policy.outbound do staged,result=Rules.checkpoint(staged,policy,g,0,"manual",m.id,i,proof(g,m,"outbound",i));if not staged then return nil end end
        n=staged
    elseif t.op=="sell" then n,result=Rules.sell(p.tycoon,policy,g,0,"manual",m.id,proof(g,m,"sale",policy.outbound));hull=nil
    elseif t.op=="rent" then
        local hired,fee=Rules.rentCarrier(p.tycoon,policy,g,p.credits,1)
        if not hired then return nil end
        local c=hired.carriers[2];local reservation
        n,reservation=Rules.reserve(hired,policy,g,p.credits-fee.debit,1,c.rentalId)
        if not n then return nil end
        result={receipt=reservation.receipt..":rental",debit=fee.debit+reservation.debit,credit=0}
    else
        local c=rental(p);local cargo=c and c.manifest
        if not cargo then return nil end
        if t.op=="rentalCancel" then n,result=Rules.cancel(p.tycoon,policy,g,1,c.rentalId,cargo.id)
        elseif t.op=="rentalDepart" then n,result=Rules.depart(p.tycoon,policy,g,1,c.rentalId,cargo.id,proof(g,cargo,"departure",0))
        elseif t.op=="rentalGate" then n,result=Rules.checkpoint(p.tycoon,policy,g,1,c.rentalId,cargo.id,1,proof(g,cargo,"outbound",1))
        elseif t.op=="rentalArrive" then n,result=Rules.checkpoint(p.tycoon,policy,g,1,c.rentalId,cargo.id,2,proof(g,cargo,"outbound",2))
        elseif t.op=="rentalSale" then n,result=Rules.sell(p.tycoon,policy,g,1,c.rentalId,cargo.id,proof(g,cargo,"sale",policy.outbound)) end
    end
    if not n or not result or type(result.receipt)~="string" then return nil end
    local money=p.credits-result.debit+result.credit
    if money<0 or money>1e9 or money%1~=0 then return nil end
    return {tycoon=n,enabled=enabled,hull=hull,credits=money,receipt=result.receipt}
end
function Manual.stage(t,candidate,before)
    if not Manual.recheck(t) or type(candidate)~="table" or type(before)~="table" or candidate==before or before==t.profile or candidate==t.profile
        or not same(candidate,before) or before.rev~=t.expected or not Manual.profileValid(before,t.id) or before.credits~=t.profile.credits
        or before.ship~=t.profile.ship or before.system~=t.profile.system or not same(before.tycoon,t.profile.tycoon) or before.tycoonFactoryEnabled~=t.profile.tycoonFactoryEnabled or before.tycoonManualHull~=t.profile.tycoonManualHull then return nil end
    local next=plan(before,t);if not next then return nil end
    candidate.tycoon,candidate.tycoonFactoryEnabled,candidate.tycoonManualHull,candidate.credits,candidate.version=next.tycoon,next.enabled,next.hull,next.credits,next.tycoon.schema==2 and 7 or 6
    return next.receipt
end
function Manual.permits(old,nextProfile,id,claim,before,ticket)
    if not Manual.profileValid(old,id) or not Manual.profileValid(nextProfile,id) or nextProfile.version<old.version then return false end
    local internal=type(claim)=="string" and string.sub(claim,1,7)=="tycoon:"
    if not internal then return same(old.tycoon,nextProfile.tycoon) and old.tycoonFactoryEnabled==nextProfile.tycoonFactoryEnabled and old.tycoonManualHull==nextProfile.tycoonManualHull end
    if not tickets[ticket] or ticket.id~=id or not Manual.profileValid(before,id) or before.rev~=ticket.expected or old.rev~=before.rev or nextProfile.rev~=before.rev+1
        or not same(old.tycoon,before.tycoon) or old.tycoonFactoryEnabled~=before.tycoonFactoryEnabled or old.tycoonManualHull~=before.tycoonManualHull then return false end
    local expected=plan(before,ticket)
    if not expected or expected.receipt~=claim or not same(expected.tycoon,nextProfile.tycoon) or expected.enabled~=nextProfile.tycoonFactoryEnabled
        or expected.hull~=nextProfile.tycoonManualHull or expected.credits~=nextProfile.credits or nextProfile.version~=(expected.tycoon.schema==2 and 7 or 6) then return false end
    local allowed={tycoon=true,tycoonFactoryEnabled=true,tycoonManualHull=true,credits=true,version=true,rev=true}
    for k,v in pairs(before) do if not allowed[k] and not same(v,nextProfile[k]) then return false end end
    for k in pairs(nextProfile) do if not allowed[k] and before[k]==nil then return false end end
    return true
end
-- Local HUD reconciliation only; compare exact expected tycoon transition,
-- not merely a newer profile revision or a possibly stale absent receipt.
function Manual.matches(before,t,current)
    if not tickets[t] or not Manual.profileValid(current,t.id) then return false end
    local expected=plan(before,t)
    return expected~=nil and same(expected.tycoon,current.tycoon) and expected.enabled==current.tycoonFactoryEnabled and expected.hull==current.tycoonManualHull
end
function Manual.snapshot(w,s)
    if not Manual.enabled() or not eligible(s.p,s.id) then return nil end
    local p=s.p;local m=manifest(p);local pending=s.saving==true or s.tycoonQueued~=nil or s.tycoonUncertain~=nil or s.claimPending and s.claimPending()==true or false
    -- One pure live/profile validation for this synchronous HUD snapshot.
    -- Transaction entry/recheck always validates independently through context.
    local ready=not pending and live(w,s,s.id)==true
    local count=m and (m.batches and #m.batches or 1) or 0
    return {batches=count,deliveryValue=count*policy.salePrice,active=p.tycoon~=nil,enabled=p.tycoonFactoryEnabled==true,stock=p.tycoon and #p.tycoon.stock or 0,capacity=policy.factory[1].cap,
        work=math.clamp((s.tycoonWork or 0)/Manual.workNeeded(),0,1),pending=pending,manualPhase=m and m.phase or "empty",manualHull=p.tycoonManualHull,
        canEnable=ready and validatedContext(w,s,s.id,"enable")==true,canPause=ready and validatedContext(w,s,s.id,"pause")==true,
        canLoad=ready and validatedContext(w,s,s.id,"load")==true,canUnload=ready and validatedContext(w,s,s.id,"unload")==true,canSell=ready and validatedContext(w,s,s.id,"sell")==true,
        rental={enabled=Manual.rentalEnabled(),active=rental(p)~=nil,phase=rental(p) and rental(p).manifest.phase or "empty",checkpoint=rental(p) and rental(p).manifest.checkpoint or 0,totalCheckpoints=policy.outbound,pending=pending,fee=policy.slots[1].rentPrice,includedEscorts=Manual.rentalEnabled() and policy.escortCount or nil,
            canRent=not pending and Manual.ready(w,s,s.id,"rent"),canCancel=not pending and Manual.ready(w,s,s.id,"rentalCancel"),canRetry=not pending and s.tycoonRentalStatus=="failed" and Manual.rentalOwner(w,s,s.id) or false,status=s.tycoonRentalStatus},
        redoRoute=m~=nil and (m.phase=="outbound" and not flightValid(s,m) or m.phase=="reserved" and p.system~=A.settlement.system) or false,fabricationCost=policy.manufactureCost,salePrice=policy.salePrice,cycleSeconds=Manual.workNeeded()}
end
return table.freeze(Manual)
