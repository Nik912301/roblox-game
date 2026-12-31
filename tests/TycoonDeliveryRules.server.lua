-- Proposal numbers ONLY; same pure transitions under any validated server policy.
local policy={id="tycoon-proposal",manufactureCost=25,autoFee=25,salePrice=150,escortCount=2,maxEscorts=2,escortHirePrice=200,defensePrices={100,200},escortPrices={80,160},routeId="outlands-nacre-port",outbound=3,returning=3,
 factory={{stationLevel=1,commissioned=false,cap=2,batch=1,cycleSeconds=120,price=0},{stationLevel=2,commissioned=false,cap=3,batch=1,cycleSeconds=90,price=900},{stationLevel=3,commissioned=true,cap=4,batch=2,cycleSeconds=120,price=1800}},
 slots={{rentLevel=1,pilotLevel=2,commissioned=false,rentPrice=60,pilotPrice=600},{rentLevel=3,pilotLevel=3,commissioned=true,rentPrice=60,pilotPrice=600}}}
local g={owner="pilot-71",online=true,stationLevel=1,commissioned=false,selfShip=1,owned={["1"]=true,["2"]=true,["3"]=true,["4"]=true,["5"]=true},freighters={["3"]=true,["4"]=true},escorts={["2"]=true,["5"]=true}}
local s=assert(Rules.new(g,policy));local wallet=20000;local receipts={};local creditSales=0
local function apply(next,result)
    assert(next and Rules.valid(next,policy) and table.isfrozen(next),tostring(result))
    if result.receipt then assert(not receipts[result.receipt],"duplicate transition receipt");receipts[result.receipt]=true end
    assert(wallet>=result.debit and not next.credits);wallet+=result.credit-result.debit;s=next
    if result.code=="sold" then creditSales+=result.credit end
    return result
end
local function deny(a,b)assert(a==nil,tostring(b))end
local function proof(stage,index,id)return {owner=g.owner,delivery=id,route=policy.routeId,stage=stage,checkpoint=index,observed=true,online=true,repairConfirmed=true} end
local function produce()
 local cycle=s.cycle+1;return apply(Rules.produce(s,policy,g,wallet,cycle,{owner=g.owner,cycle=cycle,observed=true,online=true}))
end
local function manifest(i)return assert(s.carriers[i+1].manifest)end
local function depart(i,identity)local m=manifest(i);return apply(Rules.depart(s,policy,g,i,identity,m.id,proof("departure",0,m.id)))end
local function checkpoints(i,identity,kind,n)
 local id=manifest(i).id;for j=1,n do local result=apply(Rules.checkpoint(s,policy,g,i,identity,id,j,proof(kind,j,id)));assert(result.credit==0) end end
local function sell(i,identity)local id=manifest(i).id;local result=apply(Rules.sell(s,policy,g,i,identity,id,proof("sale",policy.outbound,id)));assert(result.credit==150);return id end
-- L1 fabrication charges exact cost once, no income. Offline/duplicate cycle denied.
local before=wallet;produce();assert(wallet==before-25 and #s.stock==1 and creditSales==0)
deny(Rules.produce(s,policy,g,wallet,s.cycle,{owner=g.owner,cycle=s.cycle,observed=true,online=true}));g.online=false;deny(Rules.produce(s,policy,g,wallet,s.cycle+1,{owner=g.owner,cycle=s.cycle+1,observed=true,online=true}));g.online=true
-- Explicit rental fixed included escorts; no pilot grant/customization or second slot.
deny(Rules.hirePilot(s,policy,g,wallet,1));deny(Rules.rentCarrier(s,policy,g,wallet,2));local rent=apply(Rules.rentCarrier(s,policy,g,wallet,1));assert(rent.debit==60 and s.carriers[2].kind=="rental" and not s.carriers[2].shipId)
local rental=s.carriers[2].rentalId;deny(Rules.hireEscort(s,policy,g,wallet,1,2));deny(Rules.upgradeEscort(s,policy,g,wallet,1,1,1));deny(Rules.upgradeDefense(s,policy,g,wallet,1,1));assert(not Rules.shipLocked(s,policy,2))
-- Manual and rental compete for one exact batch; cancellation returns identity once.
apply(Rules.reserve(s,policy,g,wallet,0,"manual"));local manualBatch=manifest(0).batch;deny(Rules.reserve(s,policy,g,wallet,1,rental))
local manualId=manifest(0).id;apply(Rules.cancel(s,policy,g,0,"manual",manualId));assert(s.stock[1]==manualBatch);deny(Rules.cancel(s,policy,g,0,"manual",manualId))
apply(Rules.reserve(s,policy,g,wallet,1,rental));assert(manifest(1).batch==manualBatch);local firstRentId=manifest(1).id;local preRefund=wallet
local refund=apply(Rules.cancel(s,policy,g,1,rental,firstRentId));assert(refund.credit==60 and wallet==preRefund+60 and s.stock[1]==manualBatch and s.carriers[2].kind=="empty");deny(Rules.cancel(s,policy,g,1,rental,firstRentId))
apply(Rules.rentCarrier(s,policy,g,wallet,1));rental=s.carriers[2].rentalId;assert(rental~="rent-1");apply(Rules.reserve(s,policy,g,wallet,1,rental));local id=manifest(1).id;deny(Rules.depart(s,policy,g,1,rental,firstRentId,proof("departure",0,firstRentId)))
depart(1,rental);deny(Rules.cancel(s,policy,g,1,rental,id));deny(Rules.sell(s,policy,g,1,rental,id,proof("sale",3,id)))
apply(Rules.suspend(s,policy,g,1,rental,id,proof("disabled",0,id)));deny(Rules.checkpoint(s,policy,g,1,rental,id,1,proof("outbound",1,id)));local over=proof("repaired",0,id);over.repairConfirmed=false;deny(Rules.resume(s,policy,g,1,rental,id,over));apply(Rules.resume(s,policy,g,1,rental,id,proof("repaired",0,id)))
assert(manifest(1).id==id and manifest(1).batch==manualBatch);checkpoints(1,rental,"outbound",3);assert(creditSales==0 and manifest(1).phase=="arrived");local paidRent=sell(1,rental);assert(s.carriers[2].kind=="empty" and creditSales==150);deny(Rules.sell(s,policy,g,1,rental,paidRent,proof("sale",3,paidRent)))
-- Upgrade factory and paid pilot. Assign actual owned nonactive hull only.
g.stationLevel=2;apply(Rules.upgradeFactory(s,policy,g,wallet,2));deny(Rules.upgradeFactory(s,policy,g,wallet,2));apply(Rules.hirePilot(s,policy,g,wallet,1));assert(s.carriers[2].kind=="pilot" and not s.carriers[2].shipId)
deny(Rules.assign(s,policy,g,1,1));deny(Rules.assign(s,policy,g,1,6));apply(Rules.assign(s,policy,g,1,4));assert(Rules.shipLocked(s,policy,4));deny(Rules.hirePilot(s,policy,g,wallet,1));deny(Rules.rentCarrier(s,policy,g,wallet,1))
apply(Rules.hireEscort(s,policy,g,wallet,1,2));assert(Rules.shipLocked(s,policy,2));deny(Rules.hireEscort(s,policy,g,wallet,1,2));apply(Rules.upgradeEscort(s,policy,g,wallet,1,1,1));deny(Rules.upgradeEscort(s,policy,g,wallet,1,1,1));apply(Rules.upgradeDefense(s,policy,g,wallet,1,1));assert(s.defenseByShip["4"]==1)
g.stationLevel=3;g.commissioned=true;apply(Rules.upgradeFactory(s,policy,g,wallet,3));apply(Rules.hirePilot(s,policy,g,wallet,2));deny(Rules.assign(s,policy,g,2,4));deny(Rules.assign(s,policy,g,2,2));apply(Rules.assign(s,policy,g,2,3));assert(Rules.shipLocked(s,policy,3))
-- Factory cap counts pre-departure reserved manifests. Same batch never goes to manual+owned.
produce();produce();assert(#s.stock==4);deny(Rules.produce(s,policy,g,wallet,s.cycle+1,{owner=g.owner,cycle=s.cycle+1,observed=true,online=true}));deny(Rules.reserve(s,policy,g,wallet,1,"owned-1"))
apply(Rules.setAuto(s,policy,g,1,true));local reserve=apply(Rules.reserve(s,policy,g,wallet,1,"owned-1"));assert(reserve.debit==25);local autoId=manifest(1).id;local autoBatch=manifest(1).batch
assert(#s.stock==3);deny(Rules.produce(s,policy,g,wallet,s.cycle+1,{owner=g.owner,cycle=s.cycle+1,observed=true,online=true}));local refund=apply(Rules.cancel(s,policy,g,1,"owned-1",autoId));assert(refund.credit==25 and #s.stock==4);deny(Rules.cancel(s,policy,g,1,"owned-1",autoId))
apply(Rules.reserve(s,policy,g,wallet,1,"owned-1"));autoId=manifest(1).id;autoBatch=manifest(1).batch;g.selfShip=4;deny(Rules.reserve(s,policy,g,wallet,0,"manual"));g.selfShip=1
apply(Rules.reserve(s,policy,g,wallet,0,"manual"));assert(manifest(0).batch~=autoBatch);deny(Rules.unassign(s,policy,g,1));deny(Rules.unassignEscort(s,policy,g,1,1));deny(Rules.upgradeDefense(s,policy,g,wallet,1,2));deny(Rules.hireEscort(s,policy,g,wallet,1,5))
depart(1,"owned-1");depart(0,"manual");g.online=false;deny(Rules.checkpoint(s,policy,g,1,"owned-1",autoId,1,proof("outbound",1,autoId)));g.online=true;assert(manifest(1).id==autoId and manifest(1).batch==autoBatch)
checkpoints(1,"owned-1","outbound",3);checkpoints(0,"manual","outbound",3);assert(creditSales==150);local autoPaid=sell(1,"owned-1");local manualPaid=sell(0,"manual");assert(creditSales==450 and manifest(1).phase=="returning" and not s.carriers[1].manifest)
deny(Rules.sell(s,policy,g,0,"manual",manualPaid,proof("sale",3,manualPaid)));deny(Rules.sell(s,policy,g,1,"owned-1",autoPaid,proof("sale",3,autoPaid)));deny(Rules.reserve(s,policy,g,wallet,1,"owned-1"));deny(Rules.unassign(s,policy,g,1))
checkpoints(1,"owned-1","returning",3);assert(not s.carriers[2].manifest and Rules.shipLocked(s,policy,4));apply(Rules.unassign(s,policy,g,1));assert(not Rules.shipLocked(s,policy,4) and not Rules.shipLocked(s,policy,2) and s.defenseByShip["4"]==1)
apply(Rules.assign(s,policy,g,1,4));assert(s.defenseByShip["4"]==1);deny(Rules.upgradeDefense(s,policy,g,wallet,1,1));apply(Rules.assignEscort(s,policy,g,1,1,2));assert(Rules.shipLocked(s,policy,2))
-- Simulated same-account CAS: two independent proposals from one stock revision
-- cannot both reserve or sell. A lost ACK replay returns the exact receipt and
-- post-transaction wallet, NOT a new payment. New lease fences old writer.
local seed=assert(Rules.new(g,policy));local db={owner="lease-A",rev=0,state=seed,wallet=20000}
local function commit(lease,expected,tx,next,result)
    if db.tx==tx then return db end
    if db.owner~=lease or db.rev~=expected or not Rules.valid(next,policy) or db.wallet<result.debit then return nil end
    db={owner=lease,rev=expected+1,state=next,wallet=db.wallet-result.debit+result.credit,tx=tx};return db
end
local next,result=Rules.produce(db.state,policy,g,db.wallet,1,{owner=g.owner,cycle=1,observed=true,online=true});assert(commit("lease-A",0,"produce-tx",next,result))
next,result=Rules.rentCarrier(db.state,policy,g,db.wallet,1);assert(commit("lease-A",1,"rent-tx",next,result));local rental=db.state.carriers[2].rentalId
local a,ar=Rules.reserve(db.state,policy,g,db.wallet,0,"manual");local b,br=Rules.reserve(db.state,policy,g,db.wallet,1,rental);assert(a and b and a.carriers[1].manifest.batch==b.carriers[2].manifest.batch)
assert(commit("lease-A",2,"reserve-rent",b,br));assert(not commit("lease-A",2,"stale-manual",a,ar));assert(not Rules.reserve(db.state,policy,g,db.wallet,0,"manual"))
local delivery=db.state.carriers[2].manifest.id;next,result=Rules.depart(db.state,policy,g,1,rental,delivery,proof("departure",0,delivery));assert(commit("lease-A",3,"depart",next,result))
for j=1,3 do next,result=Rules.checkpoint(db.state,policy,g,1,rental,delivery,j,proof("outbound",j,delivery));assert(commit("lease-A",db.rev,"route-"..j,next,result))end
local rev=db.rev;local priorWallet=db.wallet;next,result=Rules.sell(db.state,policy,g,1,rental,delivery,proof("sale",3,delivery));assert(commit("lease-A",rev,"sale-tx",next,result));assert(db.wallet==priorWallet+policy.salePrice)
assert(commit("lease-A",rev,"sale-tx",next,result).wallet==priorWallet+policy.salePrice);assert(not commit("lease-A",rev,"fresh-sale-tx",next,result));db.owner="lease-B";assert(not commit("lease-A",db.rev,"stale-owner",next,result));assert(not Rules.sell(db.state,policy,g,1,rental,delivery,proof("sale",3,delivery)))
assert(creditSales==450 and wallet>=0 and Rules.valid(s,policy));print("PASS tycoon pure: factory cost/cap, shared unique batches, rental one trip/refund/escorts locked, owned pilot+ship/escort locks, actual sale only, manual/auto no dual pay, return/reconnect, defense persistence, offline pause, CAS fork/lost ACK")

-- Schema 2 extends only manual shipment length; legacy state and rental unchanged.
do
local q=table.clone(g);q.stationLevel=3;q.commissioned=true;q.online=true;q.selfShip=1
local legacy=assert(Rules.new(q,policy))
local function prod(x)
 return assert(Rules.produce(x,policy,q,20000,x.cycle+1,{owner=q.owner,cycle=x.cycle+1,observed=true,online=true}))
end
legacy=prod(legacy);legacy=prod(legacy)
local held=assert(Rules.reserve(legacy,policy,q,20000,0,"manual"))
local migrated=assert(Rules.migrateBulk(held,policy))
assert(held.schema==1 and migrated.schema==2 and #migrated.carriers[1].manifest.batches==1)
assert(migrated.carriers[1].manifest.id==held.carriers[1].manifest.id and Rules.manualCount(migrated,policy)==1)
local x=assert(Rules.migrateBulk(legacy,policy));assert(Rules.manualCount(x,policy)==0)
assert(not Rules.reserve(x,policy,q,20000,0,"manual",3))
local limited=assert(Rules.reserve(x,policy,q,20000,0,"manual",7))
assert(Rules.manualCount(limited,policy)==1 and #limited.stock==1)
local bulk,rec=Rules.reserve(x,policy,q,20000,0,"manual",8)
assert(bulk and Rules.manualCount(bulk,policy)==2 and #bulk.stock==0 and rec.debit==0)
assert(not Rules.reserve(bulk,policy,q,20000,0,"manual",99))
assert(not Rules.produce(bulk,policy,q,20000,bulk.cycle+1,{owner=q.owner,cycle=bulk.cycle+1,observed=true,online=true}))
local m=bulk.carriers[1].manifest
local cancelled,res=Rules.cancel(bulk,policy,q,0,"manual",m.id)
assert(cancelled and #cancelled.stock==2 and res.credit==0 and cancelled.stock[1]==m.batches[1] and cancelled.stock[2]==m.batches[2])
assert(not Rules.cancel(cancelled,policy,q,0,"manual",m.id))
assert(not Rules.sell(bulk,policy,q,0,"manual",m.id,proof("sale",policy.outbound,m.id)))
bulk=assert(Rules.depart(bulk,policy,q,0,"manual",m.id,proof("departure",0,m.id)))
assert(not Rules.cancel(bulk,policy,q,0,"manual",m.id))
for i=1,policy.outbound do local n,r=Rules.checkpoint(bulk,policy,q,0,"manual",m.id,i,proof("outbound",i,m.id));assert(n and r.credit==0);bulk=n end
local sold,result=Rules.sell(bulk,policy,q,0,"manual",m.id,proof("sale",policy.outbound,m.id))
assert(sold and result.credit==300 and result.receipt==m.id..":sale" and Rules.manualCount(sold,policy)==0)
assert(not Rules.sell(sold,policy,q,0,"manual",m.id,proof("sale",policy.outbound,m.id)))
local corrupt=table.clone(bulk);corrupt.carriers=table.clone(bulk.carriers);corrupt.carriers[1]=table.clone(bulk.carriers[1]);corrupt.carriers[1].manifest=table.clone(bulk.carriers[1].manifest);corrupt.carriers[1].manifest.batches={m.batch,m.batch};assert(not Rules.valid(corrupt,policy))
-- Rental kept as same exact one-batch contract, and shares the same stock.
local rent=assert(Rules.rentCarrier(x,policy,q,20000,1))
local rentalId=rent.carriers[2].rentalId
rent=assert(Rules.reserve(rent,policy,q,20000,1,rentalId))
local mixed=assert(Rules.reserve(rent,policy,q,20000,0,"manual",40))
assert(Rules.manualCount(mixed,policy)==1 and mixed.carriers[2].manifest.batch~=mixed.carriers[1].manifest.batch and not mixed.carriers[2].manifest.batches)
print("PASS bulk v7: legacy single identity preserved, 4t capacity floor, shared stock, reserved capacity, no duplicate sale, rental isolated")
end
