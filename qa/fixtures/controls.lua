local function event()
    return {Connect=function(self,fn) self.fn=fn end}
end
function cf:PointToWorldSpace(p) return self.Position+self:VectorToWorldSpace(p) end
function cf:Lerp(b,t) return frame(self.Position:Lerp(b.Position,t),b.RightVector,b.up,b.back) end
function cf.__index(a,k)
    if k=="LookVector" then return -a.back end
    if k=="Rotation" then return frame(O,a.RightVector,a.up,a.back) end
    return cf[k]
end
local keys=setmetatable({},{__index=function(_,k) return k end})
local Enum={KeyCode=keys,CoreGuiType=keys,UserInputType=keys,MouseBehavior=keys,HighlightDepthMode=keys,CameraType=keys,RenderPriority={Camera={Value=1}}}
local Color3={fromRGB=function(...) return {...} end}
local graphics={}
local Instance={new=function(class)
    local obj={}
    if class=="Highlight" then graphics.highlight=obj end
    return obj
end}
local function none() end
local function child(t,k) return t[k] end
local function identity(v) return v end
local require=identity
local task={spawn=function(f) f() end}
local held={}
local focusedBox
local input={InputBegan=event(),InputEnded=event(),InputChanged=event(),TextBoxFocused=event(),WindowFocused=event(),WindowFocusReleased=event(),
    IsKeyDown=function(_,k) return held[k] end,GetFocusedTextBox=function() return focusedBox end}
local gui={MenuOpened=event(),MenuIsOpen=false}
local bar={IsFocused=false,changed=event(),GetPropertyChangedSignal=function(self) return self.changed end}
local run={BindToRenderStep=function(self,_,_,f) self.frame=f end}
local sent={}
local link={OnClientEvent=event(),FireServer=function(_,cmd,u) table.insert(sent,cmd) if cmd=="input" then sent.control=u end end}
local workspace={CurrentCamera={FieldOfView=64}}
local game={Players={LocalPlayer={UserId=5}},RunService=run,GetService=child,UserInputService=input,GuiService=gui,
    TextChatService={FindFirstChildOfClass=function() return bar end},StarterGui={SetCoreGuiEnabled=none},
    ReplicatedStorage={WaitForChild=child,Perigee={WaitForChild=child,Link=link,Atlas={modules={{key="hp",step=24}},enemies={{hp=54}},stats=function() return {hp=78} end}}}}
local panel={map=false,picks=0,render=none,update=none}
function panel.build(_,fn) panel.toggle=fn end
function panel.steering(v) panel.enabled=v end
function panel.isMap() return panel.map end
function panel.isUpgradeGraph() return panel.graph==true end
function panel.isActivity() return panel.activity==true end
function panel.closeActivity() panel.activity=false end
function panel.toggleActivity() panel.activity=not panel.activity end
function panel.closeUpgradeGraph() panel.graph=false end
function panel.workshopTree() panel.graph=not panel.graph end
function panel.toggleMap() panel.map=not panel.map end
function panel.pickObject() panel.picks+=1 end
function panel.shipyardPreview() return panel.preview,panel.previewFit end
local courses,pings=0,0
function panel.go() courses+=1 end
function panel.shareWaypoint() pings+=1 end
local ownModels={}
local function model(parent,id,enemy,fit)
    local part={IsA=function(_,kind) return kind=="BasePart" end}
    if enemy then graphics.part=part end
    local m={Parent=parent,id=id,fit=fit,GetDescendants=function() return {part} end}
    function m:Destroy() self.destroyed=true self.Parent=nil end
    function m:PivotTo(pose) self.pose=pose end
    if not enemy then table.insert(ownModels,m) end
    m.damage={visible=false}
    return m,m.damage
end
local script={Parent={WaitForChild=child,Fx={frame=function() return 0 end,state=none,scan=none,jump=none},UI=panel,Models={ship=model,damage=function(s,hp,maximum) if s then s.hp,s.maximum=hp,maximum end end,damageVisible=function(s,visible) if s then s.visible=visible end end},RaidDetail={cruiser=function() error("Unexpected raid model in legacy controls fixture") end},Scene={walkLighting=none,build=none,setLocation=none,effects=none,ward=none,nebula=none,raid=function(p,mode,state) graphics.raid={p=p,mode=mode,state=state} end}}}
local function client()
--PILOT--
end
client()
local snap={mode="space",p={system="nacre",ship=1},pos=O,dir=-Z,vel=O,bank=0,speed=0,hp=78}
local npc={id=1,pos=Z*2400,dir=Z,hp=54}
local function sync() link.OnClientEvent.fn(snap,{npc},{}) end
panel.toggleGuide=panel.toggleMap
local function press(k) input.InputBegan.fn({KeyCode=k},false) end
local function draw() run.frame(.06) end
local function freed()
    assert(not panel.enabled and input.MouseBehavior=="Default" and input.MouseIconEnabled,"cursor")
end
sync()
assert(graphics.raid.p==snap.p and graphics.raid.mode==snap.mode and graphics.raid.state==nil,"raid snapshot forwarding")
assert(graphics.part.LocalTransparencyModifier==1 and graphics.highlight.OutlineTransparency==1)
for _=1,16 do draw() end
assert(graphics.part.LocalTransparencyModifier>.5 and graphics.highlight.OutlineTransparency==1)
npc.pos=Z*1200 sync()
for _=1,12 do draw() end
local mid=graphics.highlight.OutlineTransparency
assert(mid>0 and mid<1 and graphics.part.LocalTransparencyModifier==0)
npc.pos=Z*180 sync()
for _=1,12 do draw() end
assert(graphics.highlight.OutlineTransparency<mid)
press("V") assert(sent[#sent]=="power")
local before=#sent
press("P") assert(#sent==before,"PvP command in cooperative sector")
press("Q") assert(pings==1 and #sent==before,"Q did not invoke passive marker")
snap.pvp="Дальний дозор"
sync()
press("P") assert(sent[#sent]=="pvp","PvP key did not invoke explicit command")
snap.pvp=nil
sync()
press("C") draw()
assert(input.MouseBehavior=="LockCenter" and not input.MouseIconEnabled and panel.enabled)
input.InputChanged.fn({UserInputType="MouseMovement",Delta={X=12,Y=-8}})
held.Space=true draw()
assert(sent.control[2]>0 and sent.control[3]>0 and sent.control[4]==0)
press("L") draw() freed() assert(panel.map)
press("L") draw() assert(not panel.map)
press("M") draw() freed() assert(panel.map)
press("Q") assert(pings==1,"Q accepted while map open")
press("N") press("G") assert(panel.picks==0 and courses==0)
press("M") draw()
panel.toggle() draw() assert(panel.enabled)
press("N") draw() freed() assert(panel.picks==1)
press("G") assert(courses==1)
press("C") draw()
bar.IsFocused=true bar.changed.fn() draw() freed()
press("N") press("G") press("C") draw() assert(panel.picks==1 and courses==1) freed()
press("L") assert(not panel.map)
-- While typing, keyboard polling must not become flight input when chat
-- closes before a held typing key is released. Same for consumed keys with
-- no active TextBox (e.g. another Roblox UI consumed the key event).
local function consume(k)
    held[k]=true
    input.InputBegan.fn({KeyCode=k},true)
end
local function up(k)
    held[k]=false
    input.InputEnded.fn({KeyCode=k})
end
local n=#sent
press("F") press("M") input.InputBegan.fn({KeyCode="Tab"},true)
assert(#sent==n and not panel.map,"chat sent discrete action")
for _,k in ipairs({"W","D","Up","X","LeftShift","B"}) do consume(k) end
draw()
bar.IsFocused=false
draw()
assert(sent.control[1]==0 and sent.control[2]==0 and sent.control[3]==0 and not sent.control[5] and not sent.control[6] and not sent.control[7],"typing keys resumed flight/fire after chat closed")
for _,k in ipairs({"W","D","Up","X","LeftShift","B"}) do up(k) end
held.W=true press("W") held.B=true press("B") draw()
assert(sent.control[1]==1 and sent.control[7]==true,"fresh flight input blocked")
up("W") up("B") draw()
-- Legacy TextBox is independent of TextChatService input focus.
focusedBox={} input.TextBoxFocused.fn() consume("S") consume("B") draw()
focusedBox=nil draw()
assert(sent.control[1]==0 and not sent.control[7],"legacy TextBox typing resumed flight/fire")
up("S") up("B") draw()
consume("W") consume("B") draw()
assert(sent.control[1]==0 and not sent.control[7],"processed GUI keys still controlled ship")
up("W") up("B") draw()
press("C") draw() gui.MenuIsOpen=true gui.MenuOpened.fn() draw() freed()
press("G") assert(courses==1)
press("L") assert(not panel.map)
gui.MenuIsOpen=false
panel.toggle() draw() input.WindowFocusReleased.fn() draw() freed()
input.WindowFocused.fn() press("C") draw() assert(panel.enabled)
press("C") draw() freed()
press("C") draw() snap.mode="dock" sync() draw() freed()
press("G") assert(courses==1)
local real=ownModels[1]
assert(not real.damage.visible and real.damage.maximum==78,"hide damage in dock")
local sentBefore=#sent
panel.preview,panel.previewFit=2,120
draw()
local racer=ownModels[#ownModels]
assert(racer~=real and racer.id==2 and racer.fit.speed==1 and racer.fit.hp==2)
assert(racer.Parent==workspace and racer.pose and real.Parent==nil and not real.destroyed)
draw()
assert(ownModels[#ownModels]==racer,"preview recreated every frame")
panel.preview,panel.previewFit=5,0
draw()
local heavy=ownModels[#ownModels]
assert(racer.destroyed and heavy.id==5 and heavy.Parent==workspace and real.Parent==nil)
panel.preview=nil panel.previewFit=nil
draw()
assert(heavy.destroyed and real.Parent==workspace and not real.destroyed)
panel.preview,panel.previewFit=2,0
draw()
local beforeLaunch=ownModels[#ownModels]
assert(#sent==sentBefore,"preview sent command")
snap.mode="space" sync() draw()
assert(beforeLaunch.destroyed and real.Parent==workspace and snap.p.ship==1 and real.damage.visible)
-- A stale UI return must not create a preview after the authoritative launch.
assert(ownModels[#ownModels]==beforeLaunch)
return "PASS controls, dock, NPC visual and read-only shipyard preview lifecycle"
