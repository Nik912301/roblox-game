-- Exact-source test; only pure synthetic profile tables, no World/DataStore.
local function ready(ship,credits)
    return {seen={lab=true,jade=true},sail=true,chapter2={done={C03=true}},completed={},ship=ship,credits=credits}
end
local function claim(p,target)
    local row=Rules.levels[target]
    assert(Rules.canPurchase(p,target))
    -- Represents completed atomic server debit+receipt; Rules never mutates.
    p.credits-=row.price
    p.completed[Rules.receipt(target)]=true
end
assert(Rules.level({})==0 and not Rules.eligible({}))
local novice=ready(1,100000)
for _,key in ipairs({"lab","jade"}) do
    novice.seen[key]=nil; assert(not Rules.canPurchase(novice,1)); novice.seen[key]=true
end
novice.sail=false; assert(not Rules.canPurchase(novice,1)); novice.sail=true
novice.chapter2.done.C03=false; assert(not Rules.canPurchase(novice,1)); novice.chapter2.done.C03=true
assert(Rules.eligible(novice) and Rules.receipt(0)==nil and Rules.receipt(4)==nil and Rules.receipt(1.5)==nil)
assert(not Rules.canPurchase(novice,2) and not Rules.canPurchase(novice,3))
local p=ready(4,18799)
local info=Rules.snapshot(p)
assert(info.nextPrice==6800 and info.remaining==11999 and info.recommendedReserve==2000 and info.canPurchase)
claim(p,1); assert(Rules.level(p)==1 and p.credits==11999 and not Rules.canPurchase(p,1))
local row,ok,why=Rules.next(p); assert(row==Rules.levels[2] and not ok and why=="project_required")
assert(Rules.canProject(p,"survey") and not Rules.canProject(p,"terminal"))
p.completed[Rules.projects[1].receipt]=true
assert(not Rules.canProject(p,"survey") and Rules.canPurchase(p,2))
claim(p,2); assert(Rules.level(p)==2 and p.credits==7199 and not Rules.canPurchase(p,2))
assert(Rules.canProject(p,"terminal") and Rules.projects[2].seconds==8)
p.completed[Rules.projects[2].receipt]=true
assert(not Rules.canProject(p,"terminal") and not Rules.canPurchase(p,3))
p.credits=7200
assert(Rules.snapshot(p).lowReserve and Rules.canPurchase(p,3))
claim(p,3); assert(Rules.level(p)==3 and p.credits==0 and Rules.snapshot(p).supplierBlueprint)
assert(not Rules.canPurchase(p,3) and not Rules.canPurchase(p,4) and not Rules.canProject(p,"terminal"))
assert(not Rules.canPurchase(p,0/0) and not Rules.canPurchase(p,"1"))
local invalid=ready(1,6800); invalid.completed[Rules.receipt(2)]=true
assert(Rules.level(invalid)==nil and not Rules.snapshot(invalid).valid and not Rules.canPurchase(invalid,1))
invalid.completed={}; invalid.completed[Rules.projects[1].receipt]=true
assert(Rules.level(invalid)==nil and not Rules.canProject(invalid,"survey"))
invalid.completed={}; invalid.completed[Rules.receipt(1)]=true; invalid.completed[Rules.receipt(2)]=true
assert(Rules.level(invalid)==nil)
invalid.completed={}; invalid.completed[Rules.receipt(1)]="true"; assert(Rules.level(invalid)==nil)
local noMoney=ready(1,6799); assert(not Rules.canPurchase(noMoney,1)); noMoney.credits=0/0; assert(not Rules.canPurchase(noMoney,1))
local exact=ready(1,6800); local snapshot=Rules.snapshot(exact)
assert(snapshot.lowReserve and snapshot.canPurchase and snapshot.remaining==0 and exact.credits==6800 and next(exact.completed)==nil)
assert(Rules.levels[1].price+Rules.levels[2].price+Rules.levels[3].price==18800)
assert(table.isfrozen(Rules) and table.isfrozen(Rules.levels) and table.isfrozen(Rules.levels[1]))
return "PASS settlement eligibility, exact spend, project order, receipt continuity, repeat rejection, reserve advisory, immutable rules"
