import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';import {readFileSync} from 'node:fs';
const require=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));const read=p=>readFileSync(new URL(p,import.meta.url),'utf8').replace(/\r\n/g,'\n');const source=read('../../src/Client/Fx.lua');const pilot=read('../../src/Client/Pilot.client.lua');const ids=JSON.parse(read('../../assets/audio/ids.json'));const config='local ids={'+Object.entries(ids).map(([k,v])=>k+'="'+v+'"').join(',')+'} -- CONFIG_IDS';
const shim=String.raw`
local t=0;local log={};local queue={};local objects={};local audio={};local debris={AddItem=function()end};local game={GetService=function(_,k) return k=="SoundService" and audio or debris end}
local function vec(x,y,z) return setmetatable({x=x,y=y,z=z},{__sub=function(a,b)return vec(a.x-b.x,a.y-b.y,a.z-b.z)end,__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.x*a.x+a.y*a.y+a.z*a.z) end end})end
local Instance={new=function(class)
 local o={ClassName=class,IsPlaying=false,IsLoaded=true}
 function o:Play() self.IsPlaying=true; table.insert(log,{name=self.Name,id=self.SoundId,vol=self.Volume,pitch=self.PlaybackSpeed,t=t}) end
 function o:Stop()self.IsPlaying=false end
 table.insert(objects,o);return o
end}
local task={delay=function(d,fn)table.insert(queue,{time=t+d,fn=fn})end}
local os={clock=function()return t end}
local function advance(now) t=now;local i=1;while i<=#queue do if queue[i].time<=t then local v=table.remove(queue,i);v.fn() else i+=1 end end end
local Fx=(function()
`;
const tests=String.raw`
end)()
local function snapshot(mode,sys,ship,fit,hp,armor,shield,safe,rocket)
 return {mode=mode,p={system=sys,ship=ship},fit=fit,hp=hp,armor=armor,shield=shield,safe=safe,rocketAlert=rocket,pos=vec(0,0,0)}
end
local function contact(dist,id,extra)
 local e={id=id or 1,hull=2,hp=50,pos=vec(dist,0,0),state="Погоня"};for k,v in pairs(extra or {}) do e[k]=v end;return e
end
local function state(t,s,list,effects)advance(t);Fx.state(s,list or {},effects or {})end
local function cnt(name) local count=0;for _,p in ipairs(log) do if p.name=="Perigee_"..name then count+=1 end end;return count end
local function expect(name,n)assert(cnt(name)==n,name.." expected "..n.." got "..cnt(name))end
local function space(hp,armor,shield,safe,rocket,fit,ship,sys)return snapshot("space",sys or "nacre",ship or 1,fit or 0,hp,armor,shield,safe,rocket)end
-- First snapshot / mode entry / healing, fit changes, system changes: no false hit.
state(0,space(78,0,28),{});expect("ShieldHit",0);expect("HullHit",0)
state(.1,space(78,0,23),{});expect("ShieldHit",1)
state(.2,space(78,0,21),{});expect("ShieldHit",1)
state(.9,space(78,0,15),{});expect("ShieldHit",2)
state(1.7,space(75,0,0),{});expect("HullHit",1)
state(1.8,space(73,0,0),{});expect("HullHit",1)
state(2.5,space(78,0,28),{});expect("HullHit",1)
state(3.3,space(68,0,15,false,nil,100),{});expect("HullHit",1)
state(4.1,space(60,0,12,false,nil,100,2,"thalas"),{});expect("HullHit",1)
state(5,snapshot("surface","thalas",2,100,40,0,5),{});expect("HullHit",1)
state(5.8,snapshot("surface","thalas",2,100,36,0,5),{});expect("HullHit",2)
state(6.6,snapshot("down","thalas",2,100,0,0,0),{});expect("HullHit",3)
state(7.4,snapshot("dock","thalas",2,100,40,0,5),{});expect("HullHit",3)
-- Friends, remote contacts, dead enemies, safe routes and retreating ships do not announce.
state(8.2,space(40,0,5,false,nil,100,2,"thalas"),{contact(400,1,{ship=2}),contact(400,"cargo1",{courier=true}),contact(2000,2),contact(200,3,{hp=0}),contact(300,4,{state="Отход"})});expect("Radio",0)
state(9,space(40,0,5,true,nil,100,2,"thalas"),{contact(700)});expect("Radio",0)
state(10,space(40,0,5,false,nil,100,2,"thalas"),{contact(1100)});expect("Radio",1)
advance(10.21);expect("RadioTail",1)
for i=1,5 do state(10.3+i*.3,space(40,0,5,false,nil,100,2,"thalas"),{contact(1000+i*20,1),contact(900,2)}) end
expect("Radio",1)
-- Shot ended near player, source matches live hostile; wrong endpoints/origins ignored.
state(13.1,space(40,0,5,false,nil,100,2,"thalas"),{contact(650)},{{"enemy",vec(650,0,0),vec(200,0,0)},{"enemy",vec(2400,0,0),vec(5,0,0)}});expect("Radio",1)
state(13.5,space(40,0,5,false,nil,100,2,"thalas"),{contact(650)},{{"enemy",vec(655,0,0),vec(20,0,0)}});expect("Radio",2)
advance(13.71);expect("RadioTail",2)
state(14,space(40,0,5,false,nil,100,2,"thalas"),{contact(630)},{{"enemy",vec(630,0,0),vec(0,0,0)}});expect("Radio",2)
state(16.8,space(40,0,5,false,2,100,2,"thalas"),{contact(600)});expect("Radio",3)
advance(17.01);expect("RadioTail",3)
state(17.1,space(40,0,5,false,1,100,2,"thalas"),{contact(600)});expect("Radio",3)
-- Clear outside hysteresis for 3s then enter again; cancel delayed tail on dock.
state(18,space(40,0,5,false,nil,100,2,"thalas"),{contact(1600)})
state(21.3,space(40,0,5,false,nil,100,2,"thalas"),{})
state(22.1,space(40,0,5,false,nil,100,2,"thalas"),{contact(1000)});expect("Radio",4)
state(22.2,snapshot("dock","thalas",2,100,40,0,5),{});advance(22.4);expect("RadioTail",3)
local radioGains={.36*.62,.42*.62,.42*.62,.36*.62}
local tailGains={.25*.62,.32*.62,.32*.62}
local radioPitches={1.32,1.48,1.48,1.32}
local tailPitches={.88,1.12,1.12}
local nr,nt=0,0
for _,row in ipairs(log) do
 if row.name=="Perigee_ShieldHit" then assert(row.id=="rbxasset://sounds/action_jump_land.mp3" and row.vol==.85 and row.pitch==1.48)
 elseif row.name=="Perigee_HullHit" then assert(row.id=="rbxasset://sounds/action_jump_land.mp3" and row.vol==.88 and row.pitch==.86)
 elseif row.name=="Perigee_Radio" then nr+=1;assert(row.id=="rbxasset://sounds/volume_slider.ogg" and row.vol==radioGains[nr] and row.pitch==radioPitches[nr])
 elseif row.name=="Perigee_RadioTail" then nt+=1;assert(row.id=="rbxasset://sounds/volume_slider.ogg" and row.vol==tailGains[nt] and row.pitch==tailPitches[nt]) end
end
assert(nr==4 and nt==3)
local eqs=0
for _,o in ipairs(objects) do
 if o.ClassName=="EqualizerSoundEffect" and o.Parent and (o.Parent.Name=="Perigee_Radio" or o.Parent.Name=="Perigee_RadioTail") then eqs+=1;assert(o.LowGain== -6 and o.MidGain<=1 and o.HighGain<= -9) end
end
assert(eqs==2)
Fx.click();local row=log[#log];assert(row.name=="Perigee_UI" and string.find(row.id,"rbxassetid://",1,true) and row.vol==.35,"ordinary UI unchanged")
return "PASS snapshot damage / shields / armor / down, friends/far/dead/retreat/safe filtered, four radio and three tail events use clearer short built-in source, exact bounded gain/pitch, no tail after dock, ordinary UI unchanged."
`;
const fallbackTests=String.raw`
end)()
local e={id=1,hull=2,hp=50,pos=vec(500,0,0),state="Погоня"};local s={p={system="nacre",ship=1},fit=0,mode="space",pos=vec(0,0,0),hp=78,armor=0,shield=28,safe=false}
Fx.state(s,{e});advance(.21);s.shield=20;advance(1);Fx.state(s,{e});s.hp=60;advance(2);Fx.state(s,{e});assert(#log==4,"fallback count");for _,row in ipairs(log) do
 if row.name=="Perigee_ShieldHit" then assert(row.id=="rbxasset://sounds/action_jump_land.mp3" and row.vol==.85)
 elseif row.name=="Perigee_HullHit" then assert(row.id=="rbxasset://sounds/action_jump_land.mp3" and row.vol==.88)
 else assert(string.find(row.id,"rbxasset://sounds/",1,true) and row.vol<=.30 and row.vol>0) end
end;return "PASS no configured upload: short peak-bounded damage transient and existing radio fallbacks."
`;
// Test-only aliases exercise loaded/unloaded *dedicated* voices. They are
// not new production asset IDs or entries in the authorized manifest.
const directConfig='local ids={'+Object.entries({...ids,ShieldHit:ids.Bump,HullHit:ids.Bump}).map(([k,v])=>k+'="'+v+'"').join(',')+'} -- CONFIG_IDS';
const directTests=String.raw`
end)()
local function own(name)
 for _,o in ipairs(objects) do if o.Name=="Perigee_"..name and string.find(o.SoundId or "","rbxassetid://",1,true) then return o end end
end
local s={p={system="nacre",ship=1},fit=0,mode="space",pos=vec(0,0,0),hp=78,armor=0,shield=28,safe=true}
Fx.state(s,{})
advance(.1);s.shield=20;Fx.state(s,{})
assert(#log==1 and log[1].name=="Perigee_ShieldHit" and log[1].vol==.43 and log[1].id==own("ShieldHit").SoundId)
local hull=assert(own("HullHit"));hull.IsLoaded=false
advance(1);s.hp=60;s.shield=5;Fx.state(s,{})
assert(#log==2 and log[2].name=="Perigee_HullHit" and log[2].vol==.88 and log[2].id=="rbxasset://sounds/action_jump_land.mp3")
advance(1.1);s.hp=55;Fx.state(s,{});assert(#log==2)
hull.IsLoaded=true
advance(2);s.hp=50;Fx.state(s,{})
assert(#log==3 and log[3].name=="Perigee_HullHit" and log[3].vol==.46 and log[3].id==hull.SoundId)
own("ShieldHit").IsLoaded=false
advance(3);s.shield=0;Fx.state(s,{})
assert(#log==4 and log[4].name=="Perigee_ShieldHit" and log[4].vol==.85 and log[4].id=="rbxasset://sounds/action_jump_land.mp3")
return "PASS dedicated loaded/unloaded selection, hull priority and unchanged 0.72s throttle."
`;
const vm=await LuauState.createAsync();vm.loadstring(source,'Fx.lua',true);vm.loadstring(pilot,'Pilot.client.lua',true);const result=(await vm.loadstring(shim+source.replace('local ids={} -- CONFIG_IDS',config)+tests,'combat-audio-events',true)()).join('\n');console.log(result);const fallback=(await vm.loadstring(shim+source+fallbackTests,'combat-audio-fallback',true)()).join('\n');console.log(fallback);const direct=(await vm.loadstring(shim+source.replace('local ids={} -- CONFIG_IDS',directConfig)+directTests,'combat-audio-direct-fixture',true)()).join('\n');console.log(direct);
const priorityTests=String.raw`
end)()
local s={p={system="nacre",ship=1},mode="space",pos=vec(0,0,0),hp=78,armor=0,shield=28}
local e={id=1,hull=2,hp=50,pos=vec(800,0,0)}
local fire={{"enemy",e.pos,s.pos}}
local function step(now,effects)
    advance(now)
    Fx.state(s,{e},effects)
end
local function tone(i,name,pitch)
    return log[i] and log[i].name=="Perigee_"..name and log[i].pitch==pitch
end
step(0)
assert(tone(1,"Radio",1.32),"expected proximity advisory")
step(.10,fire)
assert(tone(2,"Radio",1.48),"incoming fire suppressed by advisory cooldown")
step(.21,fire)
assert(#log==2,"stale advisory tail fired or attack tail was early")
step(.31,fire)
assert(#log==3 and tone(3,"RadioTail",1.12),"missing attack tail")
for i=1,6 do step(i*.5,fire) end
assert(#log==3,"continuous fire retriggered attack")
-- Clear both latches, let the next advisory tail start, then interrupt it.
advance(9)
Fx.state(s,{})
step(10)
advance(10.21)
assert(tone(4,"Radio",1.32) and tone(5,"RadioTail",.88))
local tail
for _,o in ipairs(objects) do
    if o.Name=="Perigee_RadioTail" and o.IsPlaying then tail=o end
end
assert(tail,"advisory tail was not playing")
step(10.25,fire)
assert(tone(6,"Radio",1.48) and not tail.IsPlaying,"playing tail not stopped")
advance(10.46)
assert(#log==7 and tone(7,"RadioTail",1.12))
-- A separate rocket edge must still respect the attack-to-attack limit.
s.rocketAlert=1
step(11)
advance(11.25)
assert(#log==7,"rocket bypassed attack cooldown")
return "PASS advisory -> incoming fire, pending and playing tails cancelled, attack tail retained, sustained fire and rocket throttled."
`;
const priority=vm.loadstring(shim+source.replace('local ids={} -- CONFIG_IDS',config)+priorityTests,'combat-audio-priority',true);
console.log((await priority()).join('\n'));
vm.destroy();
