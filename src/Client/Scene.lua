local A=require(game.ReplicatedStorage.Perigee.Atlas)
local rocks=require(game.ReplicatedStorage.Perigee:WaitForChild("DebrisField"))
local M=require(script.Parent.Models)
local Civil=require(script.Parent:WaitForChild("Civil"))
local Light=game:GetService("Lighting")
local Tween=game:GetService("TweenService")
local Debris=game:GetService("Debris")
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local rgb=Color3.fromRGB
local neon=Enum.Material.Neon
local cyan,red,gold=rgb(82,230,255),rgb(255,60,78),rgb(255,169,72)
local steel,dark=rgb(102,127,162),rgb(33,43,66)
local rng=Random.new(2707)
local function rand(a,b) return rng:NextNumber(a,b) end
local Fx=require(script.Parent:WaitForChild("Fx"))
local Detail=require(script.Parent:WaitForChild("Detail"))
local Scene={}
local skybox=Instance.new("Folder")
skybox.Name="Stars"
local space=skybox
local sectors={}
local nebulaClouds={}
local nebulaPalettes={
    nacre={rgb(61,131,196),rgb(158,82,196)},
    thalas={rgb(43,134,148),rgb(93,169,123)},
    rune={rgb(104,67,170),rgb(192,97,128)},
}
local anomaly
local ground=Instance.new("Folder")
ground.Name="Frost"
local part,ball,ring=M.part,M.ball,M.ring
local function stone(p,r,index,kind)
    local cf=C(p)*R(rand(0,5),rand(0,5),rand(0,5))
    if kind=="scrap" then
        part(space,cf,V(r*1.14,r*.35,r*.61),dark,Enum.Material.CorrodedMetal)
        part(space,cf*R(.25,.34,.15),V(.4*r,.52*r,1.08*r),steel,Enum.Material.DiamondPlate)
        part(space,cf*C(0,-r*.19,0),V(.87*r,.04*r,.16*r),gold,neon)
        return
    end
    if index%11==1 or index%13==2 then
        Civil.place(index%11==1 and "Basalt" or "Glacier",space,cf,r*.13)
        return
    end
    Detail.rock(space,cf,r,index)
    local color=({rgb(149,91,77),rgb(83,116,150),rgb(81,73,109)})[index%3+1]:Lerp(steel,rand(0,.65))
    part(space,cf,V(r*1.3,r,r*1.15),color,Enum.Material.Slate)
    part(space,cf*R(.7,.5,.4),V(r,r*1.14,r*1.22),color,Enum.Material.Rock)
end
local function planet(site,col,atmo)
    local d=site.solid*2
    local body=ball(space,site.pos,d,col,Enum.Material.SmoothPlastic)
    body.Reflectance=.035
    ball(space,site.pos,d*1.015,atmo,neon).Transparency=.91
    ball(space,site.pos,d*1.04,atmo,neon).Transparency=.94
    M.glow(body,d*1.85,atmo,.06,"rbxasset://textures/ui/InGameMenu/BackgroundGlow.png")
    local frame=C(site.pos)*R(-.26,0,.32)
    for i=-6,6 do
        local y=d*i/15
        local width=math.sqrt(d*d-4*y*y)
        local band=part(space,frame*C(0,y,0)*R(0,0,math.pi/2),V(d*rand(.013,.05),width*1.007,width*1.007),atmo,Enum.Material.SmoothPlastic,"cylinder")
        band.Transparency=rand(.54,.89)
    end
    if site.id=="gas" then
        local tilt=C(site.pos)*R(.23,0,-.34)
        ring(space,tilt,1420,175,9,48,rgb(214,157,121),Enum.Material.SmoothPlastic,.32)
        ring(space,tilt,1620,96,7,48,gold,neon,.69)
    end
end

-- The background shell stays outside the enlarged flight volume, including at the boundary.
local fogNear,fogFar=15500,52000
local function backdrop()
    Light.ClockTime=0
    Light.Brightness=2.2
    Light.Ambient=rgb(98,109,149)
    Light.OutdoorAmbient=rgb(152,167,197)
    Light.ColorShift_Top=rgb(255,207,179)
    Light.FogColor=rgb(9,17,38)
    Light.FogStart=fogNear
    Light.FogEnd=fogFar
    local sky=Instance.new("Sky")
    sky.StarCount=3000
    sky.SunAngularSize=0
    sky.MoonAngularSize=0
    sky.Parent=Light
    local bloom=Instance.new("BloomEffect")
    bloom.Intensity=.44
    bloom.Size=37
    bloom.Threshold=1.16
    bloom.Parent=Light
    for i=1,52 do
        local a=i*.125
        local pos=V(math.cos(a),.34*math.cos(a)+rand(-.22,.24),math.sin(a))*26000
        local cloud=ball(space,pos,1,dark)
        cloud.Transparency=1
        local weight=(math.cos(3*a)+1)*.5
        local color=nebulaPalettes.nacre[1]:Lerp(nebulaPalettes.nacre[2],weight)
        local image=M.glow(cloud,rand(9600,17800),color,rand(.38,.72),"rbxasset://textures/particles/smoke_main.dds")
        image.Rotation=rand(-165,165)
        nebulaClouds[i]={image=image,weight=weight}
    end
    for i=1,225 do
        local v=V(rand(-1,1),rand(-1,1),rand(-1,1)).Unit*rand(21800,31500)
        local col=i%7==0 and rgb(255,212,182) or rgb(181,212,255)
        local star=ball(space,v,rand(13,42),col,neon)
        if i%6==0 then M.glow(star,260,col,.15,"rbxasset://textures/sparkle.png") end
    end
end

local function outposts()
    local b=A.byId.belt.pos
    for i=1,9 do
        local cf=C(b)*R(0,2.4*i,.45)*C(26,rand(0,29),0)
        part(space,cf,V(8,rand(26,51),9),cyan,neon,"wedge")
    end
    local lab=C(A.byId.lab.pos)*R(.32,-.6,.18)
    Civil.place("Prism",space,lab*C(0,-70,0),3,"spectrum")
    Civil.place("Relay",space,lab*C(0,62,0),3.5,"spectrum","Исследования")
    Civil.place("Parallax",space,lab*C(0,36.5,-43),2.2,"spectrum")
    ring(space,lab,82,9,14,24,steel)
    ring(space,lab,76,2,2,24,cyan,neon)
    part(space,lab,V(18,107,18),steel)
    ball(space,lab.Position,40,cyan,neon)
    for i=0,3 do
        local base=lab*R(0,i*math.pi/2,0)
        part(space,base*C(43,0,0),V(80,7,11),dark)
        part(space,base*C(0,34,48),V(34,3,83),rgb(53,85,155))
        part(space,base*C(0,36,48),V(1,1,77),cyan,neon)
    end
    local wreck=C(A.byId.wreck.pos)*R(.34,1.8,.72)
    Detail.discovery(space,"wreck",wreck)
    Detail.discovery(space,"rift",C(A.byId.rift.pos))
    local salvage=C(A.byId.beltOuter.pos)*R(-.26,.5,.1)
    for i=-1,1 do
        local frame=salvage*C(i*29,0,0)*R(.18*i,0,-.7*i)
        part(space,frame,V(25,21,34),steel,Enum.Material.CorrodedMetal)
        part(space,frame*C(0,0,-18),V(24,18,3),dark,Enum.Material.DiamondPlate)
        part(space,frame*C(0,6,-20),V(16,2,2),gold,neon)
    end
    anomaly=Instance.new("Folder")
    anomaly.Name="LightEcho"
    local centre=A.byId.gasOuter.pos
    local heart=ball(anomaly,centre,22,rgb(202,167,255),neon)
    M.glow(heart,362,rgb(155,99,255),.17)
    for i=1,48 do
        local a=i*math.pi/12
        local pos=C(centre)*R(0,i>.5*48 and 1.18 or -.41,a)*C(0,56+math.sin(3*a)*11,0)
        part(anomaly,pos,V(9,1.5,2),i%4==0 and cyan or rgb(169,135,255),neon).Transparency=.18
    end
    for i=-2,2 do
        local cf=wreck*C(rand(-15,15),rand(-15,15),i*36)*R(0,rand(-.4,.4),0)
        part(space,cf,V(39,27,29),dark,Enum.Material.CorrodedMetal)
        part(space,cf*C(0,0,-12),V(42,30,2),gold,neon)
        part(space,cf*C(0,-16,2),V(21,8,33),steel)
    end
end

local function surface()
    local base=A.surface
    part(ground,C(base-V(0,24,0)),V(2000,22,2000),rgb(98,160,197),Enum.Material.Ice)
    Civil.place("Strata",ground,C(base+V(31,-13,-36))*R(0,-.7,0),3)
    for i=1,70 do
        local a=i*2.4
        local r=rand(790,955)
        local h=rand(80,405)
        local cf=C(base+V(r*math.sin(a),h*.5-21,r*math.cos(a)))*R(0,a,rand(-.48,.48))
        part(ground,cf,V(rand(115,255),h,rand(100,270)),rgb(166,202,229),Enum.Material.Glacier,"wedge")
    end
    for _,v in ipairs(A.samples) do
        local cf=C(base+v)
        ring(ground,cf*C(0,-12,0),42,2,1,14,cyan,neon)
        Civil.place("FrostFan",ground,cf*C(0,-9,0),4.4)
    end
    local orb=ball(ground,base+V(680,450,-1700),650,rgb(208,115,91),Enum.Material.SmoothPlastic)
    M.glow(orb,1040,gold,.35)
end

local mint=rgb(88,255,177)
local violet=rgb(198,126,255)
local function gateway(site)
    local axis=CFrame.lookAt(site.pos,Vector3.zero)*R(math.pi/2,0,0)
    Civil.place("Waymark",space,axis*C(91,23,0)*R(-math.pi/2,0,0),4)
    local glow=site.tag=="ГАЛАКТИКА" and violet or mint
    if site.tag=="ГАЛАКТИКА" then
        ring(space,axis*C(0,-14,0),116,4,4,12,gold,neon)
        ring(space,axis*C(0,14,0),128,3,7,12,violet,neon)
    end
    ring(space,axis,90,16,24,24,steel)
    ring(space,axis,79,3,7,24,glow,neon)
    ring(space,axis,65,1,1,24,glow,neon,.54)
    for i=0,5 do
        local arm=axis*R(0,i*math.pi/3,0)*C(0,0,98)
        for j=-1,1 do
            part(space,arm*C(j*6,22,0),V(3,3,26-math.abs(j)*8),glow,neon)
        end
        part(space,arm,V(22,42,37),dark)
        part(space,arm*C(0,0,11),V(23,43,5),gold,neon)
        part(space,arm*C(0,0,-13),V(23,44,2),glow,neon)
    end
    local core=ball(space,site.pos,9,glow,neon)
    M.glow(core,166,glow,.09)
end

local function tradeSector(sys)
    local jade=sys.byId.jade
    Civil.place("Tide",space,C(jade.pos)*R(-.26,0,.51),jade.solid/16)
    local farm=C(sys.byId.garden.pos)*R(.2,-.4,.28)
    Civil.place("Garden",space,farm,7,"artel","Фермы")
    for i=1,3 do
        local site=farm*R(0,math.pi*2*i/3,0)*C(0,14,48)
        local model=Civil.place("Arbor",space,site,3,"artel")
        model.Name="Arbor"..i
        local lamp=part(space,site*C(0,8,0),V(14,.9,2),gold,neon)
        lamp.Name="WardLamp"..i
    end
    -- Customs towers and a second orbital collar distinguish the port at arrival.
    ring(space,C(0,0,53)*R(math.pi/2,0,0),189,5,12,32,mint,neon)
    for i=-1,1,2 do
        for j=-1,1,2 do
            local tower=C(i*96,j*90,45)*R(0,0,-i*j*.68)
            part(space,tower,V(26,158,36),steel)
            for floor=0,5 do
                part(space,tower*C(0,j*(floor*10+12),0),V(27,3,37),mint,neon)
            end
        end
        part(space,C(i*17,-5.7,0),V(.7,.1,78),mint,neon)
        part(space,C(i*36,9,0),V(1,1,76),mint,neon)
    end
end

local function rimSector(sys)
    local amber=sys.byId.amber
    Civil.place("Ochre",space,C(amber.pos)*R(0,0,math.pi/2),amber.solid/16)
    local archive=C(sys.byId.echo.pos)
    Detail.discovery(space,"signal",archive)
    for i=0,2 do
        local band=archive*R(0,i*math.pi/3,.88)
        ring(space,band,66+i*7,4,8,16,steel)
        ring(space,band,62+i*7,1,4,16,violet,neon)
    end
    M.glow(ball(space,archive.Position,32,violet,neon),155,violet,.2)
    local twin=ball(space,sys.sun+V(1240,390,500),630,violet,neon)
    M.glow(twin,2200,violet,.16)
    for i=1,8 do
        local spoke=C(0,0,56)*R(0,0,i*math.pi/4)
        part(space,spoke*C(0,190,0),V(16,87,28),dark)
        part(space,spoke*C(0,225,0),V(18,6,32),violet,neon)
        part(space,spoke*C(0,257,0),V(3,60,3),gold,neon)
    end
    ring(space,C(0,0,56)*R(math.pi/2,0,0),190,5,4,24,violet,neon)
end

local caldera
local lamps={}
local function buildCaldera()
    caldera=Instance.new("Folder")
    caldera.Name="Amber"
    local base=A.surface
    local obsidian=rgb(58,38,53)
    local magma=rgb(255,87,27)
    part(caldera,C(base-V(0,25,0)),V(2000,22,2000),obsidian,Enum.Material.Basalt)
    for i=1,52 do
        local a=i*2.4
        local h=rand(110,354)
        local rim=C(base)*R(0,a,0)*C(0,h*.5-38,rand(840,955))
        part(caldera,rim*R(.12,0,rand(-.3,.3)),V(rand(135,242),h,190),obsidian,Enum.Material.Rock,"wedge")
        if i%3==0 then
            part(caldera,rim*C(0,-28,-83),V(6,h*.57,6),magma,neon)
        end
    end
    for i=1,8 do
        local stream=C(base)*R(0,i*math.pi/4,0)*C(0,-13.7,125)
        for _=1,7 do
            stream=stream*R(0,rand(-.42,.42),0)
            part(caldera,stream*C(0,0,54),V(rand(3,10),.3,113),magma,neon)
            stream=stream*C(0,0,108)
            part(caldera,stream*C(18,1,0)*R(.2,0,.2),V(18,6,28),obsidian,Enum.Material.Basalt)
        end
    end
    M.glow(ball(caldera,base+V(670,380,-1360),364,violet,neon),860,violet,.35)
    M.glow(ball(caldera,base+V(401,306,-1320),146,gold,neon),475,gold,.3)
    for i,b in ipairs(A.beacons) do
        local center=C(b.pos)
        ring(caldera,center*C(0,-12.7,0),59,2,.7,18,gold,neon)
        part(caldera,center*C(0,-9,0)*R(0,0,math.pi/2),V(8,54,54),steel,nil,"cylinder")
        for j=0,2 do
            local arm=center*R(0,j*math.pi*2/3,0)*C(0,14,16)*R(-.26,0,0)
            part(caldera,arm,V(7,44,7),obsidian,Enum.Material.Metal)
            part(caldera,arm*C(0,0,3.8),V(2,38,.5),gold,neon)
        end
        local gem=part(caldera,center*C(0,21,0)*R(.78,.5,.75),V(9,9,9),gold,neon)
        local beam=part(caldera,center*C(0,101,0),V(2,155,2),gold,neon)
        lamps[i]={gem=gem,beam=beam,glow=M.glow(gem,53,gold,.17)}
    end
end

function Scene.signals(count,scan)
    for i,lamp in ipairs(lamps) do
        local done=i<=count
        local current=i==count+1
        local color=done and cyan or current and gold or violet
        lamp.gem.Color=color
        lamp.glow.ImageColor3=color
        lamp.beam.Color=color
        lamp.beam.Transparency=done and .26 or current and .58 or .91
        local width=current and 2+(scan or 0)*6 or 2
        lamp.beam.Size=V(width,155,width)
    end
end

local function sector(sys)
    local folder=Instance.new("Folder")
    folder.Name=sys.id
    space=folder
    for i,rock in ipairs(rocks[sys.id]) do stone(rock.pos,rock.size,i,rock.kind) end
    for _,zone in ipairs(A.patrols or {}) do
        if zone.base and zone.system==sys.id then
            Detail.pirateBase(space,C(zone.pos)*R(.18,.5,0),zone.name)
        end
    end
    -- Geometry follows the authoritative archive coordinates; no extra target,
    -- trigger or collision is created by the client.
    for _,row in ipairs(A.archiveTrail or {}) do
        if row.system==sys.id and row.site and row.site.archive then
            Detail.archiveMarker(space,C(row.pos)*R(.18,.38,-.2),row.id)
        end
    end
    -- These are signs of local representatives/service, not ownership of free ports.
    local portLivery=({nacre="watch",thalas="artel",rune="spectrum"})[sys.id]
    Civil.place("Exchange",space,C(75,35,-8),4,portLivery,"Поручения")
    if sys.id=="thalas" then Civil.place("Lantern",space,C(54,44.4,-17),3,"artel") end
    Civil.place("Harbor",space,C(0,0,122)*R(math.pi/2,0,0),3.5,portLivery)
    local sun=ball(space,sys.sun,1020,sys.id=="thalas" and mint or rgb(255,220,145),neon)
    M.glow(sun,6300,sys.id=="thalas" and mint or gold,.06)
    M.glow(sun,3400,rgb(255,243,216),.1)
    for _,site in ipairs(sys.sites) do if site.to then gateway(site) end end
    if sys.id=="thalas" then
        tradeSector(sys)
    elseif sys.id=="rune" then
        rimSector(sys)
    else
        planet(sys.byId.ice,rgb(45,118,184),rgb(97,219,255))
        planet(sys.byId.gas,rgb(195,83,56),rgb(255,171,103))
        outposts()
    end
    sectors[sys.id]=folder
    return folder
end

function Scene.build()
    backdrop()
    surface()
end

local sceneId,sceneSurface
function Scene.setLocation(id,active)
    -- Dock, space and recovery share the same orbital scene. No detach/re-add
    -- of the cached environment or lighting changes on camera-only mode changes.
    if id==sceneId and active==sceneSurface then return end
    local sys=A.systems[id]
    space.Parent=nil
    space=sectors[id] or sector(sys)
    -- Retint the 52 cached billboards only when the sector really changes.
    if id~=sceneId then
        local palette=nebulaPalettes[id] or nebulaPalettes.nacre
        for _,cloud in ipairs(nebulaClouds) do
            cloud.image.ImageColor3=palette[1]:Lerp(palette[2],cloud.weight)
        end
    end
    if active then
        skybox.Parent=nil
        space.Parent=nil
    else
        skybox.Parent=workspace
        space.Parent=workspace
    end
    local amber=active and id=="rune"
    ground.Parent=active and not amber and workspace or nil
    if amber and not caldera then buildCaldera() end
    if caldera then caldera.Parent=amber and workspace or nil end
    Light.Ambient=sys.peaceful and rgb(91,145,131) or rgb(98,109,149)
    Light.ColorShift_Top=sys.peaceful and rgb(183,255,205) or rgb(255,207,179)
    Light.FogStart=active and 350 or fogNear
    Light.FogEnd=active and 2350 or fogFar
    Light.FogColor=active and rgb(126,176,219) or rgb(9,17,38)
    if id=="rune" then
        Light.Ambient=rgb(145,91,117)
        Light.ColorShift_Top=rgb(255,170,102)
        Light.FogColor=amber and rgb(171,72,48) or rgb(40,20,59)
    end
    sceneId,sceneSurface=id,active
end

local personal=Instance.new("Folder")
personal.Name="Ward7"
local lastPattern,folder
function Scene.ward(p,mode,now)
    if anomaly then
        local parent=A.available(A.signals[4],now) and sectors.nacre or nil
        if anomaly.Parent~=parent then anomaly.Parent=parent end
    end
    local c=p.chapter2
    local q=p.postal
    if q.step==6 and q.branch=="relay" and sectors.rune and not folder then
        folder=Civil.place("Folio",sectors.rune,C(A.systems.rune.byId.echo.pos+V(0,20,0)),4)
    end
    local farm=sectors.thalas
    if farm then
        for i=1,3 do
            local lamp=farm["WardLamp"..i]
            local color=c.sections.C04[tostring(i)] and mint or gold
            if lamp.Color~=color then lamp.Color=color end
        end
    end
    local parent=(mode=="dock" and c.done.C04) and workspace or nil
    if personal.Parent~=parent then personal.Parent=parent end
    if not parent then return end
    local pattern=(p.system=="nacre" and c.done.C10) and c.choice or "garden"
    if p.system=="thalas" and q.step==6 and q.branch=="mailbox" then pattern="artel" end
    if pattern==lastPattern then return end
    lastPattern=pattern
    personal:ClearAllChildren()
    local cf=C(28,4,-3)*R(0,-.9,0)
    part(personal,cf,V(16,7,.6),dark)
    for i=0,9 do
        local origin=cf*C((i%5-2)*2.8,(math.floor(i/5)-.5)*2.9,-.4)
        if pattern=="watch" then
            part(personal,origin,V(1.7,2.1,.12),gold,neon)
            part(personal,origin*C(0,0,-.12),V(.12,2.2,.1),dark)
        elseif pattern=="artel" then
            part(personal,origin*R(0,0,i%2*.18),V(2.6,2.6,.15),({mint,violet,gold,cyan})[i%4+1],neon)
        else
            part(personal,origin*R(0,0,math.pi/4),V(1.55,1.55,.15),mint,neon)
        end
    end
end

local function sound(obj,file,volume,speed)
    local s=Instance.new("Sound")
    s.SoundId="rbxasset://sounds/"..file
    s.Volume=volume
    s.PlaybackSpeed=speed
    s.RollOffMinDistance=100
    s.RollOffMaxDistance=1450
    s.Parent=obj
    s:Play()
    Debris:AddItem(s,2.5)
end

function Scene.effects(effects,eye)
    for _,e in ipairs(effects) do
        local kind,a,b=e[1],e[2],e[3]
        if (a-eye).Magnitude>1600 then continue end
        local blast=kind=="impact" or kind=="boom"
        local obj
        if blast then
            obj=ball(workspace,a,5,gold,neon)
            local d=kind=="boom" and 66 or 27
            M.glow(obj,d*2,gold,.24)
            Tween:Create(obj,TweenInfo.new(.48),{Size=V(d,d,d),Transparency=1}):Play()
            if kind=="impact" then
                if (a-eye).Magnitude<900 then Fx.hit((a-eye).Magnitude) end
            else sound(workspace,"impact_explosion_03.mp3",.18,.85) end
        else
            local width=kind=="rocket" and 2 or .65
            local color=kind=="enemy" and red or kind=="rocket" and gold or cyan
            if (a-b).Magnitude<.01 then continue end
            obj=part(workspace,CFrame.lookAt((a+b)*.5,b),V(width,width,(a-b).Magnitude),color,neon)
            Tween:Create(obj,TweenInfo.new(.15),{Transparency=1}):Play()
            if kind=="laser" and (a-eye).Magnitude<80 then sound(workspace,"action_get_up.mp3",.08,3.8) end
        end
        Debris:AddItem(obj,blast and .48 or .16)
    end
end
return Scene
