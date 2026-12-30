import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=process.argv[2];if(!base)throw Error("Supply previous release folder");const current=fileURLToPath(new URL("../..",import.meta.url));const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const prior=read(base+'/src/Client/Scene.lua');const next=read(current+'/src/Client/Scene.lua');const slice=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));const trim=s=>s.replace(slice(s,'-- The background shell','-- Paint only the existing client-only laboratory surfaces'),'').replace(slice(s,'local sceneId,sceneSurface','local personal=Instance.new'),'');if(trim(prior)!==trim(next))throw Error('changes outside backdrop/transition');
const shim=read(base+'/qa/fixtures/flight-shim.lua').split('local Random=')[0]+String.raw`
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local function rgb(r,g,b)return v(r,g,b)end
local neon="Neon";local dark=rgb(33,43,66)
local nebulaPalettes={nacre={rgb(61,131,196),rgb(158,82,196)},thalas={rgb(43,134,148),rgb(93,169,123)},rune={rgb(104,67,170),rgb(192,97,128)}}
local function sig(v)return string.format("%.8f,%.8f,%.8f",v.X,v.Y,v.Z)end
local function folder(name)return {Name=name,parts={},Parent=nil}end
local workspace={}
local function scene()
 local sceneLight={};local Light={};local skybox=folder("Stars");local space=skybox;local sectors={};local nebulaClouds={};local ground=folder("Frost");local caldera;local Scene={};local A={systems={nacre={id="nacre",peaceful=false},thalas={id="thalas",peaceful=true},rune={id="rune",peaceful=false}}}
 local function sector(sys)local f=folder(sys.id);sectors[sys.id]=f;return f end
 local function buildCaldera()caldera=folder("Caldera")end
 local function retintHaven(id)end
 local state,calls,frames,imgWrites=2707,0,0,0
 local function rand(a,b)state=(state*16807)%2147483647;calls+=1;return a+(b-a)*state/2147483647 end
 local Instance={new=function(class)local o={ClassName=class};table.insert(sceneLight,o);return o end}
 local function ball(parent,pos,d,col,material)
  local data={CFrame=C(pos),Size=V(d,d,d),Color=col,Material=material or "Metal",Transparency=0,Anchored=true,CanCollide=false,CanQuery=false,CanTouch=false,CastShadow=false}
  local p=setmetatable({},{__index=data,__newindex=function(_,k,v)if k=="CFrame" then frames+=1 end;data[k]=v end});table.insert(parent.parts,p);return p
 end
 local M={glow=function(obj,size,color,opacity,texture)
  local data={size=size,ImageColor3=color,ImageTransparency=opacity,texture=texture,Rotation=0}
  local image=setmetatable({},{__index=data,__newindex=function(_,k,v)if k=="ImageColor3" or k=="ImageTransparency" then imgWrites+=1 end;data[k]=v end});obj.glow=image;return image
 end}
`;
const tail=String.raw`
 backdrop()
 local function lightsig()return table.concat({Light.ClockTime,Light.Brightness,sig(Light.Ambient),sig(Light.OutdoorAmbient),sig(Light.ColorShift_Top),sig(Light.FogColor),Light.FogStart,Light.FogEnd,sceneLight[1].StarCount,sceneLight[2].Intensity,sceneLight[2].Threshold},":")end
 local initialLight=lightsig();local function positions()local out={};for i=1,52 do table.insert(out,sig(skybox.parts[i].CFrame.Position))end;return table.concat(out,"\n")end
 local function cloudDesign()local out={};for i=1,52 do local p=skybox.parts[i];table.insert(out,sig(p.glow.ImageColor3)..":"..p.glow.ImageTransparency..":"..p.glow.size..":"..p.glow.Rotation)end;return table.concat(out,"\n")end
 local pos0,design0=positions(),cloudDesign();local stars={};local glows,near=0,0;local minRadius=math.huge
 assert(#skybox.parts==277 and #sceneLight==2 and #nebulaClouds==52)
 local cloudR={};for i,p in ipairs(skybox.parts)do
  assert(p.Anchored and not p.CanCollide and not p.CanQuery and not p.CanTouch and not p.CastShadow)
  if p.glow then glows+=1 end
  local radius=p.CFrame.Position.Magnitude;minRadius=math.min(minRadius,radius)
  if i<=52 then cloudR[i]=radius else
   local q=i-52;if radius<21800 or (q%10==1 and p.Size.X<13)then near+=1 end
   stars[q]={pos=sig(p.CFrame.Position),size=p.Size.X,glow=p.glow~=nil,radius=radius,direction=sig(p.CFrame.Position.Unit)}
  end
 end
 assert(glows==89)
 Scene.setLocation("nacre",false);local sceneN=positions();assert(sceneN==pos0 and cloudDesign()==design0)
 local nw=frames;local ni=imgWrites;Scene.setLocation("nacre",false);Scene.setLocation("nacre",true);Scene.setLocation("nacre",false);assert(frames==nw and imgWrites==ni)
 Scene.setLocation("thalas",false);local tpos,tdesign=positions(),cloudDesign();local tw=frames;local ti=imgWrites
 for i=1,52 do assert(math.abs(skybox.parts[i].CFrame.Position.Magnitude-cloudR[i])<1e-6)end
 Scene.setLocation("thalas",true);Scene.setLocation("thalas",false);assert(frames==tw and imgWrites==ti)
 Scene.setLocation("rune",false);local rpos,rdesign=positions(),cloudDesign();local rw=frames;local ri=imgWrites
 for i=1,52 do assert(math.abs(skybox.parts[i].CFrame.Position.Magnitude-cloudR[i])<1e-6)end
 Scene.setLocation("rune",true);Scene.setLocation("rune",false);assert(frames==rw and imgWrites==ri)
 Scene.setLocation("nacre",false);assert(positions()==pos0 and cloudDesign()==design0)
 return {calls=calls,state=state,light=initialLight,stars=stars,pos0=pos0,tpos=tpos,rpos=rpos,tdesign=tdesign,rdesign=rdesign,frames=frames,glows=glows,minRadius=minRadius}
end
return scene()
`;
const fixture=s=>shim+slice(s,'-- The background shell','-- Paint only the existing client-only laboratory surfaces')+slice(s,'local sceneId,sceneSurface','local personal=Instance.new')+tail;
const vm=await LuauState.createAsync();vm.loadstring(next,'Scene.lua',true);const a=(await vm.loadstring(fixture(prior),'before',true)())[0];const b=(await vm.loadstring(fixture(next),'after',true)())[0];for(const k of ['calls','state','light','pos0','glows'])if(a.get(k)!==b.get(k))throw Error(k+' changed');if(!(b.get('minRadius')>20500-1e-6&&b.get('minRadius')>16500+4000-1e-6))throw Error('shell inside flight volume');if(b.get('pos0')===b.get('tpos')||b.get('pos0')===b.get('rpos')||b.get('tpos')===b.get('rpos'))throw Error('same topology');let changed=0;const aa=a.get('stars'),bb=b.get('stars');for(let i=1;i<=225;i++){const x=aa.get(i),y=bb.get(i);if(x.get('direction')!==y.get('direction')||x.get('glow')!==y.get('glow'))throw Error('star direction/glow');if(x.get('pos')!==y.get('pos')||x.get('size')!==y.get('size')){changed++;if(i%10!==1||y.get('glow')||y.get('radius')<20500||y.get('radius')>22500||y.get('size')>=x.get('size'))throw Error('unexpected depth star');}}
if(changed!==23||b.get('frames')!==156)throw Error('count/reposition '+changed+'/'+b.get('frames'));const report='PASS 277 existing parts (52 clouds + 225 stars), 89 existing images, '+a.get('calls')+' RNG calls/state exact, all initial lighting identical; 23 small non-glow depth stars at 20.5–22.5km beyond 16.5km edge, direction/gates unchanged; three distinct cloud arrangements preserve all 52 original radii, original Nacre exact on return, 52 moves per actual region cut and zero same-region writes; Scene compile PASS.';console.log(report);vm.destroy();
