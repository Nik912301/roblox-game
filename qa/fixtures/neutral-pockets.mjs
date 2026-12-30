import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));
const base=process.argv[2];if(!base)throw Error('Supply previous release folder');
const current=fileURLToPath(new URL('../..',import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0];
const atlas=read(base+'/src/Shared/Atlas.lua');const old=read(base+'/src/Shared/DebrisField.lua');const next=read(current+'/src/Shared/DebrisField.lua');
const body=s=>s.replace(/^local A=require[^\n]+\n/m,'');const scene=read(current+'/src/Client/Scene.lua');const prev=read(base+'/src/Client/Scene.lua');
const first='    for i,rock in ipairs(rocks[sys.id]) do';const after='    for _,zone in ipairs(A.patrols or {}) do';
const loop=s=>s.slice(s.indexOf(first),s.indexOf(after,s.indexOf(first)));
const collision=read(base+'/src/Server/Obstacles.lua').replace(/^local A=require[^\n]+\nlocal rocks=require[^\n]+\n/,'');
const source=shim+'\nlocal A=(function()\n'+atlas+'\nend)()\nlocal old=(function()\n'+body(old)+'\nend)()\nlocal rocks=(function()\n'+body(next)+'\nend)()\n'+String.raw`
local workspace={Haven={GetChildren=function()return {}end}}
local Enum={Material={Neon=1}}
local Obstacles=(function()
`+collision+String.raw`
end)()
local function lane(p,a,b)
 local axis=b-a;local d=p-a;local t=math.clamp(d:Dot(axis)/axis:Dot(axis),0,1);return (d-axis*t).Magnitude
end
local minimumLane,minimumSite,minimumEnemy=math.huge,math.huge,math.huge;local total=0
for _,id in ipairs({'nacre','thalas','rune'})do
 local sys=A.systems[id];local before,now=old[id],rocks[id];local added=id=='thalas' and 10 or id=='rune' and 9 or 0
 assert(#now==#before+added,'formation count '..id..' '..#now..'/'..#before)
 for i,r in ipairs(before)do local n=now[i];assert((r.pos-n.pos).Magnitude==0 and r.size==n.size and r.kind==n.kind and n.cluster==nil,'old rock changed')end
 local zones=Obstacles.forSystem(sys).space
 for i=#before+1,#now do
  local r=now[i];assert(r.cluster==(id=='thalas' and 'thalasRidge' or 'runeShards'));assert(r.kind==(id=='rune' and 'scrap' or nil))
  assert(r.pos.Magnitude<sys.edge-700-r.size and A.protected(sys,r.pos) and not A.safeLane(sys,r.pos),'not neutral or clear of safe lanes')
  for _,site in pairs(sys.courses)do local clearance=(r.pos-site.pos).Magnitude-r.size;minimumSite=math.min(minimumSite,clearance);assert(clearance>=math.max(site.radius,700))end
  for a,site in ipairs(sys.sites)do for b=1,a-1 do local clearance=lane(r.pos,site.pos,sys.sites[b].pos)-r.size;minimumLane=math.min(minimumLane,clearance);assert(clearance>=390)end end
  for _,zone in ipairs(A.patrols)do if zone.system==id then local clearance=(r.pos-zone.pos).Magnitude-r.size-zone.r;minimumEnemy=math.min(minimumEnemy,clearance);assert(clearance>=1700)end end
  for j=1,i-1 do assert((r.pos-now[j].pos).Magnitude>=r.size+now[j].size+14)end
  local found=0;for _,zone in ipairs(zones)do if zone.kind=='rock' and (zone.pos-r.pos).Magnitude==0 then assert(math.abs(zone.r-r.size*.70)<1e-8);found+=1 end end
  assert(found==1,'missing or duplicate collision');total+=1
 end
end
local function mockRender(rocks,sys,render)
 local calls={};local serial=0;local function new(seed)return {id=seed,step=0}end
 local original=new(2707);local rng=original;local Random={new=new}
 local function stone(p,r,i,kind)rng.step+=1;table.insert(calls,{i=i,seed=rng.id,step=rng.step})end
 render=function()
`+loop(scene)+String.raw`
 end
 render();return original.step,rng==original,calls
end
for _,id in ipairs({'nacre','thalas','rune'})do local count,restored,calls=mockRender(rocks,{id=id});assert(restored and count==#old[id]);for i,row in ipairs(calls)do assert(row.i==i and row.seed==(i<=#old[id] and 2707 or 2707+i))end end
return string.format('PASS %d new neutral rocks (10 natural, 9 scrap), all old positions/radii exact; minimum surface clearance to ordinary route %.1fm, charted site centre %.1fm, pirate envelope %.1fm; 19 matching server obstacles; existing visual RNG remains intact.',total,minimumLane,minimumSite,minimumEnemy)
`;
if(!loop(scene).includes('rock.cluster')||loop(prev)!=='    for i,rock in ipairs(rocks[sys.id]) do stone(rock.pos,rock.size,i,rock.kind) end\n')throw Error('unexpected source loop');
const vm=await LuauState.createAsync();vm.loadstring(next,'DebrisField.lua',true);vm.loadstring(scene,'Scene.lua',true);const report=(await vm.loadstring(source,'neutral-pocket-fixture',true)()).join('\n');console.log(report);vm.destroy();
