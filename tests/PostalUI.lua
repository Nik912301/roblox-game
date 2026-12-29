do
    local project=camera.WorldToViewportPoint
    local planet=sys.byId.ice or sys.byId.jade or sys.byId.amber
    local view=sys.byId.port
    camera.WorldToViewportPoint=function(cam,pos)
        return {X=cam.ViewportSize.X/2,Y=cam.ViewportSize.Y/2,Z=3},view~=nil and pos==view.pos
    end
    issued=nil
    UI.pickObject()
    assert(verify()["Стыковка"] and issued==nil,"near N")
    -- Preview a planet while a different route is active. N must not steer.
    s.nav="gate"
    UI.update(s)
    view=planet
    UI.pickObject()
    UI.update(s)
    assert((planet.pos-s.pos).Magnitude>950 and not issued)
    assert(findLabel(root,"АВТО    "..sys.byId.gate.name),"preview changed live course")
    UI.go()
    assert(issued=="nav" and index==planet.index,"G sent the previous route instead of the N preview")
    issued,index=nil,nil
    assert(verify()["Проложить курс"])()
    assert(issued=="nav" and index==planet.index,"far N")
    assert(findLabel(root,"G   Курс"),"missing shortcut hint")
    -- Closing an unconfirmed card keeps the original destination.
    verify()["×"]()
    issued,index=nil,nil
    UI.go()
    assert(issued=="nav" and index==sys.byId.gate.index,"closed card overrode the active route")
    s.nav=nil
    issued,index=nil,nil
    UI.pickObject() UI.update(s)
    assert(not issued and findLabel(root,"G    "..planet.name.."   "),"idle course hint disagrees with N")
    UI.go()
    assert(issued=="nav" and index==planet.index)
    s.nav=planet.id
    UI.update(s)
    assert(verify()["Проложить курс"],"card lost when its course was confirmed")
    -- Another acknowledged route, or a direct map choice, replaces the old preview.
    s.nav="port"
    UI.update(s)
    assert(not verify()["Проложить курс"],"stale card after returning home")
    s.nav=nil
    UI.update(s)
    UI.pickObject()
    UI.toggleMap()
    issued,index=nil,nil
    UI.go()
    assert(not issued,"G through map")
    verify()[tostring(sys.byId.gate.index)]()
    assert(issued=="nav" and index==sys.byId.gate.index)
    UI.update(s)
    assert(not verify()["Проложить курс"],"map course did not clear the old card")
    issued,index=nil,nil
    UI.go()
    assert(issued=="nav" and index==sys.byId.gate.index,"G ignored map choice")
    issued=nil
    view=nil
    UI.pickObject() UI.update(s)
    assert(not verify()["Проложить курс"] and not issued and findLabel(root,"Нет видимых объектов"),"empty N")
    view=sys.byId.port
    local v=planet.pos
    camera.CFrame.Position=v3(2*v.X,2*v.Y,2*v.Z)
    UI.pickObject()
    assert(not verify()["Стыковка"] and not issued,"planet occlusion")
    camera.CFrame.Position=Vector3.zero
    view=planet
    workspace.Haven={} workspace.hit=true
    Enum.RaycastFilterType={Include=1}
    UI.pickObject()
    assert(not verify()["Проложить курс"] and not issued,"structure occlusion")
    UI.toggleMap()
    UI.pickObject()
    assert(not issued and verify()["Курс"],"map fallback")
    UI.toggleMap()
    workspace.Haven=nil workspace.hit=nil
    camera.WorldToViewportPoint=project

    profile.sail=true profile.ending="private"
    profile.seen.lab=true profile.seen.jade=true profile.seen.echo=true
    profile.chapter2.choice="artel"
    for _,r in ipairs(Chapter.list) do profile.chapter2.done[r.id]=true end
    local buttonsById={{"Голос","Звон","Ветер"},{"Своя  /  −60 кр.","Артель  /  бесплатно"},{"Сверить звон и сдать накладную"},{"01  →  02","02  →  01"},{"Артель  /  Каталог","Спектр  /  Приглашения"},{"Вручить договор совету"}}
    local function verifyPostalStep(i,r)
        profile.postal={step=i-1,mode=i>2 and "own" or nil,branch=i==6 and "mailbox" or nil}
        s.mode=r.site=="port" and "dock" or "space"
        s.pos=sys.byId[r.site].pos
        setChat(s.mode=="dock" and kind~="legacy")
        s.seq+=1 UI.update(s)
        UI.expedition()
        assert(UI.isMap() and findLabel(root,r.title),r.id)
        local panel=verify()
        for option,text in ipairs(buttonsById[i]) do
            issued=nil
            assert(panel[text],text)()
            local value=#buttonsById[i]==1 and 0 or option
            assert(issued=="postal" and index==i*10+value)
        end
        panel["Архив Палаты 7"]()
        verify()["Почта облаков"]()
        verify()["Закрыть  K"]()
    end
    for i,r in ipairs(Chapter.post) do
        if r.system==sys.id then verifyPostalStep(i,r) end
    end
    profile.postal={step=6,mode="own",branch=sys.id=="rune" and "relay" or "mailbox"}
    local stop=Chapter.postStop(profile)
    s.mode=stop.site=="port" and "dock" or "space"
    s.pos=A.systems[stop.system].byId[stop.site].pos
    setChat(s.mode=="dock" and kind~="legacy")
    s.seq+=1 UI.update(s)
    UI.ward()
    if sys.id==stop.system then assert(findLabel(root,Chapter.letter(profile))) end
    local done=verify()
    assert(not done["Вручить договор совету"])
    done["Закрыть  K"]()
    profile.sail=false profile.ending=nil profile.seen.echo=false
    Chapter.restore(profile)
    s.mode="space" s.pos=Vector3.zero s.seq+=1
    setChat(false)
    UI.update(s)
end
