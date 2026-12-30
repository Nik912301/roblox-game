local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local full=A.ships[3].price
local grant=full-A.scoutGrantDiscount
assert(full==2200 and grant==1430)
local function complete()
    local p=Profile.new()
    p.credits=grant
    p.sail=true
    p.completed["faction:spectrumAtlas"]=true
    p.completed["faction:spectrumDeepAtlas"]=true
    p.completed["faction:fieldAtlas"]=true
    p.completed["rare:rareBeacon"]=true
    for _,row in ipairs(A.archiveTrail) do p.completed[A.archiveKey(row)]=true end
    p.completed[A.fieldStart]=true
    for _,row in ipairs(A.fieldRoute) do p.completed[A.fieldKey(row)]=true end
    return p
end
local function dock(p)
    local w=World.new(p.system)
    return w,w:add(111,"Grant",p,"test")
end
do
    local p=Profile.new()
    p.credits=grant
    local w,s=dock(p)
    local price,missing=A.shipPrice(p,3)
    assert(price==full and #missing==5)
    w:command(s,"ship",3)
    w:command(s,"ship",grant)
    w:command(s,"ship",{ship=3,price=0})
    assert(not p.owned["3"] and p.credits==grant)
    p.credits=full
    w:command(s,"ship",3)
    assert(p.owned["3"] and p.ship==3 and p.credits==0)
end
for _,key in ipairs({"faction:spectrumAtlas","faction:spectrumDeepAtlas","archive:archiveLoom","archive:archiveEcho","faction:fieldAtlas",A.fieldStart,A.fieldKey(A.fieldRoute[3]),"rare:rareBeacon","sail"}) do
    local p=complete()
    if key=="sail" then p.sail=false else p.completed[key]=nil end
    p.completed["grant:scout"]=true -- an unknown fake receipt cannot create eligibility
    p=Profile.read(p)
    assert(A.shipPreview(p,3).price==full and #A.scoutGrantMissing(p)>0)
    local w,s=dock(p)
    w:command(s,"ship",3)
    assert(not p.owned["3"] and p.credits==grant,"incomplete grant: "..key)
end
do
    local p=Profile.read(complete())
    p.survey.coupon=true
    p.rep["Спектр"]=-2 -- earned milestones remain valid after reputation changes
    local w,s=dock(p)
    assert(A.shipPreview(p,3).price==grant and #A.scoutGrantMissing(p)==0)
    for _,id in ipairs({1,2,4,5}) do assert(A.shipPrice(p,id)==A.ships[id].price) end
    p.credits=grant-1
    w:command(s,"ship",3)
    assert(not p.owned["3"] and p.credits==grant-1)
    p.credits=grant
    w:command(s,"launch")
    w:command(s,"ship",3)
    assert(not p.owned["3"] and p.credits==grant)
    w:dock(s)
    w:command(s,"ship",3)
    assert(p.owned["3"] and p.ship==3 and p.credits==0 and p.survey.coupon)
    w:command(s,"ship",3)
    w:command(s,"ship",1)
    w:command(s,"ship",3)
    assert(p.ship==3 and p.credits==0 and A.shipPreview(p,3).grantMissing==nil)
    local saved=Profile.read(p)
    local other,pilot=dock(saved)
    other:command(pilot,"ship",1)
    other:command(pilot,"ship",3)
    assert(saved.credits==0 and saved.ship==3)
end
do
    local p=complete()
    p.version=1
    p.owned["3"]=true
    p.credits=1234
    local old=Profile.read(p)
    local w,s=dock(old)
    assert(A.shipPreview(old,3).owned and A.shipPreview(old,3).grantMissing==nil)
    w:command(s,"ship",3)
    assert(old.credits==1234 and old.ship==3,"old owner must receive no refund")
end
print("PASS science license: 2200 -> 1430 only with all earned receipts; old profiles, forged/incomplete/owned, preview, exact debit and no stacking/replay")
