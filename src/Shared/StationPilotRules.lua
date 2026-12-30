-- Pure one-off commissioning order. Never pass a RemoteEvent payload as proof.
-- Caller reads the current profile inside a serialized conditional commit.
local Settlement=require(script.Parent.SettlementRules)
local Rules={capacity=1,creditCost=0,creditReward=0}
local steps={
    {action="collect",site="research",mode="space",receipt="station:pilot:v1:isolite"},
    {action="craft",site="port",mode="dock",receipt="station:pilot:v1:kit"},
    {action="deliver",site="engineering",mode="space",receipt="station:pilot:v1:installed"},
}
local ordinal={}
for i,row in ipairs(steps) do
    ordinal[row.action]=i
    table.freeze(row)
end
Rules.steps=table.freeze(steps)
local districts={research=true,logistics=true,engineering=true}
local function validOwner(id)
    return type(id)=="string" and #id>0 and #id<=64 and id:match("^[%w_%-]+$")~=nil
end

-- Only a contiguous prefix is valid. Inventory is derived, never persisted twice.
local function read(p,owner)
    if not validOwner(owner) or type(p)~="table" then return nil,"invalid_owner" end
    if Settlement.level(p)~=3 or not Settlement.eligible(p) or not districts[p.settlementDistrict] then
        return nil,"station_required"
    end
    local state=p.stationPilot
    if state==nil then return 0 end
    if type(state)~="table" or state.schema~=1 or state.owner~=owner or state.district~=p.settlementDistrict
        or type(state.receipts)~="table" then return nil,"invalid_state" end
    for k in pairs(state) do
        if k~="schema" and k~="owner" and k~="district" and k~="receipts" then return nil,"invalid_state" end
    end
    local n=0
    for key,value in pairs(state.receipts) do
        if type(key)~="number" or not steps[key] or value~=steps[key].receipt then return nil,"invalid_receipt" end
        n+=1
    end
    if n==0 then return nil,"invalid_state" end
    for i=1,n do
        if state.receipts[i]~=steps[i].receipt then return nil,"receipt_gap" end
    end
    return n
end

function Rules.snapshot(p,owner)
    local n,err=read(p,owner)
    if not n then return nil,err end
    return table.freeze({revision=n,isolite=n==1 and 1 or 0,kit=n==2 and 1 or 0,
        installed=n==3,nextStep=steps[n+1]})
end

-- owner comes from the authenticated profile key. Server derives actor, live
-- site proximity/stationary status, mode and system separately for this pilot.
-- Returns replacement stationPilot ONLY, status and stable receipt. No wallet.
function Rules.propose(p,owner,action,expected,proof)
    local n,err=read(p,owner)
    if not n then return nil,err end
    if type(proof)~="table" or proof.actor~=owner then return nil,"wrong_actor" end
    local i=ordinal[action]
    if not i then return nil,"unknown_action" end
    local row=steps[i]
    if i<=n then return nil,"already_committed",row.receipt end
    if expected~=n then return nil,"stale_revision" end
    if i~=n+1 then return nil,"out_of_order" end
    if p.system~="outlands" or proof.system~=p.system or proof.mode~=row.mode
        or proof.site~=row.site or proof.present~=true or proof.alive~=true then
        return nil,"wrong_context"
    end
    local receipts={}
    for j=1,i do receipts[j]=steps[j].receipt end
    return table.freeze({schema=1,owner=owner,district=p.settlementDistrict,
        receipts=table.freeze(receipts)}),"proposed",row.receipt
end

return table.freeze(Rules)
