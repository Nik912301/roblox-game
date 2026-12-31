// Actual public game prerequisites, candidate text-only Chapter/UI; no new routes.
import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';
import {join,resolve} from 'node:path';import {readFileSync} from 'node:fs';import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]),draft=resolve(process.argv[3]);const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa')]})));
let shim=read(join(root,'qa/fixtures/flight-shim.lua')).replace('--STATION--','');let modules='';
for(const name of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','Atlas','Chapter','Profile']){
 const dir=name==='Profile'?'Server':'Shared';modules+='modules.'+name+'=(function()\n'+read(join(name==='Chapter'?draft:root,'src/'+dir+'/'+name+'.lua'))+'\nend)()\n';}
const oldChapter=read(join(root,'src/Shared/Chapter.lua')),newChapter=read(join(draft,'src/Shared/Chapter.lua'));
// Removing display string values must yield exact same server logic and data.
assert.equal(newChapter.replace(/objective="[^"\n]*"/g,'objective=""'),oldChapter.replace(/objective="[^"\n]*"/g,'objective=""'));
const oldUI=read(join(root,'src/Client/UI.lua')),newUI=read(join(draft,'src/Client/UI.lua'));
const oldNote='((p.rep["Артель"]>=2 and "Артель узнала вас." or "Покажите свидетельства из Садов и Гавани.").." Решение определит способ переписки. Дозор +1.")';
const newNote='"Свидетельства из Садов и Гавани собраны. Выбор определит способ переписки. Дозор +1."';
assert.equal(newUI,oldUI.replace(oldNote,newNote));
const body=`local A,C,P=modules.Atlas,modules.Chapter,modules.Profile
local p=P.new();p.sail=true;p.seen.lab=true;p.seen.jade=true;p.seen.echo=true;p.beacons=#A.beacons
assert(not A.settlementAccess(p) and not A.raidAccess(p) and not C.delivery(p))
local function act(p,id,option)
 local r=C.byId[id];p.system=r.system;local mode=r.site=='port' and 'dock' or 'space';local pos=A.systems[r.system].byId[r.site].pos
 return C.perform(p,mode,pos,r.index*10+option)
end
assert(act(p,'C01',0) and p.chapter2.done.C01 and C.active(p,C.byId.C03))
assert(act(p,'C03',0) and p.chapter2.done.C03 and A.settlementAccess(p) and not A.raidAccess(p))
p.seen.jade=false;assert(not A.settlementAccess(p));p.seen.jade=true
p.rep['Артель']=100;assert(not C.active(p,C.byId.C06) and not act(p,'C06',1),'reputation cannot skip C04+C05')
for _,option in ipairs({3,1,2}) do assert(act(p,'C04',option)) end;assert(p.chapter2.done.C04 and not C.active(p,C.byId.C06))
p.system='nacre';assert(not C.sold(p,{{origin='nacre',count=3}},3));assert(C.sold(p,{{origin='thalas',count=2}},2));assert(C.progress(p,C.byId.C05)=='2/3 т' and not C.active(p,C.byId.C06))
assert(C.sold(p,{{origin='thalas',count=1}},1));assert(p.chapter2.done.C05 and C.active(p,C.byId.C06))
p.rep['Артель']=-5;assert(C.active(p,C.byId.C06),'low reputation does not block actual prerequisites')
assert(act(p,'C02',0) and p.chapter2.done.C02)
for _,choice in ipairs({1,2}) do
 local q=P.read(p);q.rep['Артель']=-5;local watch=q.rep['Дозор'];assert(act(q,'C06',choice) and q.chapter2.done.C06 and q.rep['Дозор']==watch+1)
 assert(q.chapter2.choice==(choice==1 and 'artel' or 'watch'))
 assert(act(q,'C07',0));assert(act(q,'C08',2));assert(act(q,'C08',1));assert(act(q,'C09',0));assert(not C.delivery(q) and not A.raidAccess(q))
 local cash=q.credits;assert(act(q,'C10',0) and q.credits==cash+15 and q.chapter2.done.C10 and C.delivery(q).id=='D1' and A.raidAccess(q))
 assert(act(q,'C10',0) and q.credits==cash+15 and q.credits==200,'duplicate finale or changed chapter reward')
 q.seen.lab=false;assert(not A.raidAccess(q) and C.delivery(q).id=='D1');q.seen.lab=true
 local old=A.raid.enabled;A.raid.enabled=false;assert(not A.raidAccess(q) and C.delivery(q).id=='D1');A.raid.enabled=old
end
assert(string.find(C.byId.C03.objective,'Внешним Верфям',1,true) and not string.find(C.byId.C06.objective,'репутац',1,true) and string.find(C.byId.C10.objective,'условие входа',1,true))
print('PASS text-only C03/C06/C10: real access gates, no reputation shortcut, both branches, total 100 once, actual C05/sections, postal vs gated raid')`;
const source=shim.replace('--MODULES--',()=>modules+'do\n'+body+'\nend');const vm=await LuauState.createAsync();try{
 vm.loadstring(newUI,'candidate UI syntax',true);
 const result=(await vm.loadstring(source,'chapter clarity',true)()).join(' ');console.log(result);assert(result.startsWith('PASS '));
}catch(e){const line=Number(String(e).match(/:(\d+):/)?.[1]);console.log(source.split('\n').slice(line-3,line+2).join('\n'));throw e}finally{vm.destroy()}
