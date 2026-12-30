local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local Chapter=require(game.ReplicatedStorage.Perigee.Chapter)
local function complete(choice)
    local p=Profile.new()
    p.job,p.jobId=1,"hunt" -- existing contract must survive postal journey
    p.sail=true
    for _,r in ipairs(Chapter.list) do p.chapter2.done[r.id]=true end
    p.chapter2.choice=choice or "watch"
    return Profile.read(p)
end
local function act(p,code)
    local row=Chapter.post[math.floor(code/10)]
    local site=A.systems[row.system].byId[row.site]
    p.system=row.system
    return Chapter.deliver(p,row.site=="port" and "dock" or "space",site.pos,code)
end
local invalid=Profile.new()
invalid.sail=true
invalid.chapter2.done.C10=true
invalid.postal={step=5,mode="sealed",branch="relay"}
invalid=Profile.read(invalid)
assert(not Chapter.delivery(invalid) and invalid.postal.step==0)
act(invalid,12)
assert(invalid.credits==100 and invalid.postal.step==0)
local cases=0
for _,choice in ipairs({"artel","watch"}) do
    for _,rep in ipairs({0,8}) do
        for _,shipping in ipairs({21,22}) do
            for _,deal in ipairs({51,52}) do
                local p=complete(choice)
                local own=shipping==21
                p.rep["Артель"]=rep
                local cost,income=Chapter.invoice(p)
                assert(cost==(rep==0 and 60 or 58) and income==80)
                local start=own and cost or 0
                p.credits=start
                if not own then p.ore=A.stats(p).hold end
                Chapter.deliver(p,"space",Vector3.zero,12)
                Chapter.deliver(p,"dock",A.byId.lab.pos,12)
                act(p,30) act(p,11) act(p,13)
                assert(p.postal.step==0 and p.credits==start)
                act(p,12)
                if not own then act(p,21) assert(p.postal.step==1) end
                act(p,shipping)
                p=Profile.read(p)
                assert(p.postal.step==2 and A.reserved(p)==(own and 2 or 0) and p.credits==5)
                act(p,21) act(p,22)
                p.system="thalas"
                Profile.port(p,"sellGoods",2)
                assert(p.postal.step==2 and p.credits==5 and p.cells==0)
                act(p,30) act(p,30)
                assert(p.postal.step==3 and A.reserved(p)==0 and p.credits==(own and 95 or 15))
                act(p,42)
                assert(p.postal.step==3)
                act(p,41) act(p,41)
                act(p,deal) act(p,103-deal)
                p=Profile.read(p)
                assert(p.postal.branch==(deal==51 and "mailbox" or "relay"))
                act(p,60)
                p=Profile.read(p)
                for _,repeatCode in ipairs({12,shipping,30,41,51,52,60}) do act(p,repeatCode) end
                assert(p.postal.step==6 and not Chapter.delivery(p) and p.chapter2.choice==choice)
                assert(Chapter.postStop(p).site==(deal==51 and "port" or "echo"))
                assert(p.credits-start==45+(own and income-cost or 0))
                assert(p.rep["Артель"]==rep and p.progress==0 and p.jobId=="hunt")
                cases+=1
            end
        end
    end
end
print("PASS "..cases.." combinations C06 x discount x shipment x treaty, 45 once; own +65/+67, sealed +45, C10 guard, invalid action, replay D1-D6, reload")
local saved=complete()
saved.credits=700
saved.ore=9
saved.owned["2"]=true
act(saved,12) act(saved,21)
assert(A.cargo(saved)==11)
Profile.port(saved,"fill",2)
assert(saved.cells==1 and A.cargo(saved)==12)
Profile.port(saved,"ship",2)
assert(saved.ship==1)
local w=World.new("thalas")
saved.system="thalas"
local s=w:add(82,"Courier",saved,"offline")
w:command(s,"launch")
local garden=w.system.byId.garden
s.pos=garden.pos+Vector3.new(0,garden.stop,0)
w:command(s,"use")
assert(saved.silk==0 and A.cargo(saved)==12)
local jade=w.system.byId.jade
s.pos=jade.pos+Vector3.new(0,jade.solid+8,0)
s.vel=Vector3.new(0,-180,0)
w:step(1/30)
assert(s.mode=="down" and s.hp==0,"planet impact")
local balance=saved.credits
for _=1,122 do w:step(1/30) end
assert(s.mode=="dock" and s.hp==math.ceil(s.stats.hp*.25) and s.shield==s.stats.shield and s.armor==0)
assert(A.cargo(saved)==12 and saved.ore==9 and saved.cells==1 and saved.credits==balance and A.reserved(saved)==2)
w:command(s,"postal",30) w:command(s,"postal",30)
assert(saved.credits==balance+90 and A.cargo(saved)==10 and saved.cells==1)
print("PASS reserve: fill, collection and smaller ship blocked; simulated Jade impact, dock recovery 4s, cargo preserved, D3 paid once")

-- Exercise the real Storage module with a synchronous in-memory store only.
local record={data=complete()}
local reject,drop,serial=false,false,0
local memory={}
function memory:UpdateAsync(_,transform)
    if reject then return nil end
    local nextValue=transform(copy(record))
    if not nextValue then return nil end
    record=copy(nextValue)
    if not drop then return nextValue end
end
function memory:GetAsync() return copy(record) end
local mock={GameId=1,JobId="local",ReplicatedStorage=game.ReplicatedStorage}
function mock:GetService(key)
    if key=="RunService" then return {IsStudio=function() return false end} end
    if key=="HttpService" then return {GenerateGUID=function() serial+=1 return tostring(serial) end} end
    assert(key=="DataStoreService")
    return {GetDataStore=function() return memory end}
end
local storage=(function(game)
--MOCK-STORAGE--
end)(mock)
local player={UserId=1}
local p=storage.load(player)
local function submit(profile,code)
    local row=Chapter.post[math.floor(code/10)]
    profile.system=row.system
    storage.port(player,profile,"postal",code,row.site=="port" and "dock" or "space",A.systems[row.system].byId[row.site].pos)
end
reject=true submit(p,12)
assert(p.postal.step==0 and p.credits==100)
reject=false
drop=true submit(p,12) drop=false
assert(p.credits==105 and p.postal.step==1 and p.rev==1)
local stale=Profile.read(p)
submit(p,21) submit(stale,22)
assert(stale.postal.step==1 and record.data.credits==45 and record.data.postal.mode=="own")
assert(storage.save(player,p,true))
p=storage.load(player)
assert(A.reserved(p)==2 and p.credits==45)
for _,code in ipairs({30,41,52,60}) do
    drop=true submit(p,code) drop=false
    local rev=p.rev
    submit(p,code)
    assert(p.rev==rev and p.credits==record.data.credits)
end
assert(record.data.credits==165 and record.data.postal.step==6 and record.data.postal.branch=="relay")
print("PASS Storage mock: rejected write, lost replies, receipt lookup, stale revision, D2 exit, resume D3, +65 incl. margin")
