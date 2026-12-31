-- Isolated pure fictional tycoon state machine. No wallet mutation, clock,
-- position, NPC simulation, network or live persistence. All proofs and policy
-- are TRUSTED server inputs; never pass client claims to these functions.
local Rules={}
local MAX=1000000000000
local function uint(x,max) return type(x)=="number" and x>=0 and x<=max and x%1==0 end
local function positive(x,max) return uint(x,max) and x>0 end
local function owner(x) return type(x)=="string" and #x>0 and #x<=64 and x:match("^[%w_%-]+$")~=nil end
local function array(t,n)
    if type(t)~="table" or #t~=n then return false end
    local count=0;for k in pairs(t) do if not positive(k,n) then return false end;count+=1 end
    return count==n
end
local function keys(t,k)
    if type(t)~="table" then return false end
    for a in pairs(t) do if not k[a] then return false end end
    return true
end
local function clone(t)
    if type(t)~="table" then return t end
    local r={};for k,v in pairs(t) do r[k]=clone(v) end;return r
end
local function freeze(t)
    for _,v in pairs(t) do if type(v)=="table" then freeze(v) end end
    return table.freeze(t)
end
local function policyValid(p)
    if type(p)~="table" or not owner(p.id) or type(p.factory)~="table" or #p.factory<1 or #p.factory>4 or not array(p.factory,#p.factory)
        or type(p.slots)~="table" or #p.slots<1 or #p.slots>4 or not array(p.slots,#p.slots)
        or not positive(p.manufactureCost,1e9) or not uint(p.autoFee,1e9) or not positive(p.salePrice,1e9) or not uint(p.escortCount,4)
        or not owner(p.routeId) or not positive(p.outbound,16) or not positive(p.returning,16) or not uint(p.maxEscorts,3) or not positive(p.escortHirePrice,1e9)
        or type(p.defensePrices)~="table" or #p.defensePrices>3 or not array(p.defensePrices,#p.defensePrices) or type(p.escortPrices)~="table" or #p.escortPrices>3 or not array(p.escortPrices,#p.escortPrices) then return false end
    for _,price in ipairs(p.defensePrices) do if not positive(price,1e9) then return false end end
    for _,price in ipairs(p.escortPrices) do if not positive(price,1e9) then return false end end
    local previous=0
    for i,r in ipairs(p.factory) do
        if type(r)~="table" or not positive(r.stationLevel,3) or type(r.commissioned)~="boolean" or not positive(r.cap,64) or r.cap<previous
            or not positive(r.batch,r.cap) or not positive(r.cycleSeconds,3600) or not uint(r.price,1e9) or i==1 and r.price~=0 then return false end
        previous=r.cap
    end
    for _,r in ipairs(p.slots) do
        if type(r)~="table" or not positive(r.rentLevel,3) or not positive(r.pilotLevel,3) or type(r.commissioned)~="boolean"
            or not positive(r.rentPrice,1e9) or not positive(r.pilotPrice,1e9) then return false end
    end
    return true
end
local function gate(g,id,level,commissioned)
    return type(g)=="table" and g.owner==id and g.online==true and positive(g.stationLevel,3) and g.stationLevel>=level and (not commissioned or g.commissioned==true)
end
local function funds(value,amount) return uint(value,1e9) and value>=amount end
local function receipt(s,kind,a,b) return "tycoon:"..s.owner..":"..kind..":"..tostring(a)..(b and ":"..tostring(b) or "") end
local function carrier(kind) return {kind=kind,issued=0,retired=0,autoEnabled=false} end
local stateKeys={schema=true,policyId=true,owner=true,factory=true,cycle=true,batchSeq=true,rentalSeq=true,stock=true,carriers=true,defenseByShip=true}
local carrierKeys={kind=true,issued=true,retired=true,autoEnabled=true,shipId=true,escorts=true,rentalId=true,rentalFee=true,manifest=true}
local manifestKeys={id=true,batch=true,batches=true,seq=true,route=true,phase=true,checkpoint=true,fee=true,paused=true}
local function slotId(s,i,c) return i==0 and "manual" or c.kind=="rental" and c.rentalId or "owned-"..i end
local function manifestId(s,i,c,batch,seq) return receipt(s,"delivery",slotId(s,i,c),tostring(seq).."-"..batch) end
function Rules.valid(s,p)
    if not policyValid(p) or not keys(s,stateKeys) or (s.schema~=1 and s.schema~=2) or s.policyId~=p.id or not owner(s.owner)
        or not positive(s.factory,#p.factory) or not uint(s.cycle,MAX) or not uint(s.batchSeq,MAX) or not uint(s.rentalSeq,MAX)
        or type(s.stock)~="table" or not array(s.stock,#s.stock) or not array(s.carriers,#p.slots+1) then return false end
    local seen,reserved={},0
    local assigned={}
    if type(s.defenseByShip)~="table" then return false end
    local defenseCount=0;for id,level in pairs(s.defenseByShip) do
        defenseCount+=1;local n=type(id)=="string" and tonumber(id)
        if defenseCount>64 or not positive(n,64) or tostring(n)~=id or not positive(level,#p.defensePrices) then return false end
    end
    for _,batch in ipairs(s.stock) do if not positive(batch,s.batchSeq) or seen[batch] then return false end;seen[batch]=true end
    local rentalIds={}
    for j,c in ipairs(s.carriers) do
        local i=j-1;local slot=p.slots[i]
        if not keys(c,carrierKeys) or not uint(c.issued,MAX) or not uint(c.retired,c.issued) or c.issued-c.retired>1 then return false end
        if type(c.autoEnabled)~="boolean" then return false end
        if i==0 then if c.kind~="manual" or c.shipId~=nil or c.escorts~=nil or c.autoEnabled then return false end
        elseif c.kind=="owned" or c.kind=="pilot" then
            if type(c.escorts)~="table" or #c.escorts>p.maxEscorts or not array(c.escorts,#c.escorts) then return false end
            if c.kind=="owned" then
                if not positive(c.shipId,64) or assigned[c.shipId] then return false end;assigned[c.shipId]=true
            elseif c.shipId~=nil or c.autoEnabled then return false end
            for _,e in ipairs(c.escorts) do
                if not keys(e,{shipId=true,level=true}) or not uint(e.level,#p.escortPrices) then return false end
                if e.shipId~=nil then
                    if c.kind~="owned" or not positive(e.shipId,64) or assigned[e.shipId] then return false end;assigned[e.shipId]=true
                end
            end
        elseif c.kind=="empty" or c.kind=="rental" then if c.shipId~=nil or c.escorts~=nil or c.autoEnabled then return false end
        else return false end
        if c.kind=="rental" then
            local n=type(c.rentalId)=="string" and tonumber(c.rentalId:match("^rent%-(%d+)$"))
            if not positive(n,s.rentalSeq) or c.rentalId~="rent-"..n or rentalIds[c.rentalId] or c.rentalFee~=slot.rentPrice then return false end
            rentalIds[c.rentalId]=true
        elseif c.rentalId~=nil or c.rentalFee~=nil then return false end
        local m=c.manifest
        if m then
            if c.kind=="empty" or c.kind=="pilot" or not keys(m,manifestKeys) or not positive(m.batch,s.batchSeq) or seen[m.batch] or m.seq~=c.issued
                or m.id~=manifestId(s,i,c,m.batch,m.seq) or m.route~=p.routeId or m.fee~=(c.kind=="owned" and p.autoFee or 0) or type(m.paused)~="boolean" then return false end
            local count=1
            if s.schema==2 and i==0 then
                if type(m.batches)~="table" or #m.batches<1 or #m.batches>64 or not array(m.batches,#m.batches) or m.batches[1]~=m.batch then return false end
                for _,batch in ipairs(m.batches) do
                    if not positive(batch,s.batchSeq) or seen[batch] then return false end
                    seen[batch]=true
                end
                count=#m.batches
            else
                if m.batches~=nil then return false end
                seen[m.batch]=true
            end
            if m.phase=="returning" then
                if c.kind~="owned" or c.retired~=m.seq or not uint(m.checkpoint,p.returning-1) then return false end
            else
                if c.retired+1~=m.seq then return false end
                if m.phase=="reserved" then if m.checkpoint~=0 or m.paused then return false end;reserved+=count
                elseif m.phase=="outbound" then if not uint(m.checkpoint,p.outbound-1) then return false end
                elseif m.phase=="arrived" then if m.checkpoint~=p.outbound or m.paused then return false end
                else return false end
            end
        elseif c.issued~=c.retired then return false end
    end
    return #s.stock+reserved<=p.factory[s.factory].cap
end
local function outcome(next,p,code,key,debit,credit)
    assert(Rules.valid(next,p),"invalid transition")
    return freeze(next),table.freeze({code=code,receipt=key,debit=debit or 0,credit=credit or 0})
end
local function active(s,p,g)
    return Rules.valid(s,p) and gate(g,s.owner,1,false)
end
function Rules.new(g,p)
    if not policyValid(p) or type(g)~="table" or not owner(g.owner) or not gate(g,g.owner,p.factory[1].stationLevel,p.factory[1].commissioned) then return nil,"locked" end
    local slots={carrier("manual")};for _=1,#p.slots do table.insert(slots,carrier("empty")) end
    return outcome({schema=1,policyId=p.id,owner=g.owner,factory=1,cycle=0,batchSeq=0,rentalSeq=0,stock={},carriers=slots,defenseByShip={}},p,"initialized",nil)
end
-- Explicit v7 storage migration must commit this state on the same profile key.
-- Legacy v6 states remain valid and unchanged until then. Other carriers stay single-batch.
function Rules.migrateBulk(s,p)
    if not Rules.valid(s,p) then return nil,"invalid_state" end
    if s.schema==2 then return freeze(clone(s)) end
    local n=clone(s);n.schema=2
    local m=n.carriers[1].manifest
    if m then m.batches={m.batch} end
    assert(Rules.valid(n,p))
    return freeze(n)
end
function Rules.manualCount(s,p)
    if not Rules.valid(s,p) then return nil end
    local m=s.carriers[1].manifest
    return m and (m.batches and #m.batches or 1) or 0
end
local function reservedStock(s)
    local n=#s.stock;for _,c in ipairs(s.carriers) do if c.manifest and c.manifest.phase=="reserved" then n+=c.manifest.batches and #c.manifest.batches or 1 end end;return n
end
-- Server completes actual active-session work externally. No catch-up by
-- elapsed offline time, no client-provided cycle completion or amount.
function Rules.produce(s,p,g,wallet,cycle,proof)
    if not active(s,p,g) then return nil,"locked" end
    local r=p.factory[s.factory]
    if not gate(g,s.owner,r.stationLevel,r.commissioned) or cycle~=s.cycle+1 or not uint(cycle,MAX) or s.batchSeq>MAX-r.batch
        or type(proof)~="table" or proof.owner~=s.owner or proof.cycle~=cycle or proof.observed~=true or proof.online~=true then return nil,"invalid_cycle" end
    if reservedStock(s)+r.batch>r.cap then return nil,"stock_full" end
    local cost=r.batch*p.manufactureCost;if not funds(wallet,cost) then return nil,"funds" end
    local n=clone(s);n.cycle=cycle;for _=1,r.batch do n.batchSeq+=1;table.insert(n.stock,n.batchSeq) end
    return outcome(n,p,"produced",receipt(s,"cycle",cycle),cost,0)
end
function Rules.upgradeFactory(s,p,g,wallet,target)
    if not active(s,p,g) or target~=s.factory+1 then return nil,"not_next" end
    local r=p.factory[target];if not r or not gate(g,s.owner,r.stationLevel,r.commissioned) or not funds(wallet,r.price) then return nil,"locked_or_funds" end
    local n=clone(s);n.factory=target;return outcome(n,p,"factory_upgraded",receipt(s,"factory",target),r.price,0)
end
local function emptySlot(s,p,g,i,own)
    if not active(s,p,g) or not positive(i,#p.slots) then return nil end
    local c,r=s.carriers[i+1],p.slots[i]
    if c.kind~="empty" or not gate(g,s.owner,own and r.pilotLevel or r.rentLevel,r.commissioned) then return nil end
    return r
end
-- Paying hires a pilot; it NEVER grants a ship. Assignment is separate and
-- must refer to an already owned eligible global hull, not a fictional copy.
function Rules.hirePilot(s,p,g,wallet,i)
    local r=emptySlot(s,p,g,i,true);if not r or not funds(wallet,r.pilotPrice) then return nil,"locked_or_funds" end
    local n=clone(s);local c=n.carriers[i+1];c.kind="pilot";c.escorts={}
    return outcome(n,p,"pilot_hired",receipt(s,"pilot",i),r.pilotPrice,0)
end
function Rules.shipLocked(s,p,shipId)
    if not positive(shipId,64) then return false end
    if not Rules.valid(s,p) then return true end -- invalid ledger never frees a hull
    for _,c in ipairs(s.carriers) do
        if c.shipId==shipId then return true end
        for _,e in ipairs(c.escorts or {}) do if e.shipId==shipId then return true end end
    end
    return false
end
local function ownsRole(g,shipId,role)
    return positive(shipId,64) and g.selfShip~=shipId and type(g.owned)=="table" and g.owned[tostring(shipId)]==true
        and type(g[role])=="table" and g[role][tostring(shipId)]==true
end
local function availableShip(s,p,g,shipId,role) return ownsRole(g,shipId,role) and not Rules.shipLocked(s,p,shipId) end
function Rules.assign(s,p,g,i,shipId)
    if not active(s,p,g) or not positive(i,#p.slots) then return nil,"locked" end
    local c,r=s.carriers[i+1],p.slots[i]
    if c.kind~="pilot" or not gate(g,s.owner,r.pilotLevel,r.commissioned) or not availableShip(s,p,g,shipId,"freighters") then return nil,"ship_unavailable" end
    local n=clone(s);local next=n.carriers[i+1];next.kind="owned";next.shipId=shipId;return outcome(n,p,"assigned",nil,0,0)
end
function Rules.unassign(s,p,g,i)
    if not active(s,p,g) or not positive(i,#p.slots) then return nil,"locked" end
    local c=s.carriers[i+1];if c.kind~="owned" or c.manifest then return nil,"busy" end
    local n=clone(s);local next=n.carriers[i+1];next.kind="pilot";next.shipId=nil;next.autoEnabled=false
    for _,e in ipairs(next.escorts) do e.shipId=nil end
    return outcome(n,p,"unassigned",nil,0,0)
end
function Rules.setAuto(s,p,g,i,enabled)
    if not active(s,p,g) or not positive(i,#p.slots) or type(enabled)~="boolean" or s.carriers[i+1].kind~="owned" then return nil,"locked" end
    local n=clone(s);n.carriers[i+1].autoEnabled=enabled;return outcome(n,p,"auto_changed",nil,0,0)
end
function Rules.rentCarrier(s,p,g,wallet,i)
    local r=emptySlot(s,p,g,i,false);if not r or not funds(wallet,r.rentPrice) or s.rentalSeq>=MAX then return nil,"locked_or_funds" end
    local n=clone(s);n.rentalSeq+=1;local c=n.carriers[i+1];c.kind="rental";c.rentalId="rent-"..n.rentalSeq;c.rentalFee=r.rentPrice
    return outcome(n,p,"rented",receipt(s,"rental",n.rentalSeq),r.rentPrice,0)
end
function Rules.upgradeDefense(s,p,g,wallet,i,target)
    if not active(s,p,g) or not positive(i,#p.slots) then return nil,"locked" end
    local c=s.carriers[i+1];local price=positive(target,#p.defensePrices) and p.defensePrices[target] or nil
    if c.kind~="owned" or c.manifest or not ownsRole(g,c.shipId,"freighters") or target~=(s.defenseByShip[tostring(c.shipId)] or 0)+1 or not price or not funds(wallet,price) then return nil,"locked_or_funds" end
    local n=clone(s);n.defenseByShip[tostring(c.shipId)]=target;return outcome(n,p,"defense_upgraded",receipt(s,"defense",c.shipId,target),price,0)
end
-- Extra escorts only for a personally owned freighter. The pilot hire pays
-- once and assigns a separately owned eligible ship; rental escorts fixed.
function Rules.hireEscort(s,p,g,wallet,i,shipId)
    if not active(s,p,g) or not positive(i,#p.slots) then return nil,"locked" end
    local c=s.carriers[i+1]
    if c.kind~="owned" or c.manifest or not ownsRole(g,c.shipId,"freighters") or #c.escorts>=p.maxEscorts or not availableShip(s,p,g,shipId,"escorts") or not funds(wallet,p.escortHirePrice) then return nil,"escort_unavailable" end
    local n=clone(s);table.insert(n.carriers[i+1].escorts,{shipId=shipId,level=0})
    return outcome(n,p,"escort_hired",receipt(s,"escort-pilot",i,#c.escorts+1),p.escortHirePrice,0)
end
function Rules.assignEscort(s,p,g,i,j,shipId)
    if not active(s,p,g) or not positive(i,#p.slots) then return nil,"locked" end
    local c=s.carriers[i+1];local e=c.escorts and c.escorts[j]
    if c.kind~="owned" or c.manifest or not ownsRole(g,c.shipId,"freighters") or not positive(j,#c.escorts) or e.shipId~=nil or not availableShip(s,p,g,shipId,"escorts") then return nil,"escort_unavailable" end
    local n=clone(s);n.carriers[i+1].escorts[j].shipId=shipId;return outcome(n,p,"escort_assigned",nil,0,0)
end
function Rules.unassignEscort(s,p,g,i,j)
    if not active(s,p,g) or not positive(i,#p.slots) then return nil,"locked" end
    local c=s.carriers[i+1];if c.kind~="owned" or c.manifest or not positive(j,#c.escorts) or not c.escorts[j].shipId then return nil,"busy" end
    local n=clone(s);n.carriers[i+1].escorts[j].shipId=nil;return outcome(n,p,"escort_unassigned",nil,0,0)
end
function Rules.upgradeEscort(s,p,g,wallet,i,j,target)
    if not active(s,p,g) or not positive(i,#p.slots) then return nil,"locked" end
    local c=s.carriers[i+1];local price=positive(target,#p.escortPrices) and p.escortPrices[target] or nil
    if c.kind~="owned" or c.manifest or not ownsRole(g,c.shipId,"freighters") or not positive(j,#c.escorts) or not ownsRole(g,c.escorts[j].shipId,"escorts") or target~=c.escorts[j].level+1 or not price or not funds(wallet,price) then return nil,"locked_or_funds" end
    local n=clone(s);n.carriers[i+1].escorts[j].level=target;return outcome(n,p,"escort_upgraded",receipt(s,"escort-upgrade",i.."-"..j,target),price,0)
end
local function allowedCarrier(s,p,g,i,identity)
    if not active(s,p,g) or not uint(i,#p.slots) then return nil end
    local c=s.carriers[i+1]
    if c.kind=="empty" or c.kind=="pilot" or slotId(s,i,c)~=identity then return nil end
    if i~=0 then local r=p.slots[i];if not gate(g,s.owner,c.kind=="owned" and r.pilotLevel or r.rentLevel,r.commissioned) then return nil end end
    if c.kind=="owned" then
        if not ownsRole(g,c.shipId,"freighters") then return nil end
        for _,e in ipairs(c.escorts) do if e.shipId and not ownsRole(g,e.shipId,"escorts") then return nil end end
    elseif c.kind=="manual" and (not positive(g.selfShip,64) or type(g.owned)~="table" or g.owned[tostring(g.selfShip)]~=true or Rules.shipLocked(s,p,g.selfShip)) then return nil
    end
    return c
end
-- Identity is manual, owned-N, or exact rent-N. FIFO shared stock is removed
-- atomically with manifest reservation; a rental already paid its one-trip fee.
function Rules.reserve(s,p,g,wallet,i,identity,freeUnits)
    local c=allowedCarrier(s,p,g,i,identity)
    if not c or c.manifest or c.kind=="owned" and not c.autoEnabled or c.issued>=MAX or #s.stock==0 then return nil,"unavailable" end
    local fee=c.kind=="owned" and p.autoFee or 0;if not funds(wallet,fee) then return nil,"funds" end
    local count=1
    if s.schema==2 and i==0 then
        -- freeUnits (tonnes; 4 per station batch) is computed by authoritative server using hold minus all
        -- existing ordinary/quest cargo. Never accept this from a remote.
        if not positive(freeUnits,1e9) then return nil,"hold_full" end
        count=math.min(math.floor(freeUnits/4),#s.stock)
        if count<1 then return nil,"hold_full" end
    elseif freeUnits~=nil then return nil,"unexpected_capacity" end
    local n=clone(s);local next=n.carriers[i+1];next.issued+=1;local batch=table.remove(n.stock,1)
    local id=manifestId(n,i,next,batch,next.issued)
    next.manifest={id=id,batch=batch,seq=next.issued,route=p.routeId,phase="reserved",checkpoint=0,fee=fee,paused=false}
    if s.schema==2 and i==0 then
        local batches={batch}
        for _=2,count do table.insert(batches,table.remove(n.stock,1)) end
        next.manifest.batches=batches
    end
    return outcome(n,p,"reserved",id..":reserve",fee,0)
end
-- Only an explicit pre-departure cancellation. No automatic re-rent/refund
-- after departure; the product itself keeps its original batch identity.
function Rules.cancel(s,p,g,i,identity,delivery)
    local c=allowedCarrier(s,p,g,i,identity)
    if not c then return nil,"unavailable" end
    local m=c.manifest
    if m and (m.id~=delivery or m.phase~="reserved") or not m and (c.kind~="rental" or delivery~=nil) then return nil,"departed_or_missing" end
    local n=clone(s);local next=n.carriers[i+1];local refund=0;local key
    if m then
        for _,batch in ipairs(m.batches or {m.batch}) do table.insert(n.stock,batch) end
        next.manifest=nil;next.retired=next.issued;refund=m.fee;key=m.id..":cancel"
    end
    if c.kind=="rental" then refund+=c.rentalFee;key=receipt(s,"cancel-rental",c.rentalId);next.kind="empty";next.rentalId=nil;next.rentalFee=nil end
    return outcome(n,p,"cancelled",key,0,refund)
end
local function mission(s,p,g,i,identity,id)
    local c=allowedCarrier(s,p,g,i,identity)
    if not c or not c.manifest or c.manifest.id~=id then return nil end
    return c.manifest,c
end
local function proofAt(proof,s,m,stage,index)
    return type(proof)=="table" and proof.owner==s.owner and proof.delivery==m.id and proof.route==m.route and proof.stage==stage
        and proof.checkpoint==index and proof.observed==true and proof.online==true
end
function Rules.depart(s,p,g,i,identity,id,proof)
    local m=mission(s,p,g,i,identity,id)
    if not m or m.phase~="reserved" or not proofAt(proof,s,m,"departure",0) then return nil,"not_departed" end
    local n=clone(s);n.carriers[i+1].manifest.phase="outbound";return outcome(n,p,"departed",id..":depart",0,0)
end
function Rules.checkpoint(s,p,g,i,identity,id,index,proof)
    local m=mission(s,p,g,i,identity,id)
    if not m or m.paused or (m.phase~="outbound" and m.phase~="returning") or index~=m.checkpoint+1 or not proofAt(proof,s,m,m.phase,index) then return nil,"wrong_checkpoint" end
    local n=clone(s);local c=n.carriers[i+1];local next=c.manifest;next.checkpoint=index
    if m.phase=="outbound" and index==p.outbound then next.phase="arrived"
    elseif m.phase=="returning" and index==p.returning then c.manifest=nil end
    return outcome(n,p,"checkpoint",id..":"..m.phase..":"..index,0,0)
end
-- A destination sale, NOT production/dispatch/arrival, returns a credit
-- outcome. Storage commits outcome.credit + state together exactly once.
function Rules.sell(s,p,g,i,identity,id,proof)
    local m,c=mission(s,p,g,i,identity,id)
    if not m or m.phase~="arrived" or m.paused or not proofAt(proof,s,m,"sale",p.outbound) then return nil,"not_sale" end
    local n=clone(s);local next=n.carriers[i+1];next.retired=next.issued
    if c.kind=="owned" then next.manifest.phase="returning";next.manifest.checkpoint=0
    else next.manifest=nil;if c.kind=="rental" then next.kind="empty";next.rentalId=nil;next.rentalFee=nil end end
    return outcome(n,p,"sold",id..":sale",0,p.salePrice*(m.batches and #m.batches or 1))
end
-- Abstract disabled/repair events; no invented repair price or combat effect.
-- The same durable manifest is resumed after verified external repair.
function Rules.suspend(s,p,g,i,identity,id,proof)
    local m=mission(s,p,g,i,identity,id)
    if not m or m.paused or (m.phase~="outbound" and m.phase~="returning") or not proofAt(proof,s,m,"disabled",m.checkpoint) then return nil,"not_disabled" end
    local n=clone(s);n.carriers[i+1].manifest.paused=true;return outcome(n,p,"paused",nil,0,0)
end
function Rules.resume(s,p,g,i,identity,id,proof)
    local m=mission(s,p,g,i,identity,id)
    if not m or not m.paused or not proofAt(proof,s,m,"repaired",m.checkpoint) or proof.repairConfirmed~=true then return nil,"not_repaired" end
    local n=clone(s);n.carriers[i+1].manifest.paused=false;return outcome(n,p,"resumed",nil,0,0)
end
return table.freeze(Rules)
