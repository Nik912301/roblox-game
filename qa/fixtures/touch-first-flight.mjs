// Actual UI + actual Pilot with existing source-based mocks, no Studio.
import {createRequire} from 'node:module';
import {readFileSync} from 'node:fs';
import {resolve,dirname,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {strict as assert} from 'node:assert';
const base=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..'));
const ui=process.argv[3]||join(base,'src/Client/UI.lua'),pilot=process.argv[4]||join(base,'src/Client/Pilot.client.lua');
const require=createRequire(join(base,'qa/package.json'));
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));
const read=file=>readFileSync(file,'utf8').replace(/\r\n/g,'\n');
const shim=read(join(base,'qa/fixtures/gui.lua'));
let source=shim.slice(0,shim.indexOf('for _,size in ipairs(')).replace('SYSTEM_ID','nacre');
for(const [tag,file] of Object.entries({POSTALCAMERA:'tests/PostalCamera.lua',ATLAS:'src/Shared/Atlas.lua',CHAPTER:'src/Shared/Chapter.lua',UI:'src/Client/UI.lua'})){
 let value=read(tag==='UI'?ui:join(base,file));if(tag==='CHAPTER')value=value.replace(/^local A=require[^\n]+\n/,'');assert.equal(source.split('--'+tag+'--').length,2);source=source.replace('--'+tag+'--',()=>value);
}
source=source.replace('--TREE_MODULES--',()=>['UpgradeTree','SettlementRules','UpgradeIcons'].map(name=>'game.ReplicatedStorage.Perigee.'+name+'=(function()\n'+read(join(base,'src',name==='UpgradeIcons'?'Client':'Shared',name+'.lua'))+'\nend)()').join('\n'));
const hook='UI.build(function(cmd,n) issued,index=cmd,n end,function() turned+=1 end)';assert(source.includes(hook));source=source.replace(hook,'local stops=0 '+hook.slice(0,-1)+',function() stops+=1 end)');
source+=String.raw`
local function find(item,name)
    if not item.Visible then return end
    if item.Name==name then return item end
    for _,child in ipairs(item.children) do local found=find(child,name) if found then return found end end
end
local function scaleOf(item)
    for _,child in ipairs(item.children) do if child.class=="UIScale" then return child.Scale end end
    return 1
end
local function verifyStrip()
    local t=assert(find(root,"TouchNavigation"),"no touch navigation")
    local factor=scaleOf(root)
    local actual=scaleOf(t)*factor
    assert(math.abs(actual-1)<.001,"tiny inherited HUD scale")
    local tw,th=t.Size[2]*actual,t.Size[4]*actual
    local x=X/2-tw/2+t.Position[2]*factor
    local y=Y-th+t.Position[4]*factor
    assert(x>=0 and x+tw<=X and y+th<=Y and (x>=right or x+tw<=left or y>=bottom or y+th<=top),"strip outside safe area or chat")
    local boxes={}
    for _,item in ipairs(t.children) do if item.class=="TextButton" and item.Visible then
        local w,h=item.Size[2]*actual,item.Size[4]*actual
        assert(w>=44 and h>=44 and item.TextSize*actual>=16,"tiny touch target")
        local bx,by=item.Position[2]*factor*scaleOf(t),item.Position[4]*factor*scaleOf(t)
        assert(bx>=0 and by>=0 and bx+w<=tw+.01 and by+h<=th+.01)
        for _,q in ipairs(boxes) do assert(bx+w<=q.x+.01 or q.x+q.w<=bx+.01 or by+h<=q.y+.01 or q.y+q.h<=by+.01,"touch overlap") end
        boxes[#boxes+1]={x=bx,y=by,w=w,h=h}
    end end
    assert(#boxes==5)
    return t
end
for _,size in ipairs({{390,844},{844,390}}) do
 X,Y=unpack(size) root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0) camera.ViewportSize=vec(X,Y)
 left,top,right,bottom=0,58,math.min(412,X*.45),math.min(305,Y*.61)
 window.Enabled=true bar.Enabled=true
 services.GuiService.GetGuiInset=function() return vec(0,58),vec(0,X==844 and 34 or 12) end
 window.AbsoluteSize=vec(right-left,bottom-top-42) window.AbsolutePosition=vec(left,top)
 bar.AbsoluteSize=vec(right-left,42) bar.AbsolutePosition=vec(left,bottom-42)
 profile.system="nacre" profile.ship=1 profile.sail=false profile.ending=nil profile.seen={lab=false,jade=false,echo=false} profile.beacons=0 profile.owned={["1"]=true}
 profile.completed={} profile.postal={step=0} profile.chapter2.done={} profile.chapter2.tracked=nil
 profile.job=A.jobIndex.ore profile.progress=0 profile.kills=0 profile.ore=0 profile.cells=0 profile.silk=0
 for _,m in ipairs(A.modules) do profile.level[m.key]=0 end
 s.mode="dock" s.pos=Vector3.zero s.nav=nil s.speed=0 s.safe=true s.zone=nil s.danger=false s.pvp=nil s.rocketAlert=nil s.elitePhase=nil
 s.rareEvent=nil s.rareStage=nil s.station=nil s.raid=nil s.mine=0
 s.seq+=1 UI.update(s) UI.render(camera,{}) UI.update(s)
 local b=verify()
 assert(not find(root,"TouchNavigation"))
 b["ВЫЛЕТЕТЬ      /      ENTER"]() assert(issued=="launch") issued,index=nil,nil
 s.mode="space" s.seq+=1 UI.update(s)
 local strip=verifyStrip();b=verify()
 local goal
 for _,item in ipairs(strip.children) do if item.class=="TextLabel" then goal=item.Text end end
 assert(goal and string.find(goal,"Курс к Россыпи",1,true) and not string.find(goal,"G ",1,true))
 b["Курс"]() assert(issued=="nav" and index==A.systems.nacre.byId.belt.index) issued,index=nil,nil
 s.nav="belt" UI.update(s)
 b=verify();local prev=stops; b["Стоп"]() assert(stops==prev+1 and not issued)
 b["Карта"]() assert(UI.isMap() and not issued) verify()["Закрыть  M"]() assert(not UI.isMap())
 s.nav=nil s.pos=A.systems.nacre.byId.belt.pos s.speed=0 UI.update(s)
 b=verify(); b["Добыть"]() assert(issued=="use") issued,index=nil,nil
 profile.progress=3 profile.ore=3 s.mine=12 UI.update(s)
 b=verify();assert(b["Бур 12 с"])
 s.mine=0 UI.update(s) verify()["Добыть"]() assert(issued=="use") issued,index=nil,nil
 profile.progress=6 profile.ore=6 UI.update(s) verify()["Домой"]() assert(issued=="home") issued,index=nil,nil
 s.mode="dock" s.seq+=1 UI.update(s)
 verify()["Забрать награду   +"..A.jobs[profile.job].reward.." кр."]() assert(issued=="job" and index==profile.job) issued,index=nil,nil
 assert(window.Enabled and bar.Enabled and not find(root,"TouchNavigation"),"chat mutated or stray tray in dock")
end
return "PASS touch UI actual: no-key launch/course/map/stop/mine twice/home/reward, >=44 px targets at 390x844 and 844x390, visible chat unchanged"
`;
let vm=await LuauState.createAsync();let out=(await vm.loadstring(source,'touch-ui',true)()).join(' ');console.log(out);assert(out.startsWith('PASS'));vm.destroy();
