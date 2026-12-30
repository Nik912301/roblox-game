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
local input={InputBegan=event(),InputEnded=event(),InputChanged=event(),TextBoxFocused=event(),WindowFocused=event(),WindowFocusReleased=event(),
    IsKeyDown=function(_,k) return held[k] end,GetFocusedTextBox=function() return nil end}
local gui={MenuOpened=event(),MenuIsOpen=false}
local bar={IsFocused=false,changed=event(),GetPropertyChangedSignal=function(self) return self.changed end}
local run={BindToRenderStep=function(self,_,_,f) self.frame=f end}
local sent={}
local link={OnClientEvent=event(),FireServer=function(_,cmd,u) table.insert(sent,cmd) if cmd=="input" then sent.control=u end end}
local workspace={CurrentCamera={FieldOfView=64}}
local game={Players={LocalPlayer={UserId=5}},RunService=run,GetService=child,UserInputService=input,GuiService=gui,
    TextChatService={FindFirstChildOfClass=function() return bar end},StarterGui={SetCoreGuiEnabled=none},
    ReplicatedStorage={WaitForChild=child,Perigee={WaitForChild=child,Link=link,Atlas={}}}}
local panel={map=false,picks=0,render=none,update=none}
function panel.build(_,fn) panel.toggle=fn end
function panel.steering(v) panel.enabled=v end
function panel.isMap() return panel.map end
function panel.toggleMap() panel.map=not panel.map end
function panel.pickObject() panel.picks+=1 end
local courses=0
function panel.go() courses+=1 end
local function model(_,_,enemy)
    local part={IsA=function(_,kind) return kind=="BasePart" end}
    if enemy then graphics.part=part end
    return {PivotTo=none,Destroy=none,GetDescendants=function() return {part} end}
end
local script={Parent={WaitForChild=child,Fx={frame=function() return 0 end,state=none,scan=none,jump=none},UI=panel,Models={ship=model},Scene={build=none,setLocation=none,effects=none,ward=none}}}
local function client()
--PILOT--
end
client()
local snap={mode="space",p={system="nacre",ship=1},pos=O,dir=-Z,vel=O,bank=0,speed=0}
local npc={id=1,pos=Z*2400,dir=Z}
local function sync() link.OnClientEvent.fn(snap,{npc},{}) end
panel.toggleGuide=panel.toggleMap
local function press(k) input.InputBegan.fn({KeyCode=k},false) end
local function draw() run.frame(.06) end
local function freed()
    assert(not panel.enabled and input.MouseBehavior=="Default" and input.MouseIconEnabled,"cursor")
end
sync()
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
press("C") draw()
assert(input.MouseBehavior=="LockCenter" and not input.MouseIconEnabled and panel.enabled)
input.InputChanged.fn({UserInputType="MouseMovement",Delta={X=12,Y=-8}})
held.Space=true draw()
assert(sent.control[2]>0 and sent.control[3]>0 and sent.control[4]==0)
press("L") draw() freed() assert(panel.map)
press("L") draw() assert(not panel.map)
press("M") draw() freed() assert(panel.map)
press("N") press("G") assert(panel.picks==0 and courses==0)
press("M") draw()
panel.toggle() draw() assert(panel.enabled)
press("N") draw() freed() assert(panel.picks==1)
press("G") assert(courses==1)
press("C") draw()
bar.IsFocused=true bar.changed.fn() draw() freed()
press("N") press("G") press("C") draw() assert(panel.picks==1 and courses==1) freed()
press("L") assert(not panel.map)
bar.IsFocused=false
press("C") draw() gui.MenuIsOpen=true gui.MenuOpened.fn() draw() freed()
press("G") assert(courses==1)
press("L") assert(not panel.map)
gui.MenuIsOpen=false
panel.toggle() draw() input.WindowFocusReleased.fn() draw() freed()
input.WindowFocused.fn() press("C") draw() assert(panel.enabled)
press("C") draw() freed()
press("C") draw() snap.mode="dock" sync() draw() freed()
press("G") assert(courses==1)
return "PASS input, toggle, mouse axes, no lift, map, object, chat, menu, focus, dock, NPC fade and outline"
