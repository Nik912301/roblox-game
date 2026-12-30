-- Exact-source tests. No World, external effects or profile calls.
local function deny(a,b,expected) assert(a==nil and b==expected,tostring(b)) end
local function valid(state,revision,amount,sold)
    assert(Rules.valid(state) and state.revision==revision and table.isfrozen(state))
    local snap=Rules.snapshot(state)
    assert(snap.remaining==amount and snap.sold==sold and snap.available+snap.held+snap.sold==4)
end
local s,out=Rules.spawn("event-A_1")
valid(s,0,600,0); assert(out.code=="spawned" and table.isfrozen(out))
for i=1,4 do
    assert(s.containers[i].id=="event-A_1:"..i and s.containers[i].state=="available")
    assert(table.isfrozen(s.containers[i]))
end
local duplicate,reason=Rules.spawn("event-A_1",s); deny(duplicate,reason,"already_spawned")
for _,id in ipairs({"","bad:id","bad id",string.rep("x",65),42}) do
    local a,b=Rules.spawn(id); deny(a,b,"invalid_event")
end
local token=s.containers[1].id
local a,b=Rules.claim(s,"other:1","alice"); deny(a,b,"invalid_token")
a,b=Rules.claim(s,token,""); deny(a,b,"invalid_holder")
a,b=Rules.claim(s,token,3); deny(a,b,"invalid_holder")
a,b=Rules.claim(s,token,string.rep("x",129)); deny(a,b,"invalid_holder")
local held=assert(Rules.claim(s,token,"opaque:Alice")); valid(held,1,600,0)
assert(s.containers[1].state=="available" and held.containers[1].holder=="opaque:Alice")
a,b=Rules.claim(held,token,"bob"); deny(a,b,"not_available")
a,b=Rules.sell(held,token,"bob"); deny(a,b,"not_holder")
a,b=Rules.release(held,token,"bob"); deny(a,b,"not_holder")
a,b=Rules.transfer(held,token,"bob","alice"); deny(a,b,"not_holder")
a,b=Rules.transfer(held,token,"opaque:Alice","opaque:Alice"); deny(a,b,"invalid_recipient")
-- Immutable branch demonstration: two proposals may be valid against the
-- same old revision. Trusted owner must accept at most one with CAS/serialise.
local soldBranch,receiptBranch=Rules.sell(held,token,"opaque:Alice")
local transferBranch,transferOutcome=Rules.transfer(held,token,"opaque:Alice","bob")
assert(soldBranch.revision==2 and transferBranch.revision==2 and held.revision==1)
assert(receiptBranch.credits==150 and transferOutcome.credits==nil)
assert(receiptBranch.receipt=="raid:event-A_1:1" and transferBranch.containers[1].holder=="bob")
-- Simulate owner CAS: accept transfer first, reject stale sale proposal.
local authoritative=held
local function commit(prior,proposal)
    if authoritative~=prior or proposal.revision~=prior.revision+1 then return false end
    authoritative=proposal; return true
end
assert(commit(held,transferBranch) and not commit(held,soldBranch))
a,b=Rules.sell(authoritative,token,"opaque:Alice"); deny(a,b,"not_holder")
local released=assert(Rules.release(authoritative,token,"bob")); valid(released,3,600,0)
a,b=Rules.release(released,token,"bob"); deny(a,b,"not_holder")
local reclaimed=assert(Rules.claim(released,token,"charlie")); valid(reclaimed,4,600,0)
local current,receipt=Rules.sell(reclaimed,token,"charlie")
valid(current,5,450,1)
assert(receipt.receipt==receiptBranch.receipt and receipt.soldTo=="charlie" and receipt.credits==150)
assert(current.containers[1].holder==nil and current.containers[1].state=="sold")
a,b=Rules.sell(current,token,"charlie"); deny(a,b,"already_sold")
a,b=Rules.claim(current,token,"other"); deny(a,b,"already_sold")
a,b=Rules.release(current,token,"charlie"); deny(a,b,"already_sold")
a,b=Rules.transfer(current,token,"charlie","other"); deny(a,b,"already_sold")
local receipts={[receipt.receipt]=true}; local total=receipt.credits
for i=2,4 do
    local id=current.containers[i].id
    current=assert(Rules.claim(current,id,"charlie"))
    current,receipt=Rules.sell(current,id,"charlie")
    assert(not receipts[receipt.receipt]); receipts[receipt.receipt]=true; total+=receipt.credits
end
valid(current,11,0,4); assert(total==600)
-- Malformed persisted state: duplicate/wrong token, sold lacking receipt,
-- available with holder, illegal fifth token and invalid revision.
local function copy()
    local rows={}; for i,row in ipairs(s.containers) do rows[i]=table.clone(row) end
    return {eventId=s.eventId,revision=0,containers=rows}
end
local bad=copy(); bad.containers[2].id=token; assert(not Rules.valid(bad))
bad=copy(); bad.containers[1].holder="alice"; assert(not Rules.valid(bad))
bad=copy(); bad.containers[1].state="held"; bad.containers[1].holder="alice"; assert(not Rules.valid(bad))
bad=copy(); bad.containers[1].state="sold"; bad.containers[1].soldTo="alice"; assert(not Rules.valid(bad))
bad=copy(); bad.containers[5]={id="fifth",state="available"}; assert(not Rules.valid(bad))
bad=copy(); bad.revision=0/0; assert(not Rules.valid(bad)); a,b=Rules.claim(bad,token,"alice"); deny(a,b,"invalid_state")
-- A legitimate restored mutable input stays untouched/unfrozen.
local mutable=copy(); local copied=assert(Rules.claim(mutable,token,"alice"))
assert(not table.isfrozen(mutable) and not table.isfrozen(mutable.containers[2]) and mutable.containers[1].holder==nil)
assert(table.isfrozen(Rules) and table.isfrozen(copied.containers) and table.isfrozen(copied.containers[2]))
-- Death/disconnect release is one revision for every current unsold token.
-- Already sold tokens and another pilot's cargo are unchanged.
local death=assert(Rules.spawn("death-race"))
local boxIds={}; for i,row in ipairs(death.containers) do boxIds[i]=row.id end
for i=1,3 do death=assert(Rules.claim(death,boxIds[i],"pilot-A")) end
death=assert(Rules.claim(death,boxIds[4],"pilot-B"))
death=assert(Rules.sell(death,boxIds[1],"pilot-A"))
local prior=death
local drop,dropOutcome=Rules.releaseAll(prior,"pilot-A")
assert(drop.revision==prior.revision+1 and dropOutcome.code=="released_all")
assert(#dropOutcome.releasedIds==2 and dropOutcome.releasedIds[1]==boxIds[2] and dropOutcome.releasedIds[2]==boxIds[3])
assert(table.isfrozen(dropOutcome.releasedIds) and dropOutcome.credits==nil)
assert(drop.containers[1].state=="sold" and drop.containers[1].receipt==prior.containers[1].receipt)
assert(drop.containers[4].holder=="pilot-B" and drop.containers[2].state=="available" and drop.containers[3].state=="available")
assert(prior.containers[2].holder=="pilot-A" and Rules.snapshot(drop).remaining==450)
local dwhy; a,dwhy=Rules.releaseAll(drop,"pilot-A"); deny(a,dwhy,"nothing_held")
a,dwhy=Rules.releaseAll(drop,""); deny(a,dwhy,"invalid_holder")
-- Death v sale race: both proposals against the same prior can appear valid;
-- owner commits one revision, then recomputes the losing operation from it.
local saleFirst,saleOutcome=Rules.sell(prior,boxIds[2],"pilot-A")
assert(saleFirst.revision==drop.revision and saleOutcome.credits==150)
local afterSaleDrop,afterSaleOutcome=Rules.releaseAll(saleFirst,"pilot-A")
assert(#afterSaleOutcome.releasedIds==1 and afterSaleOutcome.releasedIds[1]==boxIds[3])
assert(afterSaleDrop.containers[2].state=="sold" and Rules.snapshot(afterSaleDrop).remaining==300)
a,dwhy=Rules.sell(drop,boxIds[2],"pilot-A"); deny(a,dwhy,"not_holder")
-- If death commits first, another current player may claim and sell it once.
local pickup=assert(Rules.claim(drop,boxIds[2],"pilot-B"))
local paid,paidReceipt=Rules.sell(pickup,boxIds[2],"pilot-B")
assert(paidReceipt.receipt==saleOutcome.receipt and paidReceipt.soldTo=="pilot-B")
a,dwhy=Rules.sell(paid,boxIds[2],"pilot-A"); deny(a,dwhy,"already_sold")
assert(Rules.snapshot(paid).remaining==300)
return "PASS raid four stable containers, fixed purse, holder transfer/release, terminal sell, receipts, stale branch CAS, malformed state, immutable transitions, atomic drop and death/sale race"
