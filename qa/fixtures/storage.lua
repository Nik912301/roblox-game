local ok,why=pcall(function()
local Http={n=0}
function Http:GenerateGUID() self.n+=1 return tostring(self.n) end
local db={}
local record
local lost,locked,readBlocked=false,false,false
function db:GetAsync()
    if readBlocked then return nil end
    return copy(record)
end
function db:UpdateAsync(_,fn)
    local value=fn(copy(record))
    if not value then return nil end
    value=fn(copy(record))
    if locked then return nil end
    record=copy(value)
    if lost then return nil end
    return copy(record)
end
local services={HttpService=Http,RunService={IsStudio=function() return false end},
    DataStoreService={GetDataStore=function() return db end}}
game.GetService=function(_,k) return services[k] end
game.GameId=1
game.JobId="local-fake-session"
local task={wait=function() end}
local function warn() end
local Storage=(function()
--STORAGE--
end)()
local player={UserId=3}
local p=Storage.load(player)
local Profile=modules.Profile
Storage.port(player,p,"cancel",1)
Storage.port(player,p,"job",2)
Profile.progress(p,"ore",6)
assert(Storage.save(player,p,false) and p.rev==1)
local stale=Profile.read(p)
lost=true
Storage.port(player,p,"job",2)
lost=false
assert(p.rev==2 and p.credits==155 and record.data.credits==155 and record.data.completed.ore,"ack "..p.rev.." cash "..p.credits.." record "..record.data.credits)
Storage.port(player,p,"job",2)
Storage.port(player,stale,"job",2)
assert(p.credits==155 and p.rev==2 and stale.credits==100 and not Storage.save(player,stale,false))
assert(record.data.rev==2)
Storage.port(player,p,"job",3)
Profile.progress(p,"scan",1)
locked=true
Storage.port(player,p,"job",3)
locked=false
assert(p.credits==155 and record.data.credits==155 and p.job==3)
Storage.port(player,p,"job",3)
assert(p.credits==220 and Storage.save(player,p,true))
local again=Storage.load(player)
Storage.port(player,again,"job",3)
assert(again.credits==220 and again.job==0 and again.completed.scan)
again.sail=true
again.system="nacre"
again.chapter2.done={C01=true,C03=true,C04=true}
again.chapter2.silkSold=2
again.system="thalas"
Profile.loadCargo(again,"silk",1,27)
again.system="nacre"
assert(Storage.save(player,again,false))
local silkQuote=modules.Atlas.saleArgument(again,3,os.time())
local staleQuote=silkQuote+4
assert(Storage.port(player,again,"sellGoods",staleQuote,"dock",Vector3.zero):find("Цена изменилась"))
assert(again.credits==220 and again.silk==1 and not again.chapter2.done.C05)
locked=true
Storage.port(player,again,"sellGoods",silkQuote,"dock",Vector3.zero)
assert(again.credits==220 and again.silk==1 and not again.chapter2.done.C05)
locked=false lost=true
Storage.port(player,again,"sellGoods",silkQuote,"dock",Vector3.zero)
lost=false
assert(again.chapter2.done.C05 and again.credits==267 and again.silk==0)
Storage.port(player,again,"sellGoods",silkQuote,"dock",Vector3.zero)
local lab=modules.Atlas.byId.lab.pos
Storage.port(player,again,"ward",61,"space",lab)
Storage.port(player,again,"ward",62,"space",lab)
assert(again.credits==267 and again.chapter2.choice=="artel" and again.rep["Дозор"]==1)
assert(Storage.save(player,again,true))
again=Storage.load(player)
assert(again.chapter2.choice=="artel" and again.chapter2.done.C06 and again.credits==267)
print("PASS packed market quote C05, stale quote, rejection, readback, duplicate C06 choice and rejoin")
local salvage=modules.Atlas.byId.beltOuter.pos
assert(again.system=="nacre")
locked=true
Storage.port(player,again,"find",2,"space",salvage)
assert(again.credits==267 and not again.survey.found.beltOuter)
locked=false lost=true
Storage.port(player,again,"find",2,"space",salvage)
lost=false
assert(again.credits==287 and again.survey.found.beltOuter)
assert(Storage.save(player,again,true))
again=Storage.load(player)
Storage.port(player,again,"find",2,"space",salvage)
assert(again.credits==287 and again.survey.found.beltOuter)
print("PASS salvage save rejection, lost reply and replay after rejoin")
do
    local A=modules.Atlas
    assert(#A.factionContracts==8)
    local test=Profile.new()
    local board=A.factionContracts
    assert(A.factionState(test,board[1])=="rep" and A.factionProgress(test,board[1])==0)
    test.rep["Артель"]=1
    assert(A.factionState(test,board[1])=="goal")
    Profile.loadCargo(test,"cells",3,30)
    assert(A.factionProgress(test,board[1])==2 and A.factionState(test,board[1])=="port")
    test.system="thalas"
    Profile.loadCargo(test,"cells",2,49)
    assert(A.factionState(test,board[1])=="ready")
    Profile.factionClaim(test,1)
    assert(test.credits==190 and test.cells==3 and #test.lots.cells==2 and test.lots.cells[1].count==1 and test.lots.cells[2].count==2)
    assert(test.rep["Артель"]==3 and test.completed[A.factionKey(board[1])])
    Profile.factionClaim(test,1)
    assert(test.credits==190 and test.cells==3)
    local scene=modules.World.new("nacre")
    local s=scene:add(76,"FactionQA",test,"test")
    scene:command(s,"launch")
    scene:command(s,"faction",2)
    assert(not test.completed[A.factionKey(board[2])])
    -- Storage receipt: no unlock/consumption/credit on blocked writes, one
    -- complete commit after an ambiguous acknowledgement and reconnect.
    again.rep["Артель"]=1
    again.system="nacre"
    Profile.loadCargo(again,"cells",3,30)
    again.system="thalas"
    local cash=again.credits
    assert(Storage.save(player,again,false))
    Storage.port(player,again,"faction",1,"space",Vector3.zero)
    assert(again.credits==cash and again.cells==3)
    locked=true
    Storage.port(player,again,"faction",1,"dock",Vector3.zero)
    locked=false
    assert(again.credits==cash and again.cells==3 and not again.completed[A.factionKey(board[1])])
    lost=true
    Storage.port(player,again,"faction",1,"dock",Vector3.zero)
    lost=false
    assert(again.credits==cash+90 and again.cells==1 and again.completed[A.factionKey(board[1])])
    assert(Storage.save(player,again,true))
    again=Storage.load(player)
    Storage.port(player,again,"faction",1,"dock",Vector3.zero)
    assert(again.credits==cash+90 and again.cells==1)
    again.system="nacre"
    again.rep["Спектр"],again.rep["Дозор"]=1,1
    again.visits.ice,again.visits.gas=true,true
    again.completed["rare:rareRescue"]=true
    Storage.port(player,again,"faction",2,"dock",Vector3.zero)
    Storage.port(player,again,"faction",3,"dock",Vector3.zero)
    assert(again.credits==cash+150 and again.rep["Спектр"]==3 and again.rep["Дозор"]==3)
    again.system="thalas"
    again.rep["Пепел"]=-3
    again.completed["rare:rareCourier"]=true
    Storage.port(player,again,"faction",4,"dock",Vector3.zero)
    assert(again.credits==cash+150 and not again.completed[A.factionKey(board[4])])
    again.rep["Пепел"]=-2
    Storage.port(player,again,"faction",4,"dock",Vector3.zero)
    assert(again.credits==cash+185 and again.rep["Пепел"]==0 and again.rep["Дозор"]==1)
    assert(Storage.save(player,again,true))
    again=Storage.load(player)
    for i=1,4 do
        assert(again.completed[A.factionKey(board[i])])
        Storage.port(player,again,"faction",i,"dock",Vector3.zero)
    end
    assert(again.credits==cash+185 and again.cells==1)
    print("PASS 4 faction commissions, reputation gates, cargo provenance, wrong port, conflict, failed write, rejoin and replay")
    local fresh=Profile.new()
    fresh.rep["Артель"]=100
    assert(A.factionState(fresh,board[5])=="prereq" and A.factionState(fresh,board[7])=="prereq")
    again.ship,again.owned["4"]=4,true
    again.rep["Артель"]=8
    again.system="nacre"
    Profile.loadCargo(again,"silk",3,44) -- Not eligible freight.
    again.system="thalas"
    Profile.loadCargo(again,"silk",10,26)
    assert(A.factionProgress(again,board[5])==10)
    Profile.loadCargo(again,"silk",9,29)
    assert(A.factionProgress(again,board[5])==16 and A.factionState(again,board[5])=="port")
    again.system="rune"
    assert(A.factionState(again,board[5])=="ready")
    local before=again.credits
    assert(Storage.save(player,again,false))
    locked=true Storage.port(player,again,"faction",5,"dock",Vector3.zero) locked=false
    assert(again.credits==before and again.silk==22 and not again.completed[A.factionKey(board[5])])
    lost=true
    local paid=Storage.port(player,again,"faction",5,"dock",Vector3.zero)
    lost=false
    assert(string.find(paid,"246 кр.",1,true)) -- 680 - (10*26+6*29)
    assert(again.credits==before+680 and again.silk==6 and again.rep["Артель"]==10)
    assert(#again.lots.silk==2 and again.lots.silk[1].origin=="nacre" and again.lots.silk[1].count==3 and again.lots.silk[2].origin=="thalas" and again.lots.silk[2].count==3)
    again.visits.garden,again.visits.jade,again.visits.amber=true,true,true
    assert(A.factionProgress(again,board[6])==3 and A.factionState(again,board[6])=="goal")
    again.visits.echo=true
    Storage.port(player,again,"faction",6,"dock",Vector3.zero)
    assert(again.credits==before+770 and again.rep["Спектр"]==5 and again.completed[A.factionKey(board[6])])
    again.rep["Дозор"]=3
    Storage.port(player,again,"faction",7,"dock",Vector3.zero)
    assert(not again.completed[A.factionKey(board[7])] and again.rep["Дозор"]==3,"No trophy for just visiting or initiating the boss")
    again.completed["boss:runeDen"]=true
    assert(Storage.save(player,again,true))
    again=Storage.load(player)
    assert(again.completed["boss:runeDen"] and not again.completed[A.factionKey(board[7])])
    local stale=Profile.read(again)
    locked=true Storage.port(player,again,"faction",7,"dock",Vector3.zero) locked=false
    assert(again.rep["Дозор"]==3 and not again.completed[A.factionKey(board[7])])
    lost=true Storage.port(player,again,"faction",7,"dock",Vector3.zero) lost=false
    assert(again.rep["Дозор"]==5 and again.credits==before+770 and again.completed[A.factionKey(board[7])])
    Storage.port(player,stale,"faction",7,"dock",Vector3.zero)
    assert(stale.rep["Дозор"]==3 and not stale.completed[A.factionKey(board[7])])
    assert(Storage.save(player,again,true))
    again=Storage.load(player)
    for i=5,7 do
        assert(again.completed[A.factionKey(board[i])])
        Storage.port(player,again,"faction",i,"dock",Vector3.zero)
    end
    assert(again.credits==before+770 and again.silk==6 and again.rep["Дозор"]==5)
    print("PASS 3 advanced contracts: actual freight lot basis, distant atlas, verified boss, zero-credit trophy, retry and stale replay")
end
do
    local A=modules.Atlas
    assert(#A.archiveTrail==3)
    local p=Profile.new()
    p.seen.lab,p.seen.jade=true,true
    local initial=p.credits
    for i,row in ipairs(A.archiveTrail) do
        local sys=A.systems[row.system]
        assert(A.protected(sys,row.pos) and A.near(row.pos,sys)==nil and A.archiveNext(p)==row)
        -- The whole interaction volume is outside the original anchor radius.
        assert((row.pos-sys.byId[row.anchor].pos).Magnitude>row.radius+sys.byId[row.anchor].radius)
        p.system=row.system
        local w=modules.World.new(row.system)
        local s=w:add(250+i,"ArchiveQA",p,"test")
        w:command(s,"archiveRoute")
        assert(s.mode=="space" and s.nav==row.id)
        w:command(s,"archive",i)
        assert(not p.completed[A.archiveKey(row)])
        -- F at the original landmark remains its original interaction.
        s.nav,s.pos,s.vel=nil,sys.byId[row.anchor].pos,Vector3.zero
        local silk=p.silk
        w:command(s,"use")
        assert(not s.archiveScan and not p.completed[A.archiveKey(row)])
        if row.anchor=="garden" then assert(p.silk==silk+1) end
        s.nav,s.pos,s.vel=nil,row.pos,Vector3.zero
        w:command(s,"use")
        assert(s.archiveScan and s.archiveScan.index==i)
        s.pos+=Vector3.new(0,row.radius+20,0)
        w:step(1/30)
        assert(not s.archiveScan and not p.completed[A.archiveKey(row)])
        s.nav,s.pos,s.vel=nil,row.pos,Vector3.zero
        w:command(s,"use")
        w.time+=row.seconds+.05
        w:command(s,"use")
        assert(p.completed[A.archiveKey(row)] and not s.archiveScan)
        w:command(s,"use")
        assert(p.credits==initial+({5,15,30})[i])
        p=Profile.read(p)
    end
    assert(not A.archiveNext(p) and p.credits==initial+30)
    -- Old or out-of-order saves cannot skip the preceding clue.
    local old=Profile.new()
    old.completed[A.archiveKey(A.archiveTrail[3])]=true
    assert(A.archiveNext(Profile.read(old))==A.archiveTrail[1])
    local cash=again.credits
    again.system="rune"
    Storage.port(player,again,"archive",3,"space",A.archiveTrail[3].pos)
    assert(again.credits==cash and not again.completed[A.archiveKey(A.archiveTrail[3])])
    again.system="nacre"
    locked=true
    Storage.port(player,again,"archive",1,"space",A.archiveTrail[1].pos)
    locked=false
    assert(again.credits==cash and not again.completed[A.archiveKey(A.archiveTrail[1])])
    lost=true
    Storage.port(player,again,"archive",1,"space",A.archiveTrail[1].pos)
    lost=false
    assert(again.credits==cash+5 and again.completed[A.archiveKey(A.archiveTrail[1])])
    assert(Storage.save(player,again,true))
    again=Storage.load(player)
    Storage.port(player,again,"archive",1,"space",A.archiveTrail[1].pos)
    assert(again.credits==cash+5 and A.archiveNext(again)==A.archiveTrail[2])
    print("PASS linked 3-system archive trail, protected sites, scan interruption, forged claim, old save, failed write and replay")
end
-- Field route uses the durable existing faction claim, including ambiguous ack.
do
    local A=modules.Atlas
    local row=A.fieldContract
    again.system="rune"
    again.rep[row.faction]=3
    for _,step in ipairs(A.archiveTrail) do again.completed[A.archiveKey(step)]=true end
    again.completed[A.fieldStart]=true
    for _,step in ipairs(A.fieldRoute) do again.completed[A.fieldKey(step)]=true end
    assert(A.factionState(again,row)=="ready")
    local cash=again.credits
    assert(Storage.save(player,again,true))
    again=Storage.load(player)
    assert(A.fieldProgress(again)==3 and A.factionState(again,row)=="ready")
    local stale=Profile.read(again)
    locked=true Storage.port(player,again,"faction",8,"dock",Vector3.zero) locked=false
    assert(again.credits==cash and not again.completed[A.factionKey(row)])
    lost=true Storage.port(player,again,"faction",8,"dock",Vector3.zero) lost=false
    assert(again.credits==cash+80 and again.rep[row.faction]==5 and again.completed[A.factionKey(row)])
    Storage.port(player,stale,"faction",8,"dock",Vector3.zero)
    assert(stale.credits==cash and not stale.completed[A.factionKey(row)])
    assert(Storage.save(player,again,true))
    again=Storage.load(player)
    Storage.port(player,again,"faction",8,"dock",Vector3.zero)
    assert(again.credits==cash+80 and A.factionState(again,row)=="done")
    print("PASS field atlas durable faction receipt, rejected write, lost acknowledgement and stale replay")
end
-- Different Player objects may represent the same user during fast rejoin.
-- This must be fenced even within one Roblox server JobId.
do
    local newcomer={UserId=player.UserId}
    local cash,oldOwner,rev=again.credits,record.owner,record.data.rev
    assert(not Storage.load(newcomer),"same-server overlapping load accepted")
    assert(record.owner==oldOwner and record.data.rev==rev)
    again.credits+=7
    assert(Storage.save(player,again,true))
    lost=true
    local fresh=Storage.load(newcomer)
    lost=false
    assert(fresh and fresh.credits==cash+7,"lost load acknowledgement not recovered")
    local freshOwner=record.owner
    assert(freshOwner~=oldOwner and freshOwner~="","rejoin owner token did not rotate")
    -- An expired lease can be claimed, but an older in-memory pilot cannot
    -- now release or overwrite it, even with an unchanged profile revision.
    record.expires=os.time()-1
    local third={UserId=player.UserId}
    local newest=Storage.load(third)
    assert(newest and newest.rev==fresh.rev and newest.credits==fresh.credits)
    local owner=record.owner
    assert(owner~=freshOwner)
    fresh.credits+=99
    assert(not Storage.save(newcomer,fresh,true),"stale owner released new lease")
    assert(record.owner==owner and record.data.credits==newest.credits)
    newest.credits+=8
    assert(Storage.save(third,newest,false) and record.data.credits==newest.credits)
    record.owner="different session"
    assert(not Storage.save(third,newest,false))
end
print("PASS same-server rejoin fenced, expired takeover, stale release rejected, lost load acknowledgement recovered")
print("PASS simulated UpdateAsync replay, failed writes, stale revision, session, readback and rejoin")
-- Autosave can commit with both the acknowledgement and immediate lookup
-- unavailable. A later real leave must preserve progress after that snapshot,
-- use the original receipt to recover its revision and release the lease.
do
    record=nil
    local leaving={UserId=12}
    local p=Storage.load(leaving)
    local w=modules.World.new(p.system)
    local s=w:add(12,"ShutdownQA",p,"test")
    s.hp=55
    Profile.remember(s)
    lost,readBlocked=true,true
    assert(not Storage.save(leaving,p,false))
    assert(p.rev==0 and record.data.rev==1 and record.data.wear["1"].hp==23)
    lost,readBlocked=false,false
    s.hp=40
    p.credits+=15
    Profile.remember(s) -- exact step in Main.leave before Storage.save release
    assert(Storage.save(leaving,p,true),"final save after ambiguous autosave rejected")
    assert(record.owner=="" and record.data.rev==2 and record.data.wear["1"].hp==38 and record.data.credits==115)
    local fresh=Storage.load({UserId=12})
    assert(fresh and fresh.rev==2 and fresh.credits==115 and fresh.wear["1"].hp==38)
end
print("PASS final disconnect write after real autosave commit plus double acknowledgement/read loss, latest hull damage and credits recovered")
do
    record=nil
    local isolated={UserId=13}
    local p=Storage.load(isolated)
    lost,readBlocked=true,true
    assert(not Storage.save(isolated,p,false))
    local receipt,owner=record.receipt,record.owner
    p.credits+=45
    assert(not Storage.save(isolated,p,true),"unconfirmed pending receipt must fail safely")
    assert(record.receipt==receipt and record.owner==owner and record.data.rev==1 and record.data.credits==100 and p.rev==0)
    lost,readBlocked=false,false
    record.expires=os.time()-1
    local other={UserId=13}
    local takeover=Storage.load(other)
    assert(takeover and takeover.rev==1 and takeover.credits==100)
    assert(not Storage.save(isolated,p,true))
    assert(Storage.save(other,takeover,true))
end
print("PASS unresolved acknowledgement rejects unsafe release and revision advance; expiry permits clean takeover")
do
    record=nil
    local pilot={UserId=14}
    local p=Storage.load(pilot)
    Storage.port(pilot,p,"cancel",1)
    Storage.port(pilot,p,"job",2)
    Profile.progress(p,"ore",6)
    lost,readBlocked=true,true
    assert(not Storage.save(pilot,p,false))
    lost,readBlocked=false,false
    Storage.port(pilot,p,"job",2)
    Storage.port(pilot,p,"job",2)
    assert(p.credits==155 and p.rev==2 and record.data.credits==155 and record.data.completed.ore)
    assert(Storage.save(pilot,p,true))
    local fresh=Storage.load({UserId=14})
    assert(fresh and fresh.credits==155 and fresh.completed.ore)
end
print("PASS pending autosave reconciles before durable quest claim; reward remains one-time")
-- A durable job transaction is written but both acknowledgement and lookup
-- disappear. The caller exits before another successful port action.
do
    record=nil
    local pilot={UserId=15}
    local p=Storage.load(pilot)
    Storage.port(pilot,p,"cancel",1)
    Storage.port(pilot,p,"job",2)
    Profile.progress(p,"ore",6)
    lost,readBlocked=true,true
    Storage.port(pilot,p,"job",2)
    assert(record.data.rev==1 and record.data.completed.ore and record.data.credits==155)
    assert(p.rev==0 and p.credits==100 and not p.completed.ore)
    lost,readBlocked=false,false
    p.credits+=15
    local w=modules.World.new(p.system)
    local s=w:add(15,"ClaimQA",p,"test")
    s.hp=40
    Profile.remember(s)
    assert(Storage.save(pilot,p,true),"final save after ambiguous durable claim rejected")
    assert(record.owner=="" and record.data.completed.ore and record.data.credits==170 and record.data.wear["1"].hp==38)
    local again=Storage.load({UserId=15})
    assert(again and again.rev==2 and again.credits==170 and again.completed.ore and again.wear["1"].hp==38)
end
print("PASS ambiguous durable claim: confirmed receipt merged once, later credits and damage survive final disconnect")
do
    record=nil
    local pilot={UserId=16}
    local p=Storage.load(pilot)
    Storage.port(pilot,p,"cancel",1)
    Storage.port(pilot,p,"job",2)
    Profile.progress(p,"ore",6)
    lost,readBlocked=true,true
    Storage.port(pilot,p,"job",2)
    assert(Storage.claimPending(pilot))
    assert(not Storage.resolveClaim(pilot,p))
    local credits=p.credits
    Storage.port(pilot,p,"buy",1)
    assert(p.credits==credits,"unconfirmed claim permitted a port purchase")
    lost,readBlocked=false,false
    assert(Storage.save(pilot,p,false))
    assert(not Storage.claimPending(pilot) and p.credits==155 and p.rev==2)
    Storage.port(pilot,p,"job",2)
    assert(p.credits==155)
    assert(Storage.save(pilot,p,true))
    local again=Storage.load({UserId=16})
    assert(again and again.credits==155 and again.completed.ore)
end
print("PASS ambiguous claim blocks new port action; autosave recovery, replay, rejoin pays once")
do
    record=nil
    local pilot={UserId=17}
    local p=Storage.load(pilot)
    Storage.port(pilot,p,"cancel",1)
    Storage.port(pilot,p,"job",2)
    Profile.progress(p,"ore",6)
    lost,readBlocked=true,true
    Storage.port(pilot,p,"job",2)
    lost,readBlocked=false,false
    local receipt=record.receipt
    record.owner="foreign-lease"
    assert(not Storage.save(pilot,p,true) and p.rev==0 and p.credits==100 and not p.completed.ore)
    assert(record.owner=="foreign-lease" and record.receipt==receipt and record.data.credits==155)
end
print("PASS foreign owner with same revision and receipt rejected")
do
    record=nil
    local pilot={UserId=18}
    local p=Storage.load(pilot)
    p.seen.lab=true
    p.rep["Артель"]=1
    Profile.loadCargo(p,"cells",3,30)
    p.system="thalas"
    lost,readBlocked=true,true
    Storage.port(pilot,p,"faction",1,"dock",Vector3.zero)
    lost,readBlocked=false,false
    assert(record.data.credits==190 and record.data.cells==1)
    -- Concurrent external mutation of the claimed cargo is intentionally
    -- unsupported: neither cloud inventory nor local credits may be overwritten.
    Profile.loadCargo(p,"cells",1,49)
    assert(not Storage.save(pilot,p,true))
    assert(p.rev==0 and p.credits==100 and p.cells==4 and not p.completed["faction:artelSupply"])
    assert(record.data.credits==190 and record.data.cells==1 and record.data.completed["faction:artelSupply"])
    record.expires=os.time()-1
    local again=Storage.load({UserId=18})
    assert(again and again.credits==190 and again.cells==1 and again.completed["faction:artelSupply"])
end
print("PASS conflicting cargo mutation fails atomically; expired lease rejoin retains committed reward")
for _,conflict in ipairs({"revision","completion"}) do
    record=nil
    local pilot={UserId=19}
    local p=Storage.load(pilot)
    Storage.port(pilot,p,"cancel",1)
    Storage.port(pilot,p,"job",2)
    Profile.progress(p,"ore",6)
    lost,readBlocked=true,true
    Storage.port(pilot,p,"job",2)
    lost,readBlocked=false,false
    if conflict=="revision" then record.data.rev+=1
    else p.completed.ore=true end
    local expected=record.data.rev
    assert(not Storage.save(pilot,p,true) and p.rev==0 and p.credits==100)
    assert(record.data.rev==expected and record.data.credits==155 and record.data.completed.ore)
end
print("PASS mismatched revision and overlapping completion flag both fail closed")



end)
if not ok then print("FAIL STORAGE "..tostring(why)) end
