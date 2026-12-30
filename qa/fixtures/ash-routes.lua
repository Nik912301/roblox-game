-- Drive through normal server commands. No position assignment or simulated arrival.
local A,World,Profile,Raid=modules.Atlas,modules.World,modules.Profile,modules.Raid
local cfg=assert(A.raid)
if not cfg.enabled then
    assert(not A.systems.cinderReach and not A.systems.nacre.byId.raidGate)
    print("PASS Ash disabled, no public sector or course")
else
    local net=World.network()
    local home,ash=net.nacre,assert(net[cfg.system])
    local p=Profile.new()
    p.sail,p.seen.lab,p.seen.jade,p.seen.echo,p.beacons=true,true,true,true,#A.beacons
    p.chapter2.choice="artel"
    for i=1,10 do p.chapter2.done[string.format("C%02d",i)]=true end
    p=Profile.read(p)
    assert(A.raidAccess(p) and ash.raid.id)
    local pilot=home:add(54,"Corridor",p,"test")
    local cash,legs=p.credits,0
    local function fly(w,site)
        assert(pilot.world==w and w.players[pilot.id]==pilot and p.system==w.system.id)
        if pilot.mode=="dock" then w:command(pilot,"launch") end
        assert(pilot.mode=="space")
        local hp,shield=pilot.hp,pilot.shield
        if site.id=="port" then w:command(pilot,"home") else w:command(pilot,"nav",site.index) end
        assert(pilot.nav==site.id,"course refused "..site.id)
        for i=1,1300 do
            w:step(1/30)
            assert(pilot.world==w and not pilot.impactAt and pilot.mode~="down","impact "..site.id)
            assert(pilot.hp>=hp and pilot.shield>=shield,"unsafe public route "..site.id)
            assert(A.protected(w.system,pilot.pos) and not Raid.canContest(w,pilot),"unsafe segment "..site.id)
            if not pilot.nav then
                assert(A.near(pilot.pos,w.system)==site,"wrong arrival "..site.id)
                assert(pilot.mode==(site.id=="port" and "dock" or "space"))
                legs+=1
                print(("Ash leg %d -> %s/%s %.2fs"):format(legs,w.system.id,site.id,i/30))
                return
            end
        end
        error("Ash timeout "..site.id)
    end
    fly(home,cfg.entry)
    home:command(pilot,"use")
    assert(pilot.world==home and home:snapshot(pilot).raidEnterReady)
    home:command(pilot,"raidEnter",1)
    assert(pilot.world==ash and not home.players[pilot.id] and not pilot.raidOptIn)
    assert(A.near(pilot.pos,ash.system)==ash.system.byId.gate)
    ash:command(pilot,"raidArena",1)
    assert(not pilot.raidOptIn and not ash.raid.spawned)
    fly(ash,ash.system.byId.port)
    if cfg.arena.enabled then
        fly(ash,cfg.arena.stagingSite)
        ash:command(pilot,"use")
        assert(not pilot.raidOptIn and ash:snapshot(pilot).raid.arenaCanJoin)
        ash:command(pilot,"raidArena",1)
        assert(pilot.raidOptIn and pilot.raidHolder and not Raid.canContest(ash,pilot))
        ash:step(1/30)
        assert(ash.raid.spawned and ash:snapshot(pilot).raid.arenaCanLeave)
        ash:command(pilot,"raidArena",2)
        assert(not pilot.raidOptIn and not pilot.raidHolder)
        fly(ash,ash.system.byId.port)
    else
        assert(not ash.system.byId.raidStage and not ash.raid.spawned)
    end
    fly(ash,ash.system.byId.gate)
    ash:command(pilot,"use")
    assert(pilot.world==home and not ash.players[pilot.id] and A.near(pilot.pos,home.system)==cfg.entry)
    fly(home,home.system.byId.port)
    assert(legs==(cfg.arena.enabled and 6 or 4) and p.credits==cash and Profile.raidCount(p)==0)
    print(("PASS Ash %d safe flight legs, explicit entry, arena=%s, return without reward"):format(legs,tostring(cfg.arena.enabled)))
end
