import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync,existsSync} from 'node:fs';import {execFileSync} from 'node:child_process';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));
const base=process.argv[2];if(!base)throw Error('Supply previous release folder');const current=fileURLToPath(new URL('../..',import.meta.url));
const read=(p)=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const chosen=n=>read(existsSync(current+'/'+n)?current+'/'+n:base+'/'+n);
const place=base+'/Perigee-Frontier-Horizons.rbxlx';
const station=execFileSync('python',['-B',base+'/qa/fixtures/station.py',place],{encoding:'utf8',windowsHide:true});
let modules='';
for(const name of ['Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','Combat','World']){
 const dir=['Atlas','Chapter','DebrisField'].includes(name)?'Shared':'Server';
 modules+='modules.'+name+'=(function()\n'+chosen('src/'+dir+'/'+name+'.lua')+'\nend)()\n';
}
const test=String.raw`
local A,P,W,O,field=modules.Atlas,modules.Profile,modules.World,modules.Obstacles,modules.DebrisField
local V=Vector3.new
local function checkGeometry(row)
 local sys=A.systems[row.system];assert(A.protected(sys,row.pos) and not A.near(row.pos,sys))
 assert(row.pos.Magnitude+row.radius<sys.edge)
 local n,closest=0,math.huge
 for _,rock in ipairs(field[row.system]) do
  local gap=(rock.pos-row.pos).Magnitude-rock.size-row.radius
  assert(gap>35,'observation sphere intersects rocks')
  if rock.cluster==row.cluster then n+=1;closest=math.min(closest,gap) end
 end
 assert(n==(row.system=='thalas' and 10 or 9) and closest<600,'not near intended formation')
 for _,zone in ipairs(O.forSystem(sys).space)do assert((zone.pos-row.pos).Magnitude-zone.r-row.radius>20,'observation sphere intersects obstacle') end
 for _,zone in ipairs(A.patrols)do if zone.system==row.system then assert((zone.pos-row.pos).Magnitude>zone.r+1700+row.radius) end end
 for i=0,40 do assert(A.protected(sys,sys.byId.port.pos:Lerp(row.pos,i/40)),'unsafe approach from port') end
 return closest
end
local g1,g2=checkGeometry(A.neutralNotes[1]),checkGeometry(A.neutralNotes[2])
local Http={n=0};function Http:GenerateGUID()self.n+=1;return tostring(self.n)end
local record,db=nil,{}
function db:GetAsync()return copy(record)end
function db:UpdateAsync(_,fn)local r=fn(copy(record));if r then record=copy(r);return copy(record)end end
local services={HttpService=Http,RunService={IsStudio=function()return false end},DataStoreService={GetDataStore=function()return db end}}
game.GetService=function(_,k)return services[k]end;game.GameId=1;game.JobId='neutral-test'
local task={wait=function()end}
local Storage=(function()
--STORAGE--
end)()
local player={UserId=9001};local p=assert(Storage.load(player));p.seen.lab=true;p.seen.jade=true
local initial=p.credits
local function pilot(row,id)
 p.system=row.system
 local w=W.new(row.system);local s=w:add(id,'Observer',p,'test');w:command(s,'launch');s.pos=row.pos;s.vel=Vector3.zero;s.nav=nil;s.dir=V(0,0,-1)
 return w,s
end
local function ticks(w,n)for _=1,n do w:step(1/30)end end
local a,b=A.neutralNotes[1],A.neutralNotes[2]
local w,s=pilot(b,7)
w:command(s,'use');assert(not s.neutralScan and not p.completed[b.receipt] and A.neutralNext(p)==a,'second record before first')
w,s=pilot(a,8)
s.pos=a.pos+V(0,0,500);w:command(s,'use');assert(not s.neutralScan)
s.pos=a.pos;s.vel=V(40,0,0);w:command(s,'use');assert(not s.neutralScan)
s.vel=Vector3.zero;s.nav='port';w:command(s,'use');assert(not s.neutralScan);s.nav=nil
w:command(s,'neutral',1);assert(not p.completed[a.receipt] and not s.neutralScan)
w:command(s,'use');assert(s.neutralScan and w:snapshot(s).neutralProgress==0)
ticks(w,30);assert(w:snapshot(s).neutralProgress>0 and w:snapshot(s).neutralProgress<1)
w:command(s,'use');assert(not p.completed[a.receipt])
s.pos=a.pos+V(0,0,250);ticks(w,1);assert(not s.neutralScan and not w:snapshot(s).neutralProgress)
s.pos=a.pos;s.vel=Vector3.zero;w:command(s,'use');assert(w:snapshot(s).neutralProgress==0)
s.mode='down';s.recover=w.time+4;ticks(w,1);assert(not s.neutralScan)
w,s=pilot(a,9);w:command(s,'use');ticks(w,a.seconds*30+3);assert(w:snapshot(s).neutralProgress==1)
w:command(s,'use');assert(p.completed[a.receipt] and not p.completed[b.receipt] and not s.neutralScan and p.credits==initial)
w:command(s,'use');assert(not s.neutralScan and p.credits==initial)
assert(Storage.save(player,p,true));p=assert(Storage.load(player));assert(p.completed[a.receipt] and A.neutralNext(p)==b and p.credits==initial)
w,s=pilot(b,10);w:command(s,'use');ticks(w,b.seconds*30+3);w:command(s,'use');assert(p.completed[b.receipt] and not A.neutralNext(p) and p.credits==initial)
w:command(s,'use');assert(p.credits==initial and not s.neutralScan)
assert(Storage.save(player,p,true));p=assert(Storage.load(player));local nextRow,done=A.neutralNext(p);assert(not nextRow and done==2 and p.credits==initial)
for _,n in pairs(p.rep) do assert(n==0) end
local broken=copy(p);broken.completed[a.receipt]=nil;local clean=P.read(broken);assert(not clean.completed[b.receipt] and A.neutralNext(clean)==a)
print(string.format('PASS two stationary scans, early/wrong-system/forged/fast/nav rejection, interruption/death restart, no cash or reputation, fake durable Storage rejoin, replay no-op, sphere clearance %.1f/%.1fm and protected approaches',g1,g2))
`;

const vm=await LuauState.createAsync();
for(const name of ['src/Shared/Atlas.lua','src/Server/Profile.lua','src/Server/World.lua','src/Client/UI.lua'])vm.loadstring(chosen(name),name,true);
const shim=read(base+'/qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station);
const source=shim.replace('--MODULES--',()=>modules+'do\n'+test.replace('--STORAGE--',()=>chosen('src/Server/Storage.lua'))+'\nend');
console.log((await vm.loadstring(source,'neutral-notes-server',true)()).join('\n'));vm.destroy();

const probe=String.raw`
        if profile.system=="thalas" and (cases==1 or (X==640 and Y==360 and kind=="none")) then
            local priorPos,priorSpeed,priorNav=s.pos,s.speed,s.nav
            local first,second=A.neutralNotes[1],A.neutralNotes[2]
            profile.completed[first.receipt],profile.completed[second.receipt]=nil,nil
            issued,index=nil,nil
            UI.toggleGuide()
            assert(verify()["Пыль и следы  0/2"])()
            local choices=verify()
            assert(hasLesson(root,first.clue) and not hasLesson(root,first.lore) and not hasLesson(root,second.lore))
            assert(choices["Показать ориентир"])()
            assert(not UI.isMap() and not issued,"local marker sent action")
            s.pos,s.speed,s.nav=first.pos,0,nil;s.neutralProgress=.5
            UI.update(s)
            assert(hasLesson(root,"Пыль и следы 0/2  •  "..A.systems.thalas.name))
            assert(hasLesson(root,"Наблюдение   50%"),"neutral scan hidden")
            s.neutralProgress=1;UI.update(s);assert(hasLesson(root,"F   Сохранить наблюдение"))
            UI.toggleGuide();assert(verify()["Пыль и следы  0/2"])()
            profile.completed[first.receipt]=true;s.neutralProgress=nil;s.seq+=1;UI.update(s)
            assert(hasLesson(root,first.lore) and hasLesson(root,second.clue) and not hasLesson(root,second.lore))
            assert(not verify()["Показать ориентир"],"wrong-system local marker")
            profile.completed[second.receipt]=true;s.seq+=1;UI.update(s);assert(hasLesson(root,second.lore))
            assert(not verify()["Показать ориентир"] and not issued,"completed survey has action")
            assert(not hasLesson(root,"Пыль и следы 1/2  •  "..A.systems.rune.name))
            UI.toggleMap();profile.completed[first.receipt],profile.completed[second.receipt]=nil,nil
            s.pos,s.speed,s.nav=priorPos,priorSpeed,priorNav;s.seq+=1;UI.update(s);UI.toggleMap()
        end
`;

const uivm=await LuauState.createAsync();
let gui=chosen('qa/fixtures/gui.lua').replace('SYSTEM_ID','thalas');
const insert=(source,tag,value)=>{if(source.split(tag).length!==2)throw Error('Missing fixture marker '+tag);return source.replace(tag,()=>value)};
for(const [tag,n] of Object.entries({POSTALCAMERA:'tests/PostalCamera.lua',ATLAS:'src/Shared/Atlas.lua',CHAPTER:'src/Shared/Chapter.lua',UI:'src/Client/UI.lua',SURVEYUI:'tests/SurveyUI.lua',POSTALUI:'tests/PostalUI.lua'})){
 const content=chosen(n); const body=tag==='CHAPTER'?content.replace(/^local A=require\([^\n]+\)\n/,''):content;
 gui=insert(gui,'--'+tag+'--',body);
}
gui=insert(gui,'            if k=="Unit" then local m=a.Magnitude;','            if k=="Dot" then return function(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end end\n            if k=="Unit" then local m=a.Magnitude;');
gui=insert(gui,'        -- Rare-event map is optional; a course is sent only after clicking.',probe+'        -- Rare-event map is optional; a course is sent only after clicking.');
console.log((await uivm.loadstring(gui,'neutral-notes-ui',true)()).join('\n'));uivm.destroy();
