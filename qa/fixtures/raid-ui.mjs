// Portable source-based mock UI checks. No Studio, network, or DataStore.
// Default root: parent of qa. Optional [candidate root] [Atlas source override].
import {createRequire} from 'node:module';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {join,dirname,resolve} from 'node:path';
import {readFileSync} from 'node:fs';
import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..'));
const atlasFile=resolve(process.argv[3]||join(root,'src/Shared/Atlas.lua'));
const read=file=>readFileSync(join(root,file),'utf8').replace(/\r\n/g,'\n');
const atlas=readFileSync(atlasFile,'utf8').replace(/\r\n/g,'\n');
const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'.local/qa'),join(root,'../../.local/qa')]})));
const shim=read('qa/fixtures/gui.lua');
const end=shim.indexOf('for _,size in ipairs(');
assert(end>0,'GUI shim boundary');
function insert(src,tag,value){
  assert.equal(src.split('--'+tag+'--').length,2,'Expected one '+tag+' insertion');
  return src.replace('--'+tag+'--',()=>value);
}
for (const enabled of [false,true]) {
  const setFlag=(src,pattern)=>{assert.equal([...src.matchAll(pattern)].length,1,'raid flag locator');return src.replace(pattern,(_,prefix)=>prefix+String(enabled));};
  let actualAtlas=setFlag(atlas,/(raid\s*=\s*\{\s*\r?\n\s*enabled=)(?:true|false)(?=,id="cinderReach")/g);
  actualAtlas=setFlag(actualAtlas,/(arena=\{enabled=)(?:true|false)(?=,id="cinderContest")/g);
  let source=shim.slice(0,end).replace('SYSTEM_ID','nacre');
  source=insert(source,'POSTALCAMERA',read('tests/PostalCamera.lua'));
  source=insert(source,'ATLAS',actualAtlas);
  source=insert(source,'CHAPTER',read('src/Shared/Chapter.lua').replace(/^local A=require\([^\n]+\)\n/,''));
  source=insert(source,'UI',read('src/Client/UI.lua'));
  source+='\nlocal RaidRules=(function()\n'+read('src/Shared/PilotRaidRules.lua')+'\nend)()\n';
  source+="local function has(item,text)\n    if not item.Visible then return false end\n    if item.class==\"TextLabel\" and string.find(item.Text,text,1,true) then return true end\n    for _,child in ipairs(item.children) do if has(child,text) then return true end end\n    return false\nend\nlocal function reset() issued,index=nil,nil end\nfor _,size in ipairs({{640,360},{1455,805}}) do\n    X,Y=unpack(size)\n    root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0)\n    camera.ViewportSize=vec(X,Y)\n    left,right,top,bottom=0,0,58,200\n    window.Enabled=false bar.Enabled=false\n    s.mode=\"dock\" s.raid=nil s.seq+=1 UI.update(s) UI.render(camera,{}) UI.update(s)\n    profile.system=\"nacre\" profile.sail=true profile.ending=true\n    profile.chapter2.done.C10=true\n    s.mode=\"space\" s.pos=A.raid.entry.pos s.seq+=1 s.safe=true s.raid=nil\n    s.raidPortal=true s.raidAvailable=true s.raidEnterReady=true\n    local enabled=A.raid.enabled\n    UI.update(s)\n    local buttons=verify()\n    if not enabled then\n        assert(not A.systems[A.raid.system] and not A.systems.nacre.byId.raidGate)\n        assert(not buttons[\"Рейд / вход\"] and not has(root,\"Первый рейд\"))\n        UI.toggleMap()\n        buttons=verify() assert(not buttons[\"10\"],\"disabled gate visible\")\n        UI.toggleMap() reset()\n        continue\n    end\n    assert(A.systems.nacre.byId.raidGate.index==10 and A.raidAccess(profile))\n    profile.chapter2.done.C10=nil\n    assert(not A.raidAccess(profile),\"C10 gate bypass\")\n    s.raidAvailable=false s.raidEnterReady=false UI.update(s)\n    buttons=verify() assert(buttons[\"Рейд / вход\"])()\n    buttons=verify() assert(not buttons[\"Подтвердить вход\"] and not issued,\"locked gate can confirm\")\n    UI.toggleMap()\n    profile.chapter2.done.C10=true s.raidAvailable=true s.raidEnterReady=true UI.update(s) reset()\n    buttons=verify() assert(buttons[\"Рейд / вход\"])()\n    buttons=verify() assert(not issued and buttons[\"Подтвердить вход\"])\n    buttons[\"Подтвердить вход\"]() assert(issued==\"raidEnter\" and index==1) reset()\n    UI.toggleMap()\n    buttons=verify() assert(buttons[\"10\"],\"missing tenth site\") UI.toggleMap() reset()\n    profile.system=A.raid.system\n    s.mode=\"dock\" s.seq+=1 s.pos=Vector3.zero s.raidPortal=nil\n    s.raid={sold=0,cap=RaidRules.containerCount,purse=RaidRules.purse,optIn=true,held={2},markers={},pending=false,blueprint=false,arenaCanLeave=true,status=\"cargo\"}\n    UI.update(s)\n    buttons=verify() assert(buttons[\"Продать контейнер  •  +150 кр.\"] and not buttons[\"Рынок\"])\n    buttons[\"Продать контейнер  •  +150 кр.\"]() assert(issued==\"raidSell\" and index==2) reset()\n    s.raid.pending=true UI.update(s) buttons=verify() assert(not buttons[\"Продать контейнер  •  +150 кр.\"] and has(root,\"Подтверждение продажи\"))\n    s.raid.held={} s.raid.sold=1 s.raid.blueprint=true s.raid.pending=false UI.update(s)\n    buttons=verify() assert(has(root,\"Чертёж открыт\") and not buttons[\"Продать контейнер  •  +150 кр.\"])\n    s.mode=\"space\" s.seq+=1 s.raid.optIn=false s.raid.arenaCanJoin=true s.raid.arenaCanLeave=false UI.update(s)\n    buttons=verify() assert(buttons[\"Рейд / согласие\"])()\n    buttons=verify() assert(not issued and buttons[\"Согласен: участвовать в рейде\"])\n    buttons[\"Согласен: участвовать в рейде\"]() assert(issued==\"raidArena\" and index==1) reset()\n    s.raid.optIn=true s.raid.arenaCanJoin=false s.raid.markers={{id=\"test:3\",index=3,pos=Vector3.new(10,0,0)}}\n    UI.update(s)\n    buttons=verify() assert(buttons[\"Забрать груз\"])()\n    assert(issued==\"raidPick\" and index==3) reset()\n    s.raid.held={3} UI.update(s)\n    buttons=verify() assert(not buttons[\"Забрать груз\"])\nend\nreturn \"PASS raid UI \"..(A.raid.enabled and \"enabled: explicit portal/PvP/collect/sale; C10/pending; 10 map rows\" or \"disabled: no gate/UI\")..\" 640x360,1455x805\"\n";
  const vm=await LuauState.createAsync();
  const result=await vm.loadstring(source,'raid-ui-'+enabled,true)();
  const out=result.join(' ');
  console.log(out);assert(out.startsWith('PASS ')&&!out.includes('FAIL'));
}

