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
record.owner="different session"
assert(not Storage.save(player,again,false))
print("PASS simulated UpdateAsync replay, failed writes, stale revision, session, readback and rejoin")
end)
if not ok then print("FAIL STORAGE "..tostring(why)) end
