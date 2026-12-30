import {createRequire} from 'node:module';
import {pathToFileURL,fileURLToPath} from 'node:url';
import {join,dirname,resolve} from 'node:path';
import {readFileSync} from 'node:fs';
import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..'));
const uiFile=process.argv[3]||join(root,'src/Client/UI.lua'),pilotFile=process.argv[4]||join(root,'src/Client/Pilot.client.lua');
const read=f=>readFileSync(f,'utf8').replace(/\r\n/g,'\n');
const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'.local/qa'),join(root,'../../.local/qa'),join(root,'../../../.local/qa')]})));
const shim=read(join(root,'qa/fixtures/gui.lua'));
const end=shim.indexOf('for _,size in ipairs(');
let source=shim.slice(0,end).replace('SYSTEM_ID','nacre').replace('assert(next(buttons))','-- walking without door intentionally has no button');
for(const [tag,file] of Object.entries({POSTALCAMERA:'tests/PostalCamera.lua',ATLAS:'src/Shared/Atlas.lua',CHAPTER:'src/Shared/Chapter.lua',UI:'src/Client/UI.lua'})){
 let value=read(tag==='UI'?uiFile:join(root,file));if(tag==='CHAPTER')value=value.replace(/^local A=require\([^\n]+\)\n/,'');assert.equal(source.split('--'+tag+'--').length,2);source=source.replace('--'+tag+'--',()=>value);
}
source=source.replace('--TREE_MODULES--',()=>['UpgradeTree','SettlementRules','UpgradeIcons'].map(name=>'game.ReplicatedStorage.Perigee.'+name+'=(function()\n'+read(join(root,'src',name==='UpgradeIcons'?'Client':'Shared',name+'.lua'))+'\nend)()').join('\n'));
source+=`
local function text(item,needle)
    if not item.Visible then return false end
    if item.class=="TextLabel" and string.find(item.Text,needle,1,true) then return true end
    for _,child in ipairs(item.children) do if text(child,needle) then return true end end
    return false
end
for _,size in ipairs({{640,360},{1455,805}}) do
 X,Y=unpack(size) root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0) camera.ViewportSize=vec(X,Y)
 left,top,right,bottom=0,58,0,58 window.Enabled=false bar.Enabled=false
 profile.system="nacre" s.mode="dock" s.station=nil s.seq+=1 UI.update(s) UI.render(camera,{})
 profile.system=A.settlement.system profile.sail=true profile.chapter2.done.C03=true profile.credits=500
 s.mode="dock" s.dir=Vector3.new(0,0,-1) s.vel=Vector3.zero s.safe=true s.station={level=1,eligible=true,district=A.settlement.districts[1].id,nextLevel=nil}
 local q={active=false,enabled=false,stock=0,capacity=2,work=0,manualPhase="empty",pending=false,canEnable=true,fabricationCost=25,salePrice=150,cycleSeconds=120}
 s.station.tycoon=q
 A.settlement.enabled=true A.settlement.tycoon=false s.seq+=1 UI.update(s)
 assert(not verify()["Фабрика"])
 A.settlement.tycoon=true s.seq+=1 UI.update(s)
 verify()["Фабрика"]()
 local b=verify()
 assert(text(root,"25 кр.") and text(root,"150 кр.") and text(root,"125 кр.") and not issued)
 assert(b["Запустить фабрику • бесплатно"])
 b["Запустить фабрику • бесплатно"]() assert(issued=="tycoonFactory" and index==1) issued=nil
 q.pending=true b["Запустить фабрику • бесплатно"]() assert(not issued)
 UI.update(s) assert(text(root,"Подтверждение сохранения") and not verify()["Запустить фабрику • бесплатно"])
 q.pending=false q.active=true q.enabled=true q.canEnable=false q.canPause=true q.work=.5 q.stock=1 q.canLoad=true
 UI.update(s)
 b=verify()
 assert(text(root,"50%") and text(root,"1 / 2") and b["Приостановить производство"] and b["Загрузить 1 партию"])
 b["Приостановить производство"]() assert(issued=="tycoonFactory" and index==2) issued=nil
 b["Загрузить 1 партию"]() assert(issued=="tycoonLoad" and index==1) issued=nil
 q.stock=0 q.manualPhase="reserved" q.manualHull=profile.ship q.canLoad=false q.canUnload=true
 UI.update(s) b=verify()
 assert(text(root,"1 занята загрузкой") and b["Выгрузить на склад"] and not b["Загрузить 1 партию"])
 b["Выгрузить на склад"]() assert(issued=="tycoonUnload" and index==1) issued=nil
 q.canUnload=false q.manualPhase="outbound"
 UI.update(s)
 local stale=b["Выгрузить на склад"];stale() assert(not issued and not verify()["Выгрузить на склад"])
 s.mode="space" s.seq+=1 UI.update(s)
 UI.go() assert(issued=="nav" and index==A.systems[A.settlement.system].byId[A.settlement.returnGate].index) issued=nil
 profile.system="nacre" s.seq+=1 UI.update(s)
 UI.go() assert(issued=="nav" and index==A.systems.nacre.byId.port.index) issued=nil
 -- No proof yet: landing alone doesn't authorize sale.
 s.mode="dock" s.seq+=1 UI.update(s)
 assert(not verify()["Продать партию   +150 кр."] and not issued)
 q.redoRoute=true UI.update(s)
 assert(text(root,"Груз сохранён"))
 s.mode="space" s.seq+=1 UI.update(s) UI.go() assert(issued=="nav" and index==A.systems.nacre.byId.settlementGate.index) issued=nil
 s.mode="dock" s.seq+=1 UI.update(s)
 q.redoRoute=false q.manualPhase="arrived" q.canSell=true UI.update(s)
 local sale=assert(verify()["Продать партию   +150 кр."])
 q.pending=true sale() assert(not issued)
 q.pending=false UI.update(s)
 sale=assert(verify()["Продать партию   +150 кр."])
 sale() assert(issued=="tycoonSell" and index==1) issued=nil
 q.canSell=false q.manualPhase="empty" q.manualHull=nil UI.update(s)
 sale() assert(not issued and not verify()["Продать партию   +150 кр."])
 verify()["Рынок"]() assert(verify()["Фабрика"] and not issued)
end
return "PASS factory actual UI: off, dock tab, server values/progress, explicit activation/pause/load/unload, stale/pending, real gate and port route, redo, proof-only sale, market preserved both viewports"
`;
let vm=await LuauState.createAsync();
vm.loadstring(read(uiFile),'UI-syntax',true);
let out;try {out=(await vm.loadstring(source,'tycoon-ui',true)()).join(' ');}catch(e){const n=Number(String(e).match(/:(\\d+):/)?.[1]);console.log(source.split('\\n').slice(n-3,n+2));throw e;}
console.log(out);assert(out.startsWith('PASS '));