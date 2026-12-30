// Actual First-Light UI source regression. No Studio or network.
import {createRequire} from 'node:module';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {join,dirname,resolve} from 'node:path';
import {readFileSync} from 'node:fs';
import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..'));
const uiFile=process.argv[3]||join(root,'src/Client/UI.lua');
const atlasFile=process.argv[4]||join(root,'src/Shared/Atlas.lua');
const read=f=>readFileSync(f,'utf8').replace(/\r\n/g,'\n');
const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'.local/qa'),join(root,'../../.local/qa'),join(root,'../../../.local/qa')]})));
const shim=read(join(root,'qa/fixtures/gui.lua')),end=shim.indexOf('for _,size in ipairs(');
assert(end>0,'GUI shim boundary');
let source=shim.slice(0,end).replace('SYSTEM_ID','thalas');
// ETA uses the real vector dot product; extend only the local GUI mock.
source=source.replace('if k=="Unit" then local m=a.Magnitude;', 'if k=="Dot" then return function(self,b) return self.X*b.X+self.Y*b.Y+self.Z*b.Z end end\n            if k=="Unit" then local m=a.Magnitude;');
const inputs={POSTALCAMERA:'tests/PostalCamera.lua',ATLAS:'src/Shared/Atlas.lua',CHAPTER:'src/Shared/Chapter.lua',UI:'src/Client/UI.lua'};
for(const [tag,file] of Object.entries(inputs)){
    let value=read(tag==='UI'?uiFile:tag==='ATLAS'?atlasFile:join(root,file));
    if(tag==='CHAPTER')value=value.replace(/^local A=require\([^\n]+\)\n/,'');
    assert.equal(source.split('--'+tag+'--').length,2);source=source.replace('--'+tag+'--',()=>value);
}
source+=`
local function has(item,text)
    if not item.Visible then return false end
    if item.class=="TextLabel" and string.find(item.Text,text,1,true) then return true end
    for _,child in ipairs(item.children) do if has(child,text) then return true end end
    return false
end
for _,size in ipairs({{640,360},{1455,805}}) do
    X,Y=unpack(size) root.AbsoluteSize,root.AbsolutePosition=vec(X,Y),vec(0,0) camera.ViewportSize=vec(X,Y)
    left,right,top,bottom=0,0,58,58
    window.Enabled=false bar.Enabled=false
    profile.system="thalas" profile.ship=1 profile.sail=false profile.ending=nil profile.seen={lab=true,jade=false,echo=false} profile.beacons=0 profile.owned={["1"]=true}
    profile.completed={ore=true} profile.postal={step=0} profile.chapter2.done={} profile.chapter2.tracked=nil
    profile.job=0 profile.progress=0 profile.kills=0 profile.ore=0 profile.cells=0 profile.silk=0
    for _,m in ipairs(A.modules) do profile.level[m.key]=0 end
    s.mode="space" s.pos=Vector3.new(0,0,1200) s.nav="port" s.speed=200 s.vel=Vector3.new(0,0,-200) s.drive="cruise" s.energy=100
    s.safe=true s.zone=nil s.danger=false s.pvp=nil s.rocketAlert=nil s.elitePhase=nil s.target=nil s.pvpTarget=nil
    s.rareEvent=nil s.rareStage=nil s.station=nil s.raid=nil s.mine=0 s.scan=nil s.research=nil s.archiveProgress=nil s.neutralProgress=nil s.speedRelayLeft=nil s.switchIn=nil
    s.civilRelay="Артель 01"
    s.seq+=1 UI.update(s) UI.update(s)
    assert(has(root,"F   Радио: Артель 01") and has(root,"курс сохранится"),"radio hidden by transit phase")
    assert(has(root,"≈ "),"ETA lost")
    assert(not issued,"UI auto-command")
    s.switchIn=5 UI.update(s)
    assert(has(root,"F   Радио: Артель 01") and has(root,"≈ "),"power switch hid radio or ETA")
    s.switchIn=nil s.rocketAlert=3 UI.update(s)
    assert(has(root,"РАКЕТНАЯ ТРЕВОГА") and not has(root,"F   Радио:"),"rocket alert displaced")
    s.rocketAlert=nil s.safe=false UI.update(s)
    assert(not has(root,"F   Радио:") and has(root,"≈ "),"unsafe radio")
    s.safe=true s.rareEvent=2 s.rareStage="return" UI.update(s)
    assert(has(root,"Радиосигнал принят") and not has(root,"F   Радио:"),"rare return displaced")
    s.rareEvent=nil s.rareStage=nil s.nav=nil s.drive=nil s.speed=0 s.vel=Vector3.zero UI.update(s)
    assert(has(root,"F   Связь: Артель 01") and not has(root,"F   Радио:"),"manual prompt lost")
    s.civilRelay=nil UI.update(s)
    assert(not has(root,"F   Связь: Артель 01") and not has(root,"F   Радио:") and not issued)
end
return "PASS civil UI visible F + ETA, manual, power/rocket/unsafe/rare priorities, 640x360 +1455x805"
`;
const vm=await LuauState.createAsync();
try{const out=(await vm.loadstring(source,'civil-radio-ui',true)()).join(' ');console.log(out);assert(out.startsWith('PASS ')&&!out.includes('FAIL'));}finally{vm.destroy()}
