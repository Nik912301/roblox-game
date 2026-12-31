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
 local r={enabled=true,active=false,phase="empty",checkpoint=0,totalCheckpoints=2,pending=false,fee=60,includedEscorts=2,canRent=true}
 local q={active=true,enabled=true,stock=1,capacity=2,work=.2,manualPhase="empty",pending=false,canPause=true,canLoad=true,fabricationCost=25,salePrice=150,cycleSeconds=120,rental=r}
 s.station.tycoon=q A.settlement.enabled=true A.settlement.tycoon=true
 A.settlement.tycoonRental=true A.settlement.rentalEscortsReady=false
 s.seq+=1 UI.update(s)
 assert(not verify()["Перевозчик"] and verify()["Фабрика"])
 A.settlement.tycoonRental=false A.settlement.rentalEscortsReady=true
 s.seq+=1 UI.update(s) assert(not verify()["Перевозчик"])
 A.settlement.tycoonRental=true r.enabled=false
 s.seq+=1 UI.update(s) assert(not verify()["Перевозчик"])
 r.enabled=true s.seq+=1 UI.update(s)
 verify()["Перевозчик"]()
 local b=verify()
 assert(text(root,"60 кр.") and text(root,"150 кр.") and text(root,"+65 кр.") and text(root,"Сопровождение: 2") and not issued)
 assert(b["Арендовать на 1 рейс  •  60 кр."])
 local rent=b["Арендовать на 1 рейс  •  60 кр."]
 r.fee=75 rent() assert(not issued)
 r.fee=60 r.pending=true rent() assert(not issued)
 UI.update(s) assert(not verify()["Арендовать на 1 рейс  •  60 кр."] and text(root,"Подтверждение сохранения"))
 r.pending=false UI.update(s)
 rent=assert(verify()["Арендовать на 1 рейс  •  60 кр."])
 rent() assert(issued=="tycoonRent" and index==1) issued=nil
 r.active=true r.phase="reserved" r.canRent=false r.canCancel=true q.stock=0 q.canLoad=false
 UI.update(s)
 assert(text(root,"Контрольные точки: 0 / 2") and not verify()["Арендовать на 1 рейс  •  60 кр."])
 local cancel=assert(verify()["Отменить • возврат партии и 60 кр."])
 cancel() assert(issued=="tycoonRentalCancel" and index==1) issued=nil
 verify()["Фабрика"]()
 assert(text(root,"1 занята загрузкой") and verify()["Приостановить производство"] and not issued)
 verify()["Перевозчик"]()
 r.phase="outbound" r.canCancel=false r.checkpoint=1 r.status="flying"
 UI.update(s) assert(text(root,"Контрольные точки: 1 / 2") and text(root,"Перевозчик в пути"))
 cancel() assert(not issued and not verify()["Отменить • возврат партии и 60 кр."])
 r.status="failed" r.canRetry=true UI.update(s)
 local retry=assert(verify()["Повторить тот же рейс • бесплатно"])
 q.pending=true retry() assert(not issued)
 q.pending=false retry() assert(issued=="tycoonRentalRetry" and index==1) issued=nil
 r.phase="arrived" r.checkpoint=2 r.status="arrived" r.canRetry=false UI.update(s)
 assert(text(root,"Контрольные точки: 2 / 2") and text(root,"Прибытие подтверждено"))
 assert(not verify()["Продать партию   +150 кр."] and not verify()["Повторить тот же рейс • бесплатно"] and not issued)
 -- Same active record can be viewed away from owner's dock; never execute.
 profile.system="nacre" s.seq+=1 UI.update(s)
 verify()["Торговля"]() verify()["Перевозчик"]()
 assert(text(root,"Вернитесь в порт станции") and not verify()["Арендовать на 1 рейс  •  60 кр."])
 retry() cancel() rent() assert(not issued)
 profile.system=A.settlement.system s.seq+=1 UI.update(s) verify()["Перевозчик"]()
 r.active=false r.phase="empty" r.checkpoint=0 r.status=nil r.canRent=false
 q.stock=0 UI.update(s)
 assert(text(root,"Нет активного рейса") and text(root,"Нужна готовая партия") and not issued)
 r.canRent=true r.includedEscorts=nil UI.update(s)
 assert(not verify()["Арендовать на 1 рейс  •  60 кр."] and not text(root,"Сопровождение: 2"))
 A.settlement.rentalEscortsReady=false s.seq+=1 UI.update(s)
 assert(not verify()["Перевозчик"] and verify()["Дерево улучшений"] and verify()["Фабрика"] and not issued)
end
return "PASS rental UI actual: readiness/flag gates, dynamic fee/gross/net/escorts, explicit rent/cancel/retry, stale/pending, durable 0/1/2 checkpoints, auto sale status only, off-station view, no auto rent, manual stock/upgrade tree preserved both viewports"
`;
let vm=await LuauState.createAsync();
vm.loadstring(read(uiFile),'UI-syntax',true);
let out;try {out=(await vm.loadstring(source,'rental-ui',true)()).join(' ');}catch(e){const n=Number(String(e).match(/:(\\d+):/)?.[1]);console.log(source.split('\\n').slice(n-3,n+2));throw e;}
console.log(out);assert(out.startsWith('PASS '));