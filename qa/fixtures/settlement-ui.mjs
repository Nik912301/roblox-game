import {settlementFlags} from './settlement-flags.mjs'
// Run from the integrated candidate: node qa/fixtures/settlement-ui.mjs [candidate] [uiDraft] [atlasDraft] [rulesDraft].
import {readFileSync} from 'node:fs'
import {join,resolve,dirname} from 'node:path'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {createRequire} from 'node:module'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=resolve(process.argv[2]||join(here,'../..'))
const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n')
const require=createRequire(import.meta.url)
const lua=require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'../../.local/qa'),join(root,'../../../.local/qa')]})
const {LuauState}=await import(pathToFileURL(lua))
const gui=read(join(root,'qa/fixtures/gui.lua')).split('\nfor _,size in ipairs(')[0]
const ui=read(process.argv[3]||join(root,'src/Client/UI.lua'))
const original=read(process.argv[4]||join(root,'src/Shared/Atlas.lua'))
const atlasBase=settlementFlags(original,false)
const rules=read(process.argv[5]||join(root,'src/Shared/SettlementRules.lua'))
const vm=await LuauState.createAsync()
for(const enabled of [false,true]){
    const atlas=enabled?atlasBase.replace('enabled=false,id="outlands"','enabled=true,id="outlands"').replace('arena={enabled=false','arena={enabled=true'):atlasBase
    assert(!enabled||atlas!==atlasBase)
    assert.equal(atlas,settlementFlags(original,enabled))
    let src=gui.replace('SYSTEM_ID','nacre')
    for(const [tag,value] of Object.entries({POSTALCAMERA:read(join(root,'tests/PostalCamera.lua')),ATLAS:atlas,CHAPTER:read(join(root,'src/Shared/Chapter.lua')).replace(/^local A=require\([^\n]+\)\n/,''),UI:ui})){
        assert.equal(src.split('--'+tag+'--').length,2)
        src=src.replace('--'+tag+'--',()=>value)
    }
    src+='\nlocal Rules=(function()\n'+rules+'\nend)()\n'
    src+=String.raw`
profile.sail=true
profile.chapter2.done.C03=true
profile.credits=50000
local function update()
    if A.settlement.enabled then
        s.station=Rules.snapshot(profile)
        s.station.district=profile.settlementDistrict
        s.stationAvailable=s.station.eligible
    end
    s.seq+=1
    UI.update(s)
    if s.mode=="dock" then UI.render(camera,{}) end
    UI.update(s)
    return verify()
end
for _,size in ipairs({{1455,805},{640,360}}) do
    X,Y=unpack(size)
    root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0)
    camera.ViewportSize=vec(X,Y)
    left,right,top,bottom=0,0,58,58
    window.Enabled=false bar.Enabled=false
    window.AbsoluteSize=vec(0,0) bar.AbsoluteSize=vec(0,0)
    profile.system="nacre" s.mode="dock" s.pos=Vector3.zero
    local b=update()
    assert(b["Помощь пилоту"])
    if not A.settlement.enabled then
        assert(not b["Грузовой причал"])
        s.mode="space" b=update()
        UI.toggleMap()
        b=verify()
        assert(not b["9"])
        UI.toggleMap()
    else
        profile.system="outlands" s.stationPortal=false
        profile.settlementDistrict=nil
        for i=1,3 do profile.completed[Rules.receipt(i)]=nil end
        for _,p in ipairs(Rules.projects) do profile.completed[p.receipt]=nil end
        b=update()
        assert(not b["Рынок"] and not b["Трюм"] and not b["Верфь"],"market tabs in closed port")
        assert(b["Грузовой причал"] and not b["Купить этап 1  •  6800 кр."] and not b["Помощь пилоту"])
        issued,index=nil,nil
        b["Архив наблюдений"]()
        assert(not issued)
        b=verify()
        local stale=b["Купить этап 1  •  6800 кр."]
        s.stationPending=true
        UI.update(s)
        b=verify()
        assert(not b["Купить этап 1  •  6800 кр."])
        stale()
        assert(not issued,"stale button during pending save")
        s.stationPending=false UI.update(s) b=verify()
        b["Купить этап 1  •  6800 кр."]()
        assert(issued=="settlementBuy" and index==2)
        profile.completed[Rules.receipt(1)]=true profile.settlementDistrict="research"
        b=update()
        assert(not b["Купить этап 2  •  4800 кр."])
        profile.completed[Rules.projects[1].receipt]=true
        b=update() b["Купить этап 2  •  4800 кр."]()
        assert(issued=="settlementStage" and index==2)
        profile.completed[Rules.receipt(2)]=true
        b=update() assert(not b["Купить этап 3  •  7200 кр."])
        profile.completed[Rules.projects[2].receipt]=true
        b=update() b["Купить этап 3  •  7200 кр."]()
        assert(issued=="settlementStage" and index==3)
        profile.completed[Rules.receipt(3)]=true
        s.stationArenaCanJoin=true
        b=update() assert(not b["Купить этап 3  •  7200 кр."])
        issued,index=nil,nil
        b["Полигон PvP: условия входа"]() b=verify() assert(not issued)
        b["Согласен: войти в PvP"]() assert(issued=="settlementArena" and index==1)
        s.stationArenaCanJoin=false s.stationArenaCanLeave=true
        b=update() b["Выйти из режима PvP"]() assert(issued=="settlementArena" and index==2)
        s.stationArenaCanLeave=false
        s.mode="space" b=update()
        UI.toggleMap(true) b=verify()
        issued,index=nil,nil
        b["Курс: Обратный шлюз"]()
        assert(issued=="nav" and index==2)
        if UI.isMap() then UI.toggleMap() end
        profile.system="nacre" s.pos=A.settlement.entry.pos s.stationPortal=true s.stationEnterReady=false
        b=update()
        issued,index=nil,nil
        b["Шлюз / вход"]() b=verify()
        assert(not issued and not b["Подтвердить вход на Верфи"])
        s.stationEnterReady=true b=update()
        assert(b["Подтвердить вход на Верфи"])
        b["Отмена / обратно"]() assert(not issued)
        b=verify()
        b["Шлюз / вход"]() b=verify()
        b["Подтвердить вход на Верфи"]() assert(issued=="settlementEnter" and index==1)
        s.stationPortal=false
        b=update() UI.toggleMap() b=verify()
        assert(b["9"])
        issued,index=nil,nil
        b["9"]() assert(issued=="nav" and index==9)
        if UI.isMap() then UI.toggleMap() end
        s.stationEnterReady=false
    end
end
return "PASS settlement UI "..tostring(A.settlement.enabled).." "..pages.." views "..seen.." buttons"
`
    const result=await vm.loadstring(src,'settlement UI '+enabled,true)()
    console.log(result.join(' '));assert(result.join(' ').includes('PASS'))
}
vm.destroy()
