local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local row=A.speedRelay
assert(row.seconds==13.5 and row.system=="thalas" and row.site=="arch")
local function setup(ship,level,system,ready)
    local p=Profile.new()
    p.ship,p.owned[tostring(ship)],p.system=ship,true,system or row.system
    p.level.speed=level
    p.seen.lab,p.seen.jade=true,ready~=false
    local w=World.new(p.system)
    return w,w:add(101,"Relay",p,"test"),p
end
local function start(w,s)
    w:command(s,"speedRelay",123) -- arbitrary numeric input cannot set duration/receipt
    assert(s.speedRelay and s.mode=="space" and s.nav==row.site)
    assert(w:snapshot(s).speedRelayLeft==row.seconds)
end
local function finish(w,s)
    for _=1,3000 do
        if not s.nav then break end
        w:step(1/30)
    end
    assert(s.mode=="space" and not s.nav and A.near(s.pos,w.system)==w.system.byId[row.site])
end
for _,case in ipairs({{2,0},{3,2}}) do
    local w,s,p=setup(case[1],case[2])
    local cash,rep=p.credits,table.clone(p.rep)
    start(w,s)
    w:step(1/30)
    local began=s.speedRelay.started
    w:command(s,"speedRelay")
    assert(s.speedRelay.started==began and w:snapshot(s).speedRelayLeft<row.seconds)
    finish(w,s)
    assert(p.completed[row.receipt] and not s.speedRelay and not w:snapshot(s).speedRelayLeft)
    assert(w.time-began<=row.seconds and p.credits==cash)
    for faction,n in pairs(rep) do assert(p.rep[faction]==n) end
    local saved=Profile.read(p)
    local other=World.new(saved.system)
    local pilot=other:add(102,"Reload",saved,"test")
    other:command(pilot,"speedRelay")
    assert(saved.completed[row.receipt] and pilot.mode=="dock" and not pilot.speedRelay and saved.credits==cash)
    print(("%s level %d: %.2fs, title only, reload/replay blocked"):format(A.ships[case[1]].name,case[2],w.time-began))
end
do
    local w,s,p=setup(3,0)
    local cash=p.credits
    start(w,s)
    while w.time<=row.seconds do w:step(1/30) end
    assert(not s.speedRelay and not p.completed[row.receipt] and s.nav==row.site)
    finish(w,s)
    assert(not p.completed[row.receipt] and p.credits==cash)
    print(("Timeout: ordinary course finished %.2fs, no receipt or penalty"):format(w.time))
end
do
    local w,s,p=setup(2,0)
    start(w,s)
    w:step(1/30)
    w:input(s,{0,0,0,0,true})
    w:step(1/30)
    assert(not s.speedRelay and not p.completed[row.receipt] and not s.nav)
    w:command(s,"home")
    assert(s.nav=="port") -- the challenge never prevents ordinary flight
    w:dock(s)
    start(w,s)
    w:command(s,"nav",w.system.byId.garden.index)
    w:step(1/30)
    assert(not s.speedRelay and s.nav=="garden" and not p.completed[row.receipt])
    w:dock(s)
    start(w,s)
    w:dock(s)
    assert(not s.speedRelay and not p.completed[row.receipt])
    start(w,s)
    local saved=Profile.read(p)
    w.players[s.id]=nil -- simulate server detachment before the finish
    local other=World.new(saved.system)
    local pilot=other:add(103,"Reconnect",saved,"test")
    other:command(pilot,"launch")
    other:command(pilot,"nav",other.system.byId[row.site].index)
    finish(other,pilot)
    assert(not pilot.speedRelay and not saved.completed[row.receipt])
end
for _,case in ipairs({{"nacre",true},{"thalas",false}}) do
    local w,s,p=setup(2,0,case[1],case[2])
    w:command(s,"speedRelay")
    assert(s.mode=="dock" and not s.speedRelay and not p.completed[row.receipt])
end
print("PASS speed relay: actual routes, timing, cancel, dock, stale/rejoin, one receipt only")
