-- Both directions of all 8 Nacre sites, four real eligible pilot configurations.
local A,World,Profile=modules.Atlas,modules.World,modules.Profile
local sys=A.systems.nacre
local longest,minClear,gasMin=0,math.huge,math.huge
local longestLeg,minLeg="", ""
local passed=0
local logs={}
for _,a in ipairs(sys.sites) do
    for _,b in ipairs(sys.sites) do
        -- Ash tests both directions of the new gate-to-gate leg separately.
        if A.raid and A.raid.enabled and (a==A.raid.entry or b==A.raid.entry) then continue end
        if a==b or not (a.settlement or b.settlement) then continue end
        for _,setting in ipairs({"base","fast","boost","fast boost"}) do
            local p=Profile.new()
            p.system="nacre"; p.sail=true
            p.seen.lab=true; p.seen.jade=true; p.chapter2.done.C03=true
            if string.find(setting,"fast",1,true) then p.ship=2 p.level.speed=4 end
            assert(A.settlementAccess(p),"pilot not entitled")
            local net=World.new(sys.id)
            local s=net:add(21,"qa",p,"test")
            net:command(s,"launch")
            if a.id~="port" then s.pos=a.pos-a.pos.Unit*a.stop s.vel=Vector3.zero end
            net:command(s,"nav",b.index)
            assert(s.nav==b.id,"route was not set")
            local frameBudget=math.ceil(30*(1.65*(s.pos-b.pos).Magnitude/A.cruise(s.stats.speed,p.sail)+12))
            local leg,elapsed,clearance=a.id..">"..b.id.."/"..setting,nil,math.huge
            for i=1,frameBudget do
                if string.find(setting,"boost",1,true) then net:input(s,{0,0,0,0,false,true}) end
                local previous=s.pos
                net:step(1/30)
                for _,z in ipairs(net.zones.space) do
                    if z.kind~="rock" then continue end
                    local delta=s.pos-previous
                    local offset=z.pos-previous
                    local closest=previous+delta*math.clamp(offset:Dot(delta)/math.max(.0001,delta:Dot(delta)),0,1)
                    clearance=math.min(clearance,(closest-z.pos).Magnitude-z.r)
                end
                assert(s.mode~="down" and not s.impactAt,"damaging impact "..leg)
                if not s.nav then
                    elapsed=i/30
                    assert(A.near(s.pos,sys)==b,"incorrect arrival "..leg)
                    break
                end
            end
            assert(elapsed,"route stalled "..leg.." after "..(frameBudget/30).." s")
            assert(clearance>12,"too close to rock "..leg.." "..clearance)
            if elapsed>longest then longest,longestLeg=elapsed,leg end
            if clearance<minClear then minClear,minLeg=clearance,leg end
            if a.id=="gas" or b.id=="gas" then
                gasMin=math.min(gasMin,clearance)
                table.insert(logs,("%s %.2fs of %.2fs budget, swept rock clearance %.3fm"):format(leg,elapsed,frameBudget/30,clearance))
            end
            passed+=1
        end
    end
end
assert(passed==64)
table.insert(logs,("PASS 64 eligible gate legs; worst time %.2fs (%s), min swept rock clearance %.3fm (%s), gas min %.3fm"):format(longest,longestLeg,minClear,minLeg,gasMin))
return table.concat(logs,"\n")
