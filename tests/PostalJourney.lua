-- Continue directly from the integrated C10 run, with its actual profile and world.
do
    assert(p.chapter2.done.C10 and s.mode=="dock" and p.system=="nacre")
    local frames=0
    local function step()
        frames+=1
        s.world:step(1/30)
        s.world.effects={}
    end
    local function travel(index)
        local row=Chapter.postStop(p)
        for _=1,5 do
            if Chapter.here(p,row,s.mode,s.pos) then return end
            s.world:command(s,"postalRoute",index)
            for _=1,1200 do if not s.nav then break end step() end
            assert(not s.nav and s.mode~="down","postal route "..index.." "..tostring(s.message))
            if p.system~=row.system then s.world:command(s,"use") end
        end
        assert(Chapter.here(p,row,s.mode,s.pos),"unreachable "..index)
    end
    for index,code in ipairs({12,21,30,41,51,60}) do
        travel(index)
        s.world:command(s,"postal",code)
        assert(p.postal.step==index,"step "..index)
        local money=p.credits
        s.world:command(s,"postal",code)
        assert(money==p.credits)
    end
    assert(p.credits==630 and reload(p).postal.branch=="mailbox" and p.chapter2.choice=="artel")
    print(("[Postal] PASS real C10 -> D1-D6, 565 -> 630, flight %.1fs simulated"):format(frames/30))
    travel(7)
    s.world:command(s,"postal",60)
    assert(p.credits==630 and p.system=="thalas" and s.mode=="dock")
    print("[Postal] PASS return to board, no additional payment")
end
