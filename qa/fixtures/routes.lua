local A,World,Profile=modules.Atlas,modules.World,modules.Profile
local count,bad,longest=0,0,0
local legacyRoutes,gateRoutes,settlementRoutes=0,0,0
local impacts={}
local errors,covered={},0
local outliers={}
-- Restrict this historical matrix to the released destinations. New routes use
-- the live jump and consent flow in ash-routes.lua, without changing these counts.
for id,system in pairs(A.systems) do
    if A.raid and A.raid.enabled and id==A.raid.system then continue end
    for _,a in ipairs(system.sites) do
        if A.raid and A.raid.enabled and a==A.raid.entry then continue end
        if a.id=="rift" or a.id=="wreck" then continue end
        for _,b in ipairs(system.sites) do
            if A.raid and A.raid.enabled and b==A.raid.entry then continue end
            if a==b or b.id=="rift" or b.id=="wreck" then continue end
            for _,setting in ipairs({"base","fast","boost","fast boost"}) do
                local fast=string.find(setting,"fast",1,true)
                local boost=string.find(setting,"boost",1,true)
                local p=Profile.new()
                p.system=id
                if fast then p.ship=2 p.level.speed=4 p.sail=true end
                -- Only the new Nacre gate legs require a pilot who can actually
                -- reach the expansion. Retain the original hull/boost settings
                -- and 1300-step limit for every leg, including legacy routes.
                local newGateLeg=a.settlement or b.settlement
                if newGateLeg then
                    p.sail=true
                    p.seen.lab,p.seen.jade=true,true
                    p.chapter2.done.C03=true
                    assert(A.settlementAccess(p),"new gate test must use eligible pilot")
                    gateRoutes+=1
                elseif A.settlement and id==A.settlement.system then
                    settlementRoutes+=1
                else
                    legacyRoutes+=1
                end
                local net=World.new(id)
                local s=net:add(21,"qa",p,"test")
                net:command(s,"launch")
                if a.id~="port" then s.pos=a.pos-a.pos.Unit*a.stop s.vel=Vector3.zero end
                net:command(s,"nav",b.index)
                count+=1
                local estimates={}
                for i=1,1300 do
                    if boost then net:input(s,{0,0,0,0,false,true}) end
                    net:step(1/30)
                    if id=="nacre" and a.id=="lab" and b.id=="belt" and fast then
                        for _,zone in ipairs(net.zones.space) do
                            if zone.kind=="rock" then
                                assert((s.pos-zone.pos).Magnitude-zone.r>12,"low clearance on the belt approach")
                            end
                        end
                    end
                    if s.impactAt then
                        table.insert(impacts,("%s %s -> %s %s: %s (%d, %d, %d) t=%.1f"):format(id,a.id,b.id,setting,s.message,s.pos.X,s.pos.Y,s.pos.Z,i/30))
                        break
                    end
                    if not s.nav then
                        longest=math.max(longest,i/30)
                        if #estimates>0 then covered+=1 end
                        for _,arrival in ipairs(estimates) do
                            local diff=math.abs(arrival-i/30)
                            table.insert(errors,diff)
                            if diff>2 then
                                local route=a.id.."->"..b.id
                                outliers[route]=math.max(outliers[route] or 0,diff)
                            end
                        end
                        break
                    elseif i%15==0 then
                        local snap=net:snapshot(s)
                        local left,phase,eta=A.transit(snap,s.stats)
                        assert(left>=0 and phase)
                        if eta then table.insert(estimates,i/30+eta) end
                    end
                end
                if s.mode=="down" or s.nav or A.near(s.pos,system)~=b then
                    print(("FAIL %s %s -> %s %s %s %s %.0f %.0f %.0f"):format(id,a.id,b.id,setting,s.mode,s.message,s.pos.X,s.pos.Y,s.pos.Z))
                    bad+=1
                end
            end
        end
    end
end
assert(#impacts==0,table.concat(impacts,"\n"))
assert(bad==0,("%d of %d routes failed"):format(bad,count))
assert(legacyRoutes==248,"legacy route matrix changed")
local enabled=A.settlement and A.settlement.enabled
local expectedGate=enabled and 48 or 0
local expectedSettlement=enabled and (A.settlement.arena.enabled and 120 or 80) or 0
assert(gateRoutes==expectedGate and settlementRoutes==expectedSettlement,"new route matrix changed")
assert(count==248+expectedGate+expectedSettlement)
table.sort(errors)
assert(covered>=220 and errors[math.ceil(#errors*.9)]<2,"ETA coverage or accuracy regressed")
for route,worst in pairs(outliers) do print(("ETA deviation: %s %.1f"):format(route,worst)) end
print(("PASS ETA on %d routes, %d samples: median %.2f s, p90 %.2f s, worst %.2f s"):format(covered,#errors,errors[math.ceil(#errors*.5)],errors[math.ceil(#errors*.9)],errors[#errors]))
print(("PASS %d routes, no damaging impacts, longest %.1f s"):format(count,longest))

-- Include the slow hauler, max hold penalty, heavy armour and solar sail.
local safeTrips=0
for hull=1,5 do
    for _,sail in ipairs({true,false}) do
        local p=Profile.new()
        p.ship,p.sail=hull,sail
        if A.special[hull] then p.special[tostring(hull)]=true end
        local w=World.new()
        local s=w:add(30,"protected",p,"test")
        for _,id in ipairs({"lab","gate","belt","ice","gas"}) do
            w:command(s,"launch")
            for _,site in ipairs({A.byId[id],A.byId.port}) do
                w:command(s,"nav",site.index)
                for _=1,2500 do
                    w:step(1/30)
                    assert(s.mode~="down" and not s.impactAt and s.shield==s.stats.shield,"unsafe "..id)
                    if not s.nav then break end
                end
                assert(not s.nav and A.near(s.pos)==site,"stalled "..hull.."/"..id)
                safeTrips+=1
            end
        end
    end
end
print(("PASS %d round-trip legs: all hulls, with and without sail, no forced encounters"):format(safeTrips))
