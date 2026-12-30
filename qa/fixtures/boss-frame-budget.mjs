import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const old=read(base+'/src/Client/Pilot.client.lua'),next=read(current+'/src/Client/Pilot.client.lua');
const style=s=>s.slice(s.indexOf('local bossVisual='),s.indexOf('local function vessel'));
const visible=s=>s.slice(s.indexOf('local visibilityFar='),s.indexOf('local hullStep'));
if(old.replace(visible(old),'')!==next.replace(visible(next),''))throw Error('outside visibility changed');
const shim=String.raw`
local mt={}
local function col(r,g,b)return setmetatable({R=r,G=g,B=b},mt)end
mt.__index=mt
function mt:Lerp(b,u)return col(self.R+(b.R-self.R)*u,self.G+(b.G-self.G)*u,self.B+(b.B-self.B)*u)end
function mt.__eq(a,b)return a.R==b.R and a.G==b.G and a.B==b.B end
local Color3={fromRGB=function(r,g,b)return col(r/255,g/255,b/255)end}
local phaseWrites,localWrites,order=0,0,{}
local function proxy(data)
 return setmetatable({},{__index=data,__newindex=function(_,k,v)
 if k=="Color" or k=="Transparency" then phaseWrites+=1;table.insert(order,"phase")
 elseif k=="LocalTransparencyModifier" then localWrites+=1;table.insert(order,"local")end
 data[k]=v
 end})
end
local M={damageVisible=function(d,on)d.visible=on end}
`;
const tail=String.raw`
local parts={};local boss={fade=1,alpha=1,parts=parts,bossLights={},lights={},trails={{Enabled=true}},damage={},glow={OutlineTransparency=0},outline=0,bossPhase="shield"}
for i=1,6 do local p=proxy({Color=bossVisual.shield.color,Transparency=.14,LocalTransparencyModifier=0});parts[i]=p;boss.bossLights[i]=p end
local normal={fade=1,alpha=1,parts={proxy({LocalTransparencyModifier=0})},lights={},trails={{Enabled=true}},damage={},glow={OutlineTransparency=0},outline=0}
local a,b,metrics={},{},{}
local function fmt(n)return string.format("%.9f",n)end
local function step(phase,d)
 boss.bossPhase=phase;order={}
 visibility(boss,1/60,d);visibility(normal,1/60,d)
 assert(boss.alpha==normal.alpha and boss.glow.OutlineTransparency==normal.glow.OutlineTransparency and boss.damage.visible==normal.damage.visible and boss.trails[1].Enabled==normal.trails[1].Enabled)
 local p=parts[1];table.insert(a,{r=p.Color.R,g=p.Color.G,b=p.Color.B,t=p.Transparency,alpha=boss.alpha})
 table.insert(b,table.concat({fmt(boss.alpha),fmt(boss.glow.OutlineTransparency),tostring(boss.damage.visible),tostring(boss.trails[1].Enabled),fmt(p.LocalTransparencyModifier)},"|"))
end
local function range(name,phase,d,n)
 local start=phaseWrites;for i=1,n do step(phase,d)end
 metrics[name]=phaseWrites-start
end
range("initialStable","shield",500,120)
range("visibleChange","weak",500,150)
range("visibleStable","weak",500,120)
range("hidden","recover",3100,120)
range("hiddenPhase","shield",3100,120)
local start=phaseWrites;step("recover",2600);metrics.returnWrites=phaseWrites-start
local returnTarget=parts[1].Color==bossVisual.recover.color and parts[1].Transparency==bossVisual.recover.opacity
local priorLocal=false;local goodOrder=true
for _,k in ipairs(order)do if k=="local" then priorLocal=true elseif priorLocal then goodOrder=false end end
range("restable","recover",2600,150)
return {phaseWrites=phaseWrites,metrics=metrics,phases=a,visibility=table.concat(b,"\n"),returnTarget=returnTarget,goodOrder=goodOrder}
`;
const fixture=s=>shim+style(s)+visible(s)+tail;const vm=await LuauState.createAsync();vm.loadstring(next,'Pilot.client.lua',true);
const a=(await vm.loadstring(fixture(old),'before',true)())[0],b=(await vm.loadstring(fixture(next),'after',true)())[0];
if(a.get('visibility')!==b.get('visibility'))throw Error('visibility changed');
const am=a.get('metrics'),bm=b.get('metrics');for(const k of ['initialStable','visibleStable','hidden','hiddenPhase','restable'])if(am.get(k)<=0||bm.get(k)!==0)throw Error(k+' writes '+bm.get(k));
if(!b.get('returnTarget')||!b.get('goodOrder')||bm.get('returnWrites')!==12)throw Error('return state');
const x=a.get('phases'),y=b.get('phases');let err=0;for(let i=1;i<=390;i++){const p=x.get(i),q=y.get(i);for(const k of ['r','g','b','t'])err=Math.max(err,Math.abs(p.get(k)-q.get(k)))}
if(err>1/255+.00001)throw Error('visible interpolation difference '+err);
const report='PASS exact visibility/outline/trails/vapour/local alpha. 60fps mock property writes: old/new initial stable '+am.get('initialStable')+'/'+bm.get('initialStable')+', phase change '+am.get('visibleChange')+'/'+bm.get('visibleChange')+', settled '+am.get('visibleStable')+'/'+bm.get('visibleStable')+', hidden '+am.get('hidden')+'/'+bm.get('hidden')+', hidden phase change '+am.get('hiddenPhase')+'/'+bm.get('hiddenPhase')+', reappearance '+am.get('returnWrites')+'/'+bm.get('returnWrites')+' with target set before local transparency, restable '+am.get('restable')+'/'+bm.get('restable')+'. Visible phase interpolation maximum color/opacity error '+err.toFixed(7)+'. Pilot compile PASS.';
console.log(report);vm.destroy();
