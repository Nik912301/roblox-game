import {createRequire} from 'node:module';import {pathToFileURL,fileURLToPath} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const base=fileURLToPath(new URL("../..",import.meta.url));const previous=process.argv[2];const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const old=previous&&read(previous+'/src/Client/UI.lua');const next=read(base+'/src/Client/UI.lua');const extract=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));const getContactBlock=s=>extract(s,'    for _,e in ipairs(contacts) do\n        local dist=(e.pos-s.pos).Magnitude','\nend\nreturn UI');
const head=String.raw`
local ice,red,ink,bold,center="ice","red","ink","bold","center"
local function off(x,y)return {X=x,Y=y}end
local function point(x,y,z)return setmetatable({x=x,y=y,z=z},{__sub=function(a,b)return point(a.x-b.x,a.y-b.y,a.z-b.z)end,__index=function(o,k)if k=="Magnitude" then return math.sqrt(o.x*o.x+o.y*o.y+o.z*o.z) end end})end
local function scene()
 local markers,dots,dotRoles={},{},{}
 local flight={};local hud={radar={},aim={},focus={},range={}};local A={range=1000,ships={{rockets=0}},enemies={}}
 local Players={LocalPlayer={UserId=99}};local scale={Scale=1};local guiCount=0;local shapeWrites=0
 local function instance()
  guiCount+=1;local data={}
  return setmetatable({},{__index=data,__newindex=function(_,k,v)data[k]=v;if k=="Size" or k=="Rotation" then shapeWrites+=1 end end})
 end
 local function box(parent,x,y,w,h,color,alpha)local f=instance();f.Parent=parent;f.Position=off(x,y);f.Size=off(w,h);f.BackgroundColor3=color;f.BackgroundTransparency=alpha;return f end
 local function label(parent,x,y,w,h,txt,fs,color,weight,align)local l=instance();l.Text=txt;l.Position=off(x,y);l.Size=off(w,h);return l end
 local Instance={new=function()return instance()end}
 local cam={WorldToViewportPoint=function(_,p)if p.y>500 then return {X=1800,Y=300,Z=20}end;return {X=580,Y=330,Z=20} end}
 local function shape(m) if not m or not m.icon then return "" end;return m.icon.Size.X..":"..m.icon.Size.Y..":"..m.icon.Rotation end
`;
const tail=String.raw`
 local function snapshot(target,pvpTarget,mode)
  return {mode=mode or "space",p={ship=1},pos=point(0,0,0),target=target,pvpTarget=pvpTarget,lock=0,track=false}
 end
 local function contact(id,ship,courier,dist,mode,offscreen)
  return {id=id,ship=ship,courier=courier,pos=point(dist,offscreen and 600 or 0,0),name="Pilot",mode=mode or "space",state="Контакт",hp=50,armor=0,shield=10}
 end
 local contacts={contact("p1",2,false,500),contact(2,nil,false,500),contact("cargo",4,true,500),contact("p2",1,false,1200),contact("p3",1,false,2050),contact("p4",1,false,200,"surface"),contact("p99",1,false,300),contact("p5",1,false,300,"space",true)}
 local function result()
  local v={};for _,id in ipairs({"p1",2,"cargo","p2","p3","p4","p99","p5"})do
   local m=markers[id];local d=dots[id];table.insert(v,tostring(id)..":"..tostring(m and m.f.Visible==true or false)..":"..tostring(d and d.Visible==true or false)..":"..tostring(m and m.name.Text or "")..":"..tostring(m and m.stroke.Transparency or ""))
  end;return table.concat(v,"\n")
 end
 draw(snapshot(),contacts);local first=result();local created=guiCount;local writes=shapeWrites;draw(snapshot(),contacts);assert(guiCount==created)
 local stable=shapeWrites==writes
 draw(snapshot(2),contacts);local selected=result();local hidden=markers["p1"].name.Text=="" and markers.cargo.name.Text==""
 -- Existing explicit PvP targeting remains visible and red.
 draw(snapshot(nil,"p1"),contacts);local pvp=result();assert(markers.p1.stroke.Color==red)
 return {first=first,selected=selected,pvp=pvp,created=created,stable=stable,hidden=hidden,player=shape(markers.p1),npc=shape(markers[2]),courier=shape(markers.cargo),dotPlayer=dots.p1.Size.X..":"..dots.p1.Size.Y..":"..tostring(dots.p1.Rotation),dotNPC=dots[2].Size.X..":"..dots[2].Size.Y..":"..tostring(dots[2].Rotation),dotCourier=dots.cargo.Size.X..":"..dots.cargo.Size.Y..":"..tostring(dots.cargo.Rotation)}
end
return scene()
`;
const fixture=(s,isNew)=>head+extract(s,isNew?'-- Existing contact information gets a non-colour cue':'local function mark(id','function UI.render(cam,contacts)')+'\nlocal function draw(s,contacts)\n local w,h=1160,660\n for _,m in pairs(markers)do m.f.Visible=false end;for _,d in pairs(dots)do d.Visible=false end\n local function blip(id,pos,color,role)\n if not dots[id] then dots[id]=box(hud.radar,0,0,6,6,color) end\n '+(isNew?'local dx,dy=contactDot(id,dots[id],role);dots[id].Position=off(71+dx,71+dy)':'dots[id].Position=off(71,71)')+'\n dots[id].BackgroundColor3=color;dots[id].Visible=true\n end\n'+getContactBlock(s)+'\nend\n'+tail;
const vm=await LuauState.createAsync();vm.loadstring(next,'UI.lua',true);const a=old&&(await vm.loadstring(fixture(old,false),'old-contact-fixture',true)())[0];const b=(await vm.loadstring(fixture(next,true),'new-contact-fixture',true)())[0];for(const k of ['first','selected','pvp','created','hidden'])if(a&&a.get(k)!==b.get(k))throw Error(k+' changed');if(b.get('created')!==21||!b.get('hidden'))throw Error('contact visibility/instance count changed');if(!b.get('stable'))throw Error('shape rewrites');const shapes=['player','npc','courier'].map(k=>b.get(k)),dots=['dotPlayer','dotNPC','dotCourier'].map(k=>b.get(k));if(new Set(shapes).size!==3||new Set(dots).size!==3)throw Error('not monochrome distinct');const report='PASS actual contact loop: same visibility/name/fade and GUI count '+b.get('created')+'; monochrome markers '+shapes.join(', ')+'; radar '+dots.join(', ')+'; role cached, no repeated shape writes; selected target masks text unchanged; PvP red unchanged; UI compile PASS.';console.log(report);vm.destroy();
