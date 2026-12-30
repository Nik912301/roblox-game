local ok,why=pcall(function()
local Http={n=0}
function Http:GenerateGUID() self.n+=1 return tostring(self.n) end
local db={}
local record
local lost,locked=false,false
function db:GetAsync() return copy(record) end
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
locked=true
Storage.port(player,again,"sellGoods",3,"dock",Vector3.zero)
assert(again.credits==220 and again.silk==1 and not again.chapter2.done.C05)
locked=false lost=true
Storage.port(player,again,"sellGoods",3,"dock",Vector3.zero)
lost=false
assert(again.chapter2.done.C05 and again.credits==267 and again.silk==0)
Storage.port(player,again,"sellGoods",3,"dock",Vector3.zero)
local lab=modules.Atlas.byId.lab.pos
Storage.port(player,again,"ward",61,"space",lab)
Storage.port(player,again,"ward",62,"space",lab)
assert(again.credits==267 and again.chapter2.choice=="artel" and again.rep["Дозор"]==1)
assert(Storage.save(player,again,true))
again=Storage.load(player)
assert(again.chapter2.choice=="artel" and again.chapter2.done.C06 and again.credits==267)
print("PASS chapter sale, rejection, readback, duplicate C06 choice and rejoin")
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
    assert(#A.factionContracts==4)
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
    for i,row in ipairs(board) do
        assert(again.completed[A.factionKey(row)])
        Storage.port(player,again,"faction",i,"dock",Vector3.zero)
    end
    assert(again.credits==cash+185 and again.cells==1)
    print("PASS 4 faction commissions, reputation gates, cargo provenance, wrong port, conflict, failed write, rejoin and replay")
end
record.owner="different session"
assert(not Storage.save(player,again,false))
print("PASS simulated UpdateAsync replay, failed writes, stale revision, session, readback and rejoin")
end)
if not ok then print("FAIL STORAGE "..tostring(why)) end
