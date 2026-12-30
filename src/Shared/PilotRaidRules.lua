-- Pure fictional raid cargo state machine. No wallet, world, player, clock
-- or persistence access. A trusted server must serialise commits by revision.
local Rules={}
Rules.containerCount=4
Rules.containerPrice=150
Rules.purse=Rules.containerCount*Rules.containerPrice
local MAX_REVISION=9007199254740991

local function validEvent(id)
    return type(id)=="string" and #id>=1 and #id<=64 and string.match(id,"^[A-Za-z0-9_%-]+$")~=nil
end
local function validHolder(id)
    -- Opaque upstream server identity. No conversion, ordering or aliasing.
    return type(id)=="string" and #id>=1 and #id<=128
end
local function validOrdinal(i)
    return type(i)=="number" and i>=1 and i<=Rules.containerCount and i%1==0
end
function Rules.containerId(eventId,ordinal)
    if not validEvent(eventId) or not validOrdinal(ordinal) then return nil end
    return eventId..":"..tostring(ordinal)
end
function Rules.receipt(eventId,ordinal)
    local id=Rules.containerId(eventId,ordinal)
    return id and "raid:"..id or nil
end
local function exactKeys(row,allowed)
    if type(row)~="table" then return false end
    for k in pairs(row) do if not allowed[k] then return false end end
    return true
end
local stateKeys={eventId=true,revision=true,containers=true}
local containerKeys={id=true,state=true,holder=true,soldTo=true,receipt=true}

-- Shape and invariants only. Authenticity and current revision are the
-- owning server's responsibility; never trust a table supplied by a client.
function Rules.valid(state)
    if not exactKeys(state,stateKeys) or not validEvent(state.eventId) then return false end
    local rev=state.revision
    if type(rev)~="number" or rev<0 or rev>MAX_REVISION or rev%1~=0 then return false end
    local boxes=state.containers
    if type(boxes)~="table" then return false end
    local count=0
    for k in pairs(boxes) do if not validOrdinal(k) then return false end count+=1 end
    if count~=Rules.containerCount then return false end
    local sold,held=0,0
    for i=1,Rules.containerCount do
        local box=boxes[i]
        if not exactKeys(box,containerKeys) or box.id~=Rules.containerId(state.eventId,i) then return false end
        if box.state=="available" then
            if box.holder~=nil or box.soldTo~=nil or box.receipt~=nil then return false end
        elseif box.state=="held" then
            if not validHolder(box.holder) or box.soldTo~=nil or box.receipt~=nil then return false end
            held+=1
        elseif box.state=="sold" then
            if box.holder~=nil or not validHolder(box.soldTo) or box.receipt~=Rules.receipt(state.eventId,i) then return false end
            sold+=1
        else return false end
    end
    -- Every held token needs at least a claim; each sale needs two steps.
    return rev>=held+sold*2
end

local function freezeState(eventId,revision,boxes)
    for i=1,#boxes do if not table.isfrozen(boxes[i]) then table.freeze(boxes[i]) end end
    return table.freeze({eventId=eventId,revision=revision,containers=table.freeze(boxes)})
end
local function outcome(state,code,fields)
    local result={code=code,eventId=state.eventId,revision=state.revision}
    for k,v in pairs(fields or {}) do result[k]=v end
    return table.freeze(result)
end

function Rules.spawn(eventId,existingState)
    if existingState~=nil then return nil,"already_spawned" end
    if not validEvent(eventId) then return nil,"invalid_event" end
    local boxes={}
    for i=1,Rules.containerCount do boxes[i]={id=Rules.containerId(eventId,i),state="available"} end
    local state=freezeState(eventId,0,boxes)
    return state,outcome(state,"spawned")
end

local function locate(state,token,actor)
    if not Rules.valid(state) then return nil,nil,"invalid_state" end
    if not validHolder(actor) then return nil,nil,"invalid_holder" end
    if type(token)~="string" then return nil,nil,"invalid_token" end
    for i,box in ipairs(state.containers) do
        if box.id==token then return i,box end
    end
    return nil,nil,"invalid_token"
end
local function change(state,i,box,code,fields)
    if state.revision>=MAX_REVISION then return nil,"revision_limit" end
    -- Copy all rows, even if an authorised restored state was not frozen.
    -- This prevents accidental mutation or freezing of the caller's input.
    local boxes={}
    for j,row in ipairs(state.containers) do boxes[j]=j==i and box or table.clone(row) end
    local nextState=freezeState(state.eventId,state.revision+1,boxes)
    return nextState,outcome(nextState,code,fields)
end

function Rules.claim(state,token,playerId)
    local i,box,why=locate(state,token,playerId)
    if not i then return nil,why end
    if box.state=="sold" then return nil,"already_sold" end
    if box.state~="available" then return nil,"not_available" end
    return change(state,i,{id=box.id,state="held",holder=playerId},"claimed",{containerId=box.id,holder=playerId})
end

function Rules.transfer(state,token,fromId,toId)
    local i,box,why=locate(state,token,fromId)
    if not i then return nil,why end
    if not validHolder(toId) or fromId==toId then return nil,"invalid_recipient" end
    if box.state=="sold" then return nil,"already_sold" end
    if box.state~="held" or box.holder~=fromId then return nil,"not_holder" end
    return change(state,i,{id=box.id,state="held",holder=toId},"transferred",{containerId=box.id,holder=toId})
end

function Rules.release(state,token,playerId)
    local i,box,why=locate(state,token,playerId)
    if not i then return nil,why end
    if box.state=="sold" then return nil,"already_sold" end
    if box.state~="held" or box.holder~=playerId then return nil,"not_holder" end
    return change(state,i,{id=box.id,state="available"},"released",{containerId=box.id})
end

-- Atomically propose releasing every unsold token held by one pilot. The
-- world owner supplies physical drop positions after committing this revision.
-- Sold tokens remain terminal, including a sale committed before death.
function Rules.releaseAll(state,playerId)
    if not Rules.valid(state) then return nil,"invalid_state" end
    if not validHolder(playerId) then return nil,"invalid_holder" end
    local ids,boxes={},{}
    for i,box in ipairs(state.containers) do
        if box.state=="held" and box.holder==playerId then
            boxes[i]={id=box.id,state="available"}
            ids[#ids+1]=box.id
        else boxes[i]=table.clone(box) end
    end
    if #ids==0 then return nil,"nothing_held" end
    if state.revision>=MAX_REVISION then return nil,"revision_limit" end
    local nextState=freezeState(state.eventId,state.revision+1,boxes)
    return nextState,outcome(nextState,"released_all",{releasedIds=table.freeze(ids)})
end

function Rules.sell(state,token,playerId)
    local i,box,why=locate(state,token,playerId)
    if not i then return nil,why end
    if box.state=="sold" then return nil,"already_sold" end
    if box.state~="held" or box.holder~=playerId then return nil,"not_holder" end
    local receipt=Rules.receipt(state.eventId,i)
    -- This returns a proposed result only. It never credits a wallet. The
    -- owner must atomically commit the current revision, receipt and payout.
    return change(state,i,{id=box.id,state="sold",soldTo=playerId,receipt=receipt},"sold",
        {containerId=box.id,soldTo=playerId,receipt=receipt,credits=Rules.containerPrice})
end

function Rules.snapshot(state)
    if not Rules.valid(state) then return nil,"invalid_state" end
    local available,held,sold=0,0,0
    for _,box in ipairs(state.containers) do
        if box.state=="available" then available+=1 elseif box.state=="held" then held+=1 else sold+=1 end
    end
    local spent=sold*Rules.containerPrice
    return table.freeze({eventId=state.eventId,revision=state.revision,available=available,held=held,sold=sold,
        containerPrice=Rules.containerPrice,purse=Rules.purse,soldValue=spent,remaining=Rules.purse-spent})
end
return table.freeze(Rules)
