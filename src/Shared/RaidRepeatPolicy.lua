-- Pure prototype for a fictional virtual-credit economy. Never accept client time,
-- event provenance, lease/revision, pending keys or states as authoritative.
local Policy={window=150,admission=600,cap=4,amount=150,minIssueGap=150,maxRows=20}
local MAX_TIME=4102444800 -- 2100; exact integer seconds, bounded before arithmetic.
local function integer(t) return type(t)=="number" and t>=0 and t<=MAX_TIME and t%1==0 end
local function validEvent(id) return type(id)=="string" and #id>=1 and #id<=64 and string.match(id,"^[A-Za-z0-9_%-]+$")~=nil end
local function ordinal(i) return type(i)=="number" and i>=1 and i<=4 and i%1==0 end
local function keys(row,allowed)
    if type(row)~="table" then return false end
    for k in pairs(row) do if not allowed[k] then return false end end
    return true
end
function Policy.receipt(issued,eventId,i)
    if not integer(issued) or not validEvent(eventId) or not ordinal(i) then return nil end
    return "raid2:"..string.format("%.0f",issued)..":"..eventId..":"..tostring(i)
end
local function parse(receipt)
    if type(receipt)~="string" or #receipt>90 then return nil end
    local time,id,i=string.match(receipt,"^raid2:([0-9]+):([A-Za-z0-9_%-]+):([1-4])$")
    if not time then return nil end
    local issued,index=tonumber(time),tonumber(i)
    if Policy.receipt(issued,id,index)~=receipt then return nil end
    return issued,id,index
end
local function legacy(receipt)
    if type(receipt)~="string" or #receipt>71 then return false end
    local id,i=string.match(receipt,"^raid:([A-Za-z0-9_%-]+):([1-4])$")
    return validEvent(id) and i~=nil
end
local ledgerKeys={version=true,clock=true,firstReceipt=true,legacyAt=true,rows=true}
local rowKeys={receipt=true,reservedAt=true,paidAt=true,releasedAt=true}
local function usage(rows,now)
    local held,recent=0,0
    for _,row in ipairs(rows) do
        if not row.paidAt and not row.releasedAt then held+=1 elseif row.paidAt and now-row.paidAt<Policy.window then recent+=1 end
    end
    return held,recent
end
function Policy.valid(p)
    if not keys(p,ledgerKeys) or p.version~=2 or not integer(p.clock) or type(p.rows)~="table" then return false end
    if p.firstReceipt~=nil and not legacy(p.firstReceipt) and not parse(p.firstReceipt) then return false end
    if legacy(p.firstReceipt) and not p.legacyAt then return false end
    local firstIssued=parse(p.firstReceipt)
    if firstIssued and (firstIssued>p.clock or p.legacyAt~=nil) then return false end
    if p.legacyAt~=nil and (not integer(p.legacyAt) or p.legacyAt>p.clock or not legacy(p.firstReceipt)) then return false end
    local count,seen=0,{}
    for i,row in pairs(p.rows) do
        if type(i)~="number" or i<1 or i%1~=0 or i>Policy.maxRows or not keys(row,rowKeys) then return false end
        count+=1
        local issued=parse(row.receipt)
        if not issued or seen[row.receipt] or not integer(row.reservedAt) or row.reservedAt<issued or row.reservedAt>=issued+Policy.admission or row.reservedAt>p.clock then return false end
        seen[row.receipt]=true
        if row.paidAt~=nil and (not p.firstReceipt or not integer(row.paidAt) or row.paidAt<row.reservedAt or row.paidAt>p.clock or row.releasedAt~=nil) then return false end
        if row.releasedAt~=nil and (not integer(row.releasedAt) or row.releasedAt<row.reservedAt or row.releasedAt>p.clock) then return false end
        if row.receipt==p.firstReceipt and not row.paidAt then return false end
    end
    if firstIssued and not seen[p.firstReceipt] and p.clock-firstIssued<Policy.admission then return false end
    if count~=#p.rows or count>Policy.maxRows then return false end
    for i=1,count do if p.rows[i]==nil then return false end end
    if p.legacyAt and p.clock-p.legacyAt<Policy.window and count>0 then return false end
    local held,recent=usage(p.rows,p.clock)
    return held+recent<=Policy.cap
end
local function freeze(clock,first,rows,legacyAt)
    for i,row in ipairs(rows) do if not table.isfrozen(row) then rows[i]=table.freeze(table.clone(row)) end end
    return table.freeze({version=2,clock=clock,firstReceipt=first,legacyAt=legacyAt,rows=table.freeze(rows)})
end
-- The legacy completed map is NOT edited. Keep all old receipts in the profile.
-- No legacy credit is reminted, and the original first sale time is unknown.
function Policy.migrate(completed,now)
    if type(completed)~="table" or not integer(now) then return nil,"invalid_migration" end
    local old={}
    for receipt,value in pairs(completed) do
        if type(receipt)=="string" and string.sub(receipt,1,5)=="raid:" then
            if not legacy(receipt) or value~=true then return nil,"invalid_legacy" end
            table.insert(old,receipt)
        elseif type(receipt)=="string" and string.sub(receipt,1,6)=="raid2:" then return nil,"invalid_legacy"
        end
    end
    if #old>Policy.cap then return nil,"invalid_legacy" end
    table.sort(old)
    -- Without legacy sale timestamps, conservatively reserve the first rolling interval.
    return freeze(now,old[1],{},#old>0 and now or nil),"migrated"
end
local function prepare(p,now,protected)
    if not Policy.valid(p) or not integer(now) then return nil,"invalid_state" end
    if now<p.clock then return nil,"clock_backwards" end
    if protected~=nil then
        if type(protected)~="table" then return nil,"invalid_pending" end
        local n=0
        for key,value in pairs(protected) do n+=1;if n>Policy.maxRows or not parse(key) or value~=true then return nil,"invalid_pending" end end
    end
    local rows={}
    for _,row in ipairs(p.rows) do
        local issued=parse(row.receipt)
        -- A paid tombstone lives through BOTH windows. After removal, that
        -- event is too old for fresh admission, so it cannot be paid twice.
        if (not row.paidAt and not row.releasedAt) or (row.paidAt and now-row.paidAt<Policy.window) or now-issued<Policy.admission or protected and protected[row.receipt] then
            table.insert(rows,row)
        end
    end
    return rows
end
local function locate(rows,receipt)
    for i,row in ipairs(rows) do if row.receipt==receipt then return i,row end end
end
function Policy.prune(p,now,protected)
    local rows,reason=prepare(p,now,protected)
    if not rows then return nil,reason end
    return freeze(now,p.firstReceipt,rows,p.legacyAt),"pruned"
end
function Policy.reserve(p,receipt,now,protected)
    local issued=parse(receipt)
    if not issued then return nil,"invalid_receipt" end
    local rows,reason=prepare(p,now,protected)
    if not rows then return nil,reason end
    local _,row=locate(rows,receipt)
    if row then return nil,row.paidAt and "already_paid" or row.releasedAt and "already_released" or "already_reserved" end
    if now<issued or now-issued>=Policy.admission then return nil,"admission_closed" end
    if p.legacyAt and now-p.legacyAt<Policy.window then return nil,"legacy_window" end
    local held,recent=usage(rows,now)
    if held+recent>=Policy.cap then return nil,"quota" end
    if #rows>=Policy.maxRows then return nil,"ledger_full" end
    table.insert(rows,{receipt=receipt,reservedAt=now})
    return freeze(now,p.firstReceipt,rows,p.legacyAt),"reserved"
end
-- A sale is only a pure transition. The caller must commit this next ledger,
-- credit +150, exact receipt and revision in ONE profile-key UpdateAsync.
-- If already paid, amount is ZERO. Never retry a missing receipt as a new claim.
function Policy.sell(p,receipt,now,protected)
    if not parse(receipt) then return nil,"invalid_receipt" end
    local rows,reason=prepare(p,now,protected)
    if not rows then return nil,reason end
    local i,row=locate(rows,receipt)
    if not row then return nil,"missing_reservation" end
    if row.releasedAt then return nil,"already_released" end
    if row.paidAt then return freeze(now,p.firstReceipt,rows,p.legacyAt),"already_paid",0 end
    rows[i]={receipt=receipt,reservedAt=row.reservedAt,paidAt=now}
    return freeze(now,p.firstReceipt or receipt,rows,p.legacyAt),"paid",Policy.amount
end
-- Release only after the external lease/revision protocol has proven no sale
-- can still commit. Pending or ambiguous rows cannot become claimable cargo.
function Policy.release(p,receipt,now,protected)
    if not parse(receipt) then return nil,"invalid_receipt" end
    local rows,reason=prepare(p,now,protected)
    if not rows then return nil,reason end
    if protected and protected[receipt] then return nil,"pending" end
    local i,row=locate(rows,receipt)
    if not row or row.paidAt then return nil,"not_reserved" end
    if row.releasedAt then return freeze(now,p.firstReceipt,rows,p.legacyAt),"already_released" end
    rows[i]={receipt=receipt,reservedAt=row.reservedAt,releasedAt=now}
    return freeze(now,p.firstReceipt,rows,p.legacyAt),"released"
end
function Policy.status(p,receipt)
    if not Policy.valid(p) then return nil end
    local _,row=locate(p.rows,receipt)
    return row and (row.paidAt and "paid" or row.releasedAt and "released" or "reserved") or nil
end
-- Acquisition of a NEW profile lease fences the old writer. Release only
-- its orphan holds, preserving exact released tombstones for old authority.
function Policy.orphans(p,now)
    if not Policy.valid(p) or not integer(now) or now<p.clock then return nil end
    local rows={}
    for i,row in ipairs(p.rows) do
        rows[i]=not row.paidAt and not row.releasedAt and {receipt=row.receipt,reservedAt=row.reservedAt,releasedAt=now} or row
    end
    return freeze(now,p.firstReceipt,rows,p.legacyAt)
end
function Policy.snapshot(p,now)
    if not Policy.valid(p) or not integer(now) then return nil end
    local at=math.max(now,p.clock)
    local held,recent=usage(p.rows,at)
    return table.freeze({held=held,recent=recent,remaining=p.legacyAt and at-p.legacyAt<Policy.window and 0 or Policy.cap-held-recent,rows=#p.rows,blueprint=p.firstReceipt~=nil,clockBlocked=now<p.clock})
end
function Policy.canIssue(lastIssue,open,now)
    if not integer(now) or type(open)~="boolean" or lastIssue~=nil and not integer(lastIssue) then return false end
    return not open and (lastIssue==nil or now>=lastIssue+Policy.minIssueGap)
end
return table.freeze(Policy)
