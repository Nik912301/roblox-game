local A,World,Profile=modules.Atlas,modules.World,modules.Profile
local count,bad=0,0
for id,system in pairs(A.systems) do
    for _,a in ipairs(system.sites) do
        if a.id=="rift" or a.id=="wreck" then continue end
        for _,b in ipairs(system.sites) do
            if a==b or b.id=="rift" or b.id=="wreck" then continue end
            for _,fast in ipairs({true,false}) do
                local p=Profile.new()
                p.system=id
                if fast then p.ship=2 p.level.speed=4 p.sail=true end
                local net=World.new(id)
                local s=net:add(21,"qa",p,"test")
                net:command(s,"launch")
                if a.id~="port" then s.pos=a.pos-a.pos.Unit*a.stop s.vel=Vector3.zero end
                net:command(s,"nav",b.index)
                count+=1
                for i=1,1300 do
                    net:step(1/30)
                    if not s.nav then break end
                end
                if s.mode=="down" or s.nav or A.near(s.pos,system)~=b then
                    print(("FAIL %s %s -> %s %s %s %s %.0f %.0f %.0f"):format(id,a.id,b.id,tostring(fast),s.mode,s.message,s.pos.X,s.pos.Y,s.pos.Z))
                    bad+=1
                end
            end
        end
    end
end
assert(bad==0,("%d of %d routes failed"):format(bad,count))
print(("PASS %d routes"):format(count))
