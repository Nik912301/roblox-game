-- Simulation in local worlds. Immediate inputs, no menu, loading or reading delays.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local p=Profile.new()
local net=World.network()
local s=net.nacre:add(101,"Cargo",p,"test")
local frames=0
local function cmd(key,i) s.world:command(s,key,i) end
local function go(id)
    local site=s.world.system.byId[id]
    cmd("nav",site.index)
    for _=1,1300 do
        if not s.nav then break end
        if boostTransit then s.world:input(s,{0,0,0,0,false,true}) end
        frames+=1
        for _,w in pairs(net) do w:step(1/30) w.effects={} end
    end
    assert(not s.nav and s.mode~="down" and A.near(s.pos,s.world.system)==site,"delivery "..id)
end
local function cross()
    go("gate") cmd("use") go("port")
    assert(s.mode=="dock")
end
local start=p.credits
cmd("fill",2)
assert(p.cells==3 and p.credits==10)
cmd("launch") go("lab")
local before=p.credits
cmd("use")
local oneTime=p.credits-before
assert(oneTime==30)
cross()
cmd("sellGoods",2)
assert(p.credits==160)
cmd("fill",3)
assert(p.silk==5)
cmd("launch") cross() cmd("sellGoods",3)
assert(p.credits==210 and A.cargo(p)==0)
local duration=frames/30
local gain=p.credits-start
print(("PASS simulated ordinary cargo cycle: 3 cells out, 5 silk back, %d -> %d, %.1fs, %.1f credits/min incl. Lens, %.1f trade only"):format(start,p.credits,duration,60*gain/duration,60*(gain-oneTime)/duration))
local hull=A.modules[4]
local price=A.cost(hull,0)
assert(hull.key=="hp" and price==220 and p.credits<price)
cmd("fill",2) cmd("launch") cross() cmd("sellGoods",2)
local funds=p.credits
cmd("upgrade",4)
assert(funds==280 and p.level.hp==1 and p.credits==funds-price)
print(("PASS simulated first hull upgrade %d at %.1fs (second Thalas sale, %d -> %d); no menu or loading time"):format(price,frames/30,funds,p.credits))
