local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Chapter=require(game.ReplicatedStorage.Perigee.Chapter)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local Http=game:GetService("HttpService")
local function reload(p)
    return Profile.read(Http:JSONDecode(Http:JSONEncode(p)))
end
local function fresh()
    local p=Profile.new()
    p.job,p.jobId=1,"hunt" -- existing contract must survive the story
    p.system,p.sail,p.credits,p.chapter2="rune",true,435,nil
    p.rep["Артель"]=-5
    p=reload(p)
    assert(p.seen.lab and p.seen.jade and p.seen.echo and p.system=="rune")
    return p
end
local function run()
    local p=Profile.new()
    Chapter.perform(p,"dock",Vector3.zero,10)
    assert(not p.chapter2.done.C01)
    p=fresh()
    Chapter.perform(p,"space",Vector3.zero,10)
    Chapter.perform(p,"dock",Vector3.zero,90)
    assert(p.chapter2.rev==0)
    local seen,ends={},{}
    local count=0
    local function walk(q)
        local key=q.chapter2.choice or "-"
        for _,r in ipairs(Chapter.list) do if q.chapter2.done[r.id] then key..=r.id end end
        if seen[key] then return end
        seen[key]=true
        count+=1
        local options=0
        for i,r in ipairs(Chapter.list) do
            if not Chapter.active(q,r) then continue end
            for pick=1,(i==6 and 2 or 1) do
                local u=Profile.read(q)
                u.system=r.system
                local mode=r.site=="port" and "dock" or "space"
                local pos=A.systems[r.system].byId[r.site].pos
                local function act(x) Chapter.perform(u,mode,pos,i*10+x) end
                if i==4 then act(3) act(1) act(1) assert(not u.chapter2.done.C04) act(2)
                elseif i==8 then act(2) act(1)
                elseif i==5 then Chapter.sold(u,{{origin="thalas",count=3}},3)
                else act(i==6 and pick or 0) end
                assert(u.chapter2.done[r.id] and u.credits==q.credits+r.reward,r.id)
                local prior=u.chapter2.rev
                act(0) act(1) act(2)
                assert(prior==u.chapter2.rev and u.credits==q.credits+r.reward)
                if i==6 then assert(u.chapter2.choice==(pick==1 and "artel" or "watch")) end
                options+=1
                walk(u)
            end
        end
        if options==0 then
            assert(q.chapter2.done.C10 and q.credits==535 and q.rep["Дозор"]==1 and q.rep["Артель"]==-5)
            ends[q.chapter2.choice]=true
        end
    end
    walk(p)
    assert(count==23 and ends.artel and ends.watch)
    print("[Ward] PASS 23 states, both branches, +100 once")
    local w=World.network()
    local s=w.rune:add(77,"Passenger",p,"test")
    local function cmd(n) s.world:command(s,"ward",n) end
    local function gotoTask(i)
        local r=Chapter.list[i]
        for _=1,4 do
            if Chapter.here(p,r,s.mode,s.pos) then return end
            s.world:command(s,"wardRoute",i)
            for _=1,1400 do
                if not s.nav then break end
                local stamp=s.impactAt
                for _,sys in pairs(w) do sys:step(1/30) sys.effects={} end
                if s.impactAt and s.impactAt~=stamp then
                    error(("%s %s impact at %.1f / %.1f / %.1f : %s"):format(r.id,p.system,s.pos.X,s.pos.Y,s.pos.Z,s.message))
                end
            end
            assert(not s.nav and s.mode~="down","route "..i)
            if p.system~=r.system then s.world:command(s,"use") end
        end
        assert(Chapter.here(p,r,s.mode,s.pos),r.title)
    end
    cmd(10) cmd(10)
    gotoTask(2) cmd(20)
    gotoTask(3) cmd(30)
    p.cells=12
    gotoTask(4) cmd(41) cmd(43) cmd(41) cmd(42)
    assert(p.cells==12 and p.chapter2.done.C04)
    p.cells=0
    s.world:command(s,"home")
    for _=1,950 do if s.mode=="dock" then break end s.world:step(1/30) end
    assert(s.mode=="dock")
    for _=1,3 do s.world:command(s,"buy",3) end
    assert(p.silk==3 and p.credits==389)
    gotoTask(5) s.world:command(s,"sellGoods",3) s.world:command(s,"sellGoods",3)
    assert(p.credits==510 and p.chapter2.done.C05)
    gotoTask(6) cmd(61) cmd(62)
    assert(p.chapter2.choice=="artel")
    gotoTask(7) cmd(70)
    gotoTask(8) cmd(82) cmd(81)
    assert(p.credits==540)
    gotoTask(9) cmd(90)
    gotoTask(10) cmd(100)
    assert(p.credits==565 and p.jobId=="hunt" and not p.ending and reload(p).chapter2.done.C10,
        tostring(p.credits).." "..p.jobId.." "..tostring(p.chapter2.done.C10).." "..tostring(reload(p).chapter2.done.C10).." "..tostring(s.message))
    print("[Ward] PASS route via 3 systems, full hold, 435 -> 510 -> 540 -> 565")
    local x=fresh()
    x.system="nacre"
    local function sale(origin,n)
        if n>0 then
            x.system=origin
            Profile.loadCargo(x,"silk",n,0)
            x.system="nacre"
        end
        Profile.port(x,"sellGoods",3)
    end
    sale("thalas",3)
    assert(x.chapter2.silkSold==0)
    x.chapter2.done={C01=true,C03=true}
    sale("rune",3) sale("thalas",0)
    assert(x.chapter2.silkSold==0)
    sale("thalas",2)
    x=reload(x)
    assert(x.chapter2.silkSold==2 and not x.chapter2.done.C05)
    local before=x.credits
    sale("thalas",1) sale("thalas",0)
    assert(x.credits==before+47 and x.chapter2.done.C05)
    print("[Ward] PASS sale provenance and rejoin at 2/3")
end
local ok,msg=xpcall(run,debug.traceback)
if not ok then warn("[Ward] FAIL "..tostring(msg)) end
