// Actual current dock UI; no network, server or Studio. Quotes from Atlas.
import {createRequire} from 'node:module';import {readFileSync} from 'node:fs';import {resolve,dirname,join} from 'node:path';import {fileURLToPath,pathToFileURL} from 'node:url';import {strict as assert} from 'node:assert';
const base=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..'));const ui=process.argv[3]||join(base,'src/Client/UI.lua');
const require=createRequire(join(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=f=>readFileSync(f,'utf8').replace(/\r\n/g,'\n');
const shim=read(join(base,'qa/fixtures/gui.lua'));
let source=shim.slice(0,shim.indexOf('for _,size in ipairs(')).replace('SYSTEM_ID','nacre');
for(const [tag,file] of Object.entries({POSTALCAMERA:'tests/PostalCamera.lua',ATLAS:'src/Shared/Atlas.lua',CHAPTER:'src/Shared/Chapter.lua',UI:'src/Client/UI.lua'})){
 let value=read(tag==='UI'?ui:join(base,file));if(tag==='CHAPTER')value=value.replace(/^local A=require[^\n]+\n/,'');assert.equal(source.split('--'+tag+'--').length,2);source=source.replace('--'+tag+'--',()=>value);
}
source=source.replace('--TREE_MODULES--',()=>['UpgradeTree','SettlementRules','UpgradeIcons'].map(name=>'game.ReplicatedStorage.Perigee.'+name+'=(function()\n'+read(join(base,'src',name==='UpgradeIcons'?'Client':'Shared',name+'.lua'))+'\nend)()').join('\n'));
source+=String.raw`
local function has(item,text)
 if not item.Visible then return false end
 if item.class=="TextLabel" and string.find(item.Text,text,1,true) then return true end
 for _,child in ipairs(item.children) do if has(child,text) then return true end end
 return false
end
local function offer()
 local unit,n=A.purchase(profile,"cells",true,s.now)
 return n.."т • "..unit*n,n,unit
end
for _,size in ipairs({{640,360},{1455,805}}) do
 X,Y=unpack(size) root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0) camera.ViewportSize=vec(X,Y)
 left,top,right,bottom=0,58,math.min(412,X*.45),math.min(305,Y*.61)
 window.Enabled=true bar.Enabled=true
 window.AbsoluteSize=vec(right-left,bottom-top-42) window.AbsolutePosition=vec(left,top)
 bar.AbsoluteSize=vec(right-left,42) bar.AbsolutePosition=vec(left,bottom-42)
 profile.system="nacre" profile.ship=1 profile.sail=false profile.ending=nil profile.seen={lab=false,jade=false,echo=false} profile.beacons=0 profile.owned={["1"]=true}
 profile.completed={} profile.postal={step=0} profile.chapter2.done={} profile.chapter2.tracked=nil
 profile.job=A.jobIndex.ore profile.progress=0 profile.kills=0 profile.ore=0 profile.cells=0 profile.silk=0 profile.credits=100
 profile.lots={cells={},silk={},ore={}}
 for _,m in ipairs(A.modules) do profile.level[m.key]=0 end
 s.mode="dock" s.pos=Vector3.zero s.nav=nil s.speed=0 s.safe=true s.station=nil s.raid=nil s.now=3600
 s.seq+=1 UI.update(s) UI.render(camera,{}) UI.update(s)
 dockTab("Рынок")
 local title,n,unit=offer();assert(n>1 and n*unit>unit)
 local b=verify()
 assert(has(root,"итог кр.") and b[title],"unit price shown instead of actual batch debit")
 assert(not b["Всё • "..unit] and not b["Продать 0"])
 local fill=b[title]
 fill() assert(issued=="fill" and index==A.marketQuote(profile,2,s.now)) issued,index=nil,nil
 -- Same price class / phase, changed wallet means the displayed quantity is stale.
 profile.credits=unit
 fill() assert(not issued,"stale whole-wallet fill dispatched")
 local changed,newN=offer();assert(newN==1 and changed~=title)
 b=verify() assert(b[changed] and not b[title]);b[changed]() assert(issued=="fill") issued,index=nil,nil
 profile.credits=0 s.seq+=1 UI.update(s)
 assert(has(root,"Нет средств") and not verify()["Купить 1 • "..unit])
 profile.credits=500 profile.cells=A.stats(profile).hold s.seq+=1 UI.update(s)
 assert(has(root,"Трюм заполнен") and not verify()["Купить 1 • "..unit])
 local total=A.saleQuote(profile,"cells",s.now)
 local sale=assert(verify()["Продать "..total]);sale() assert(issued=="sellGoods" and index==A.saleArgument(profile,2,s.now)) issued,index=nil,nil
 profile.cells-=1 sale() assert(not issued,"stale displayed sale dispatched")
 assert(verify()["Продать "..A.saleQuote(profile,"cells",s.now)])
 profile.cells=0 s.seq+=1 UI.update(s)
 assert(not verify()["Продать 0"] and has(root,"Нет товара"))
 verify()["Назад"]() assert(verify()["База"] and not issued)
 fill() assert(not issued,"old market callback after back")
 -- Repair existing quote remains paid and exact; no new route/action.
 s.hp=A.stats(profile).hp-11 s.armor=A.stats(profile).armor profile.credits=5 s.seq+=1 UI.update(s)
 local repair=assert(verify()["Частичный ремонт 5/11 кр.   •   1 кр./HP"])
 repair() assert(issued=="repair" and index==5) issued,index=nil,nil
end
return "PASS market UI actual: quantity+total, stale fill/sale, no funds/full/empty, back, exact partial repair, 640x360 and 1455x805"
`;
const vm=await LuauState.createAsync();const out=(await vm.loadstring(source,'market-quote-clarity',true)()).join(' ');vm.destroy();assert(out.startsWith('PASS'));console.log(out);
