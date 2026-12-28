print("[Cloud] PASS live C01-C10, Watch, 485")
    local function go(step)
        local r=chapter.postStop(state.p)
        for _=1,5 do
            if chapter.here(state.p,r,state.mode,state.pos) then return end
            local location=state.p.system
            local id=chapter.nextSite(state.p,r)
            local system=A.systems[location]
            local start=state.seq
            link:FireServer("postalRoute",step)
            expect("postal "..step.."/"..id,function(s)
                if s.nav or s.seq<=start then return false end
                if id=="port" then return s.mode=="dock" end
                return s.mode=="space" and A.near(s.pos,system)==system.byId[id]
            end)
            if location~=r.system then
                use()
                expect("crossing",function(s) return s.p.system~=location end)
            end
        end
        error("course "..step)
    end
    local options={"Звон","Артель  /  бесплатно","Сверить звон и сдать накладную","01  →  02","Спектр  /  Приглашения","Вручить договор совету"}
    local amounts={490,490,500,510,510,530}
    for i,code in ipairs({12,22,30,41,52,60}) do
        go(i)
        if state.mode=="space" then
            expect("HUD D"..i,function() return hasVisible("D"..i.."   "..chapter.post[i].title) end)
        end
        UI.ward()
        expect("K D"..i,function() return hasVisible(options[i],"TextButton") and hasVisible(chapter.post[i].title) end)
        task.wait(.65)
        if i==1 or i==4 then
            local mistake=i==1 and 13 or 42
            local last=state.seq
            link:FireServer("postal",mistake)
            expect("wrong answer D"..i,function(s) return s.seq>last and s.p.postal.step==i-1 end)
        end
        link:FireServer("postal",code)
        expect("D"..i,function(s) return s.p.postal.step==i end)
        link:FireServer("postal",code)
        if i==5 then link:FireServer("postal",51) end
        task.wait(.55)
        assert(state.p.credits==amounts[i] and state.p.postal.step==i,"money D"..i.." actual "..state.p.credits)
        print("[Cloud] PASS live D"..i.." repeat, balance "..state.p.credits)
        if i==6 then
            assert(hasVisible("Личная папка в архиве") and not hasVisible(options[6],"TextButton"))
            task.wait(1.5)
        end
        UI.ward()
    end
    assert(state.p.postal.branch=="relay" and state.p.postal.mode=="sealed" and state.p.chapter2.choice=="watch")
    go(7)
    assert(not hasVisible("D6   ") and workspace.rune:FindFirstChild("Folio"),"folio and HUD")
    UI.ward()
    expect("letter",function() return hasVisible("Мама узнала мой почерк") end)
    link:FireServer("postal",60)
    task.wait(1)
    assert(state.p.credits==530)
    UI.ward()
    print("[Cloud] PASS live D1-D6 relay, Folio, letter, no D6 replay, 485 -> 530")

    -- Use the standard ship input remote with the map up to avoid neutral input from Pilot.
    local body=A.systems.rune.byId.amber
    link:FireServer("nav",body.index)
    expect("amber for collision",function(s) return not s.nav and A.near(s.pos,A.systems.rune)==body end)
    UI.toggleMap()
    local untilTime=os.clock()+4
    repeat
        link:FireServer("input",{1,0,0,0,false,true})
        task.wait(.08)
    until state.mode=="down" or os.clock()>untilTime
    if UI.isMap() then UI.toggleMap() end
    assert(state.mode=="down","no impact")
    print("[Cloud] PASS live Amber impact, HP "..state.hp)
    expect("recovery",function(s) return s.mode=="dock" and s.hp==A.stats(s.p).hp end)
    assert(state.p.credits==530 and state.p.postal.step==6)
    print("[Cloud] PASS live recovery, credits and step retained")
    link:FireServer("launch")
    expect("keys",function(s) return s.mode=="space" end)
    print("[Cloud] READY keyboard L/N/M")
