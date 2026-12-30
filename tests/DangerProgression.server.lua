-- Offline mock of two selected ordinary solo routes at a fixed clock;
-- these outcomes do not cover every strategy, live network, or human skill.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local function excursion(eventIndex,ship,upgraded)
    local row=A.rareEvents[eventIndex]
    local w=World.new(row.system)
    w.rareNow=function() return 3600+row.offset end
    local p=Profile.new()
    p.system,p.ship,p.owned[tostring(ship)]=row.system,ship,true
    p.seen.lab,p.seen.jade=true,true
    if upgraded then
        p.level.hp,p.level.shield=2,2
        if ship==3 then p.special["3"]=true end
    end
    local s=w:add(201,"Research mission",p,"test")
    w:command(s,"launch")
    local initial=s.hp+s.shield+s.armor
    local low=initial
    local warning,entered=false,false
    local spawned=0
    local function step()
        w:step(1/30)
        low=math.min(low,s.hp+s.shield+s.armor)
        if s.mode=="down" then return false end
        local _,inside,risk=A.warning(p,s.pos,s.vel,w:rareNow())
        if risk==A.patrols[row.zone].risk and not inside then warning=true end
        if inside then entered=true end
        for _,e in ipairs(w.enemies) do if e.hp>0 and e.spec.zone==row.zone then spawned=math.max(spawned,1) end end
        return true
    end
    local function travel()
        for _=1,3000 do
            if not s.nav then return true end
            if not step() then return false end
        end
        return false
    end
    local stage="approach"
    w:command(s,"nav",row.site.index)
    local arrived=travel()
    if arrived and s.mode=="space" then
        stage="scan"
        w:command(s,"use")
        for _=1,math.ceil(row.seconds*30)+2 do if not step() then break end end
        if s.rare and s.rare.stage=="scan" and s.mode=="space" then
            w:command(s,"use")
            if s.rare and s.rare.stage=="return" then
                stage="retreat"
                if travel() and s.mode~="down" then w:command(s,"use") end
            end
        end
    end
    local served=p.completed["rare:"..row.id]==true
    if served then stage="delivered" end
    local repair=A.repairQuote(s.stats,s.hp,s.armor,p.credits)
    print(("P%d %s upgraded=%s phase=%s time=%.1fs min=%.1f/%.1f repair=%d reward=%d warning=%s entered=%s NPC=%d"):format(A.patrols[row.zone].risk,A.ships[ship].name,tostring(upgraded),stage,w.time,low,initial,repair.total,p.credits-100,tostring(warning),tostring(entered),spawned))
    return served,low,initial,stage
end
for _,event in ipairs({1,3}) do
    local novice,noviceLow,noviceMax=excursion(event,1,false)
    local surveyor,surveyorLow,surveyorMax=excursion(event,3,true)
    local heavy=excursion(event,5,false)
    assert(novice and surveyor and heavy,"optional research route must remain viable")
    assert(surveyorLow/surveyorMax>noviceLow/noviceMax,"progression should improve expedition safety")
end
print("PASS real route progression diagnostics")

-- Second scenario: an ordinary pilot charts the optional sector, uses the
-- game's existing contact selection while moving, and abandons the excursion
-- when half the total protection is lost. No scripted position/HP changes.
local function patrol(zoneIndex,ship,upgraded)
    local zone=A.patrols[zoneIndex]
    local w=World.new(zone.system)
    local p=Profile.new()
    p.system,p.ship,p.owned[tostring(ship)]=zone.system,ship,true
    p.seen.lab=true
    if upgraded then
        p.level.hp,p.level.shield,p.level.gun,p.level.speed=2,2,1,1
        if ship==3 then p.special["3"]=true end
    end
    local s=w:add(203,"Patrol",p,"test")
    w:command(s,"launch")
    local initial=s.hp+s.shield+s.armor
    local low=initial
    local stage="approach"
    local function step()
        w:step(1/30)
        low=math.min(low,s.hp+s.shield+s.armor)
        return s.mode~="down"
    end
    w:command(s,"nav",zone.site.index)
    for _=1,3000 do
        if not s.nav or not step() then break end
    end
    if s.mode=="space" and not s.nav then
        stage="patrol"
        for tick=1,20*30 do
            if (tick-1)%15==0 and not s.target then w:command(s,"target") end
            w:input(s,{.5,0,0,0,false,false,true})
            if not step() or low<initial*.5 then break end
        end
    end
    if s.mode=="space" then
        stage="retreat"
        w:command(s,"home")
        for _=1,3000 do
            if s.mode=="dock" or not step() then break end
        end
    end
    if s.mode=="down" then
        stage="rescued"
        for _=1,135 do w:step(1/30) end
    elseif s.mode=="dock" then stage="returned" end
    local repair=A.repairQuote(s.stats,s.hp,s.armor,p.credits)
    print(("P%d %s upgraded=%s end=%s time=%.1fs min=%.1f/%.1f kills=%d gain=%d repair=%d"):format(zone.risk,A.ships[ship].name,tostring(upgraded),stage,w.time,low,initial,p.kills,p.credits-100,repair.total))
    return p.kills,stage,repair.total,p.credits-100
end
for _,zone in ipairs({6,7}) do
    local noviceKills,noviceEnd,noviceRepair,noviceGain=patrol(zone,1,false)
    assert(noviceKills<A.patrols[zone].crewSize and noviceGain<=noviceRepair,
        "starter cannot profitably clear this ordinary high-risk patrol")
    for _,ship in ipairs({3,5}) do
        local kills,ending,repair,gain=patrol(zone,ship,ship==3)
        assert(ending=="returned" and kills>0 and gain>=repair,
            "mid/late development should make an ordinary patrol viable")
    end
end
print("PASS ordinary approach, moving patrol, retreat or rescue")
