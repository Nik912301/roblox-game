-- One ordinary solo radio excursion through real navigation and scan commands.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local World=require(script.Parent.World)
local row=A.rareEvents[3]
local function run(tier)
    local p=Profile.new()
    p.system,p.ship,p.owned["3"]=row.system,3,true
    p.credits=5000
    p.level.hp,p.level.shield=2,2
    p.seen.lab,p.seen.jade=true,true
    local rare=A.special[3].rare
    p.rep[rare.faction]=rare.rep
    p.completed[rare.unlock]=true
    local w=World.new(row.system)
    w.rareNow=function() return 3600+row.offset end
    local s=w:add(201,"Scout radio",p,"test")
    if tier>=1 then w:command(s,"special",3) end
    if tier==2 then w:command(s,"specialRare",3) end
    assert(A.specialTier(p,3)==tier)
    local initialCash=p.credits
    local initial=s.hp+s.shield+s.armor
    local low=initial
    local function step()
        w:step(1/30)
        low=math.min(low,s.hp+s.shield+s.armor)
        assert(s.mode~="down","lost on ordinary route")
    end
    local function travel()
        for _=1,3000 do
            if not s.nav then break end
            step()
        end
        assert(not s.nav)
    end
    w:command(s,"launch")
    w:command(s,"nav",row.site.index)
    travel()
    w:command(s,"use")
    assert(s.rare and s.rare.stage=="scan")
    local start=w.time
    local expected=({5,4,3})[tier+1]
    assert(A.duration(p,row)==expected)
    local progress
    while s.rare and s.rare.stage=="scan" and w.time-start<10 do
        step()
        if not progress and w.time-start>=2 then progress=w:snapshot(s).rareProgress end
        w:command(s,"use")
        if w.time-start<expected-.001 then assert(s.rare and s.rare.stage=="scan") end
        assert(p.credits==initialCash,"payment before return")
    end
    assert(s.rare and s.rare.stage=="return")
    local seconds=w.time-start
    assert(seconds>=expected-.001 and seconds<=expected+1/30+.001)
    assert(math.abs(progress-(2/expected))<=1/30/expected+.001,"HUD must report actual scanner time")
    travel()
    w:command(s,"use")
    assert(p.completed["rare:"..row.id] and p.credits==initialCash+row.reward)
    w:command(s,"use")
    assert(p.credits==initialCash+row.reward and not A.rareOpen(Profile.read(p),w:rareNow()))
    print(("tier=%d scan=%.2fs, point2=%.1f%%, elapsed=%.2fs, min protection %.1f/%.1f, reward=%d"):format(tier,seconds,progress*100,w.time,low,initial,row.reward))
    return seconds,progress
end
-- Explicit regressions: the existing survey times and every non-scout
-- radio time stay unchanged. No new receipts, payouts or save fields.
for ship=1,#A.ships do
    local p=Profile.new()
    p.ship=ship
    for tier=0,2 do
        p.special["3"]=tier==2 and 2 or tier==1 and true or nil
        local factor=ship==3 and (tier==2 and .45 or tier==1 and .65 or 1) or 1
        for _,list in ipairs({A.signals,A.rareEvents}) do
            for _,event in ipairs(list) do
                local base=event.duration or event.seconds
                assert(A.duration(p,event)==math.ceil(base*factor))
            end
        end
    end
end
for tier=0,2 do run(tier) end
print("PASS scout module route: timing, HUD, unchanged other hulls and one payout")
