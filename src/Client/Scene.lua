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
local PortHubGeometry=require(game.ReplicatedStorage.Perigee:WaitForChild("PortHubGeometry"))
local RaidDetail=require(script.Parent:WaitForChild("RaidDetail"))
local StationProductionDetail=require(script.Parent:WaitForChild("StationProductionDetail"))
local NebulaDetail=require(script.Parent:WaitForChild("NebulaDetail"))
local NebulaField=require(game.ReplicatedStorage.Perigee:WaitForChild("NebulaField"))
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
local function stone(p,r,index,kind,oldFreight)
    local cf=C(p)*R(rand(0,5),rand(0,5),rand(0,5))
    if kind=="scrap" then
        if oldFreight then
            -- One actual existing large scrap in the neutral caravan: a
            -- recognizable old freight section. Keep its full main block,
            -- secondary oriented envelope and procedural RNG untouched.
            part(space,cf,V(r*1.14,r*.35,r*.61),rgb(97,108,119),Enum.Material.CorrodedMetal)
            part(space,cf*R(.25,.34,.15),V(.4*r,.52*r,1.08*r),dark,Enum.Material.DiamondPlate,"wedge")
            part(space,cf*C(0,-r*.19,0),V(.87*r,.04*r,.16*r),rgb(158,112,72),Enum.Material.Metal)
            for _,side in ipairs({-1,1}) do
                part(space,cf*C(side*r*.24,r*.175,r*.05),V(.14*r,.06*r,.38*r),rgb(137,153,161),Enum.Material.CorrodedMetal)
            end
            return
        end
        -- Old static debris is not a powered collectible. Three silhouettes
        -- reuse the same broad collision-facing plate, secondary box and strip.
        -- No new RNG calls and no changes to any shared rock coordinates/radius.
        local variant=index%3
        local plateTint=({rgb(86,100,111),rgb(102,80,74),rgb(60,81,91)})[variant+1]
        local frame=cf*R(.25,.34,.15)
        part(space,cf,V(r*1.14,r*.35,r*.61),plateTint,Enum.Material.CorrodedMetal)
        if variant==1 then
            -- Torn structural web with its original oriented box retained.
            part(space,frame,V(.4*r,.52*r,1.08*r),rgb(141,157,164),Enum.Material.DiamondPlate,"wedge")
        elseif variant==2 then
            -- Long pipe-like conduit: cylinder uses the local X axis, so swap
            -- X/Z dimensions while rotating within precisely the old box.
            part(space,frame*R(0,math.pi/2,0),V(1.08*r,.52*r,.4*r),rgb(155,132,104),Enum.Material.CorrodedMetal,"cylinder")
        else
            part(space,frame,V(.4*r,.52*r,1.08*r),rgb(91,113,139),Enum.Material.DiamondPlate)
        end
        part(space,cf*C(0,-r*.19,0),V(.87*r,.04*r,.16*r),variant==2 and rgb(110,145,145) or rgb(158,112,72),Enum.Material.Metal)
        return
    end
    if index%11==1 or index%13==2 then
        Civil.place(index%11==1 and "Basalt" or "Glacier",space,cf,r*.13)
        return
    end
    Detail.rock(space,cf,r,index)
    local color=({rgb(149,91,77),rgb(83,116,150),rgb(81,73,109)})[index%3+1]:Lerp(steel,rand(0,.65))
    -- Keep one broad rock mass and cut the other into a sloping mineral
    -- face. Alternating the cut avoids identical cuboids across the field;
    -- both shapes remain in the old oriented boxes and consume no new RNG.
    -- Unadorned rock pairs keep both masses, rather than losing their silhouette.
    local cutPrimary=index%3~=2 and (index%3==0 or index%2==0)
    local cutSecondary=index%3~=2 and not cutPrimary
    part(space,cf,V(r*1.3,r,r*1.15),color,Enum.Material.Slate,cutPrimary and "wedge" or nil)
    local facet=color:Lerp(cutPrimary and rgb(138,151,164) or rgb(56,65,84),.19)
    part(space,cf*R(.7,.5,.4),V(r,r*1.14,r*1.22),facet,Enum.Material.Rock,cutSecondary and "wedge" or nil)
end
local function planet(site,col,atmo)
    local d=site.solid*2
    local gas=site.id=="gas"
    local iceColor=col:Lerp(rgb(133,181,203),.42)
    local body=ball(space,site.pos,d,gas and rgb(169,105,73) or iceColor,gas and Enum.Material.SmoothPlastic or Enum.Material.Glacier)
    body.Reflectance=gas and .018 or .025
    ball(space,site.pos,d*1.015,atmo,neon).Transparency=gas and .92 or .957
    ball(space,site.pos,d*1.04,atmo,neon).Transparency=gas and .95 or .98
    M.glow(body,d*1.85,atmo,gas and .15 or .36,"rbxasset://textures/ui/InGameMenu/BackgroundGlow.png")
    local frame=C(site.pos)*R(-.26,0,.32)
    -- The warm giant has coherent atmospheric belts; the colder world has
    -- a blue equator and brighter polar haze. These are stylized static layers.
    local belts={rgb(174,118,83),rgb(205,159,116),rgb(140,90,73),rgb(222,178,132),rgb(174,108,76),rgb(207,155,113),rgb(135,85,67),rgb(222,182,136),rgb(177,115,81),rgb(211,158,115),rgb(146,94,75),rgb(202,152,112),rgb(177,122,87)}
    for i=-6,6 do
        local y=d*i/15
        local width=math.sqrt(d*d-4*y*y)
        local polar=math.abs(i)/6
        local bandColor=gas and belts[i+7] or iceColor:Lerp(rgb(214,232,237),polar^3*.55)
        local band=part(space,frame*C(0,y,0)*R(0,0,math.pi/2),V(d*rand(.013,.05),width*1.007,width*1.007),bandColor,gas and Enum.Material.SmoothPlastic or Enum.Material.Glacier,"cylinder")
        local opacity=rand(.54,.89)
        band.Transparency=gas and math.clamp(opacity-.10,.47,.79) or math.clamp(opacity+.29-polar^3*.16,.78,.96)
    end
    if gas then
        local tilt=C(site.pos)*R(.23,0,-.34)
        ring(space,tilt,1420,175,9,48,rgb(189,153,119),Enum.Material.SmoothPlastic,.30)
        ring(space,tilt,1620,96,7,48,rgb(126,104,89),Enum.Material.SmoothPlastic,.51)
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
        local size,opacity=rand(9600,17800),rand(.38,.72)
        local image=M.glow(cloud,size,color,opacity,"rbxasset://textures/particles/smoke_main.dds")
        image.Rotation=rand(-165,165)
        nebulaClouds[i]={part=cloud,image=image,weight=weight,position=pos,current=pos,angle=a,opacity=opacity}
    end
    for i=1,225 do
        local direction=V(rand(-1,1),rand(-1,1),rand(-1,1)).Unit
        local radius=rand(21800,31500)
        local col=i%7==0 and rgb(255,212,182) or rgb(181,212,255)
        local diameter=rand(13,42)
        -- Reuse 23 of the existing tiny, unadorned stars as a nearer depth
        -- layer. Still more than 4 km outside Nacre's 16.5 km flight edge.
        if i%10==1 then radius=20500+(radius-21800)/9700*2000; diameter*=.52 end
        local star=ball(space,direction*radius,diameter,col,neon)
        if i%6==0 then M.glow(star,260,col,.15,"rbxasset://textures/sparkle.png") end
    end
end

-- Regional composition, not just colour. Rotate/recurve the already cached
-- clouds while preserving every original radius; only at the system cut.
local function retintNebula(id)
    local palette=nebulaPalettes[id] or nebulaPalettes.nacre
    local tilt=id=="thalas" and R(.12,.58,.46) or id=="rune" and R(-.48,1.30,-.24) or nil
    for _,cloud in ipairs(nebulaClouds) do
        local pos=cloud.position
        local location,weight,opacity=pos,cloud.weight,cloud.opacity
        if tilt then
            local a=cloud.angle
            local wave=id=="thalas" and (.14*math.sin(2*a)) or (.31*math.sin(2*a+.55))
            local latitude=pos.Y*(id=="thalas" and .42 or .70)+26000*wave
            local direction=V(pos.X,latitude,pos.Z).Unit
            location=tilt:VectorToWorldSpace(direction*pos.Magnitude)
            if id=="thalas" then
                weight=(math.sin(2*a+.6)+1)*.5
                opacity=math.min(.83,opacity+.045)
            else
                local gap=(math.cos(3*a+.8)+1)*.5
                weight=(math.sin(a*2-.5)+1)*.5
                opacity=math.min(.91,opacity+gap*.20)
            end
        end
        if cloud.current~=location then cloud.part.CFrame=C(location); cloud.current=location end
        cloud.image.ImageColor3=palette[1]:Lerp(palette[2],weight)
        cloud.image.ImageTransparency=opacity
    end
end

-- Paint only the existing client-only laboratory surfaces, statically.
-- SurfaceGui depth-tests normally and disappears beyond its own MaxDistance.
local function scienceGrid(target,face,across,along,column)
    local gui=Instance.new("SurfaceGui")
    gui.Name=column and "LaboratorySeams" or "SolarCells"
    gui.Face=face
    gui.AlwaysOnTop=false
    gui.LightInfluence=.65
    gui.MaxDistance=900
    gui.SizingMode=Enum.SurfaceGuiSizingMode.FixedSize
    gui.CanvasSize=Vector2.new(column and 180 or 340,column and 1070 or 830)
    gui.Parent=target
    local function line(x,y,w,h)
        local f=Instance.new("Frame")
        f.BackgroundColor3=column and rgb(169,184,199) or rgb(126,161,182)
        f.BackgroundTransparency=column and .38 or .22
        f.BorderSizePixel=0
        f.Position=UDim2.fromScale(x,y)
        f.Size=UDim2.fromScale(w,h)
        f.Parent=gui
    end
    for i=1,across do line(i/(across+1)-.004,0,.008,1) end
    for i=1,along do line(0,i/(along+1)-.002,1,.004) end
end

-- Only the already existing Lens Relay's three service strips are tracked.
-- The two-document accent is local and is never a new site or interaction.
local lensService,lensAccent
local function rememberLens(model)
    local strips={}
    for i=-1,1 do
        local stripe=model:FindFirstChild("RelayServiceStrip_"..i)
        if not stripe then return end
        strips[i+2]={part=stripe,color=stripe.Color,transparency=stripe.Transparency}
    end
    lensService,lensAccent=strips,false
end
local function chronicleAccent(p,mode,pos)
    if not lensService then return end
    local lab=A.byId.lab
    local active=false
    if p.system=="nacre" and mode=="space" and pos and A.chronicleStage then
        active=A.chronicleStage(p)==2 and (pos-lab.pos).Magnitude<=lab.radius
    end
    if lensAccent==active then return end
    lensAccent=active
    for i,row in ipairs(lensService) do
        local color=row.color
        local alpha=row.transparency
        if active then
            if i==1 then color=rgb(153,219,235)
            elseif i==3 then color=rgb(237,185,118)
            else alpha=.72 end
        end
        if row.part.Color~=color then row.part.Color=color end
        if row.part.Transparency~=alpha then row.part.Transparency=alpha end
    end
end

local function outposts()
    local b=A.byId.belt.pos
    for i=1,9 do
        local cf=C(b)*R(0,2.4*i,.45)*C(26,rand(0,29),0)
        -- Keep the cobalt landmark at the same radius, but let its mineral
        -- faces catch real light rather than making the entire cluster emissive.
        local material=i==1 and neon or Enum.Material.Glass
        local crystal=part(space,cf,V(8,rand(26,51),9),i==1 and rgb(77,169,193) or (i%3==0 and rgb(116,187,203) or rgb(48,111,139)),material,"wedge")
        if i==1 then crystal.Transparency=.23 else crystal.Reflectance=.08 end
    end
    local lab=C(A.byId.lab.pos)*R(.32,-.6,.18)
    Civil.place("Prism",space,lab*C(0,-70,0),3,"spectrum")
    rememberLens(Civil.place("Relay",space,lab*C(0,62,0),3.5,"spectrum","Исследования"))
    Civil.place("Parallax",space,lab*C(0,36.5,-43),2.2,"spectrum")
    -- Four dark radial joints distinguish the laboratory frame from its optics.
    local length=2*82*math.tan(math.pi/24)
    for i=1,24 do
        local section=lab*R(0,i*math.pi*2/24,0)*C(0,0,82)
        local joint=i%6==0
        part(space,section,V(length*1.01,14,9),joint and rgb(62,78,101) or rgb(142,164,183),joint and Enum.Material.DiamondPlate or Enum.Material.Metal)
    end
    ring(space,lab,76,2,2,24,cyan,neon,.21)
    local column=part(space,lab,V(18,107,18),rgb(83,104,128),Enum.Material.DiamondPlate)
    scienceGrid(column,Enum.NormalId.Front,2,4,true)
    scienceGrid(column,Enum.NormalId.Back,2,4,true)
    local optics=ball(space,lab.Position,40,rgb(87,155,185),Enum.Material.Glass)
    optics.Reflectance=.13
    for i=0,3 do
        local base=lab*R(0,i*math.pi/2,0)
        part(space,base*C(43,0,0),V(80,7,11),rgb(49,62,82),Enum.Material.DiamondPlate)
        local array=part(space,base*C(0,34,48),V(34,3,83),i%2==0 and rgb(49,92,136) or rgb(67,95,142),Enum.Material.Glass)
        array.Reflectance=.12
        -- All four lower faces read as photovoltaic cells from normal flight
        -- approach. Two opposing top faces also show instrumented cell grids.
        scienceGrid(array,Enum.NormalId.Bottom,3,5,false)
        if i%2==0 then scienceGrid(array,Enum.NormalId.Top,3,5,false) end
        part(space,base*C(0,36,48),V(1,1,77),rgb(155,182,193),Enum.Material.Metal).Transparency=.12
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
        -- Inactive station plating, not a fully illuminated service facade.
        -- The small surviving emergency marker in Detail.discovery stays lit.
        local oxidized=i%2==0
        part(space,cf*C(0,0,-12),V(42,30,2),oxidized and rgb(137,101,79) or rgb(122,126,126),
            oxidized and Enum.Material.CorrodedMetal or Enum.Material.Metal)
        part(space,cf*C(0,-16,2),V(21,8,33),steel)
    end
end

local function surface()
    local base=A.surface
    part(ground,C(base-V(0,24,0)),V(2000,22,2000),rgb(130,174,195),Enum.Material.Glacier)
    -- Six shallow, translucent, broad ice patches; these are contained within
    -- the floor footprint and never act as obstacles or new landing targets.
    for i=1,6 do
        local a=i*math.pi/3
        local center=base+V(420*math.sin(a),-12.94,420*math.cos(a))
        local patch=part(ground,C(center)*R(0,a,math.pi/2),V(.08,420,680),i%2==0 and rgb(200,218,224) or rgb(104,151,179),Enum.Material.Ice,"cylinder")
        patch.Transparency=.63
    end
    -- Ice fields follow broad geographic belts, not alternating random blocks.
    local strata={rgb(129,175,199),rgb(172,208,221),rgb(206,225,230),rgb(115,158,187)}
    Civil.place("Strata",ground,C(base+V(31,-13,-36))*R(0,-.7,0),3)
    for i=1,70 do
        local a=i*2.4
        local r=rand(790,955)
        local h=rand(80,405)
        local cf=C(base+V(r*math.sin(a),h*.5-21,r*math.cos(a)))*R(0,a,rand(-.48,.48))
        local belt=math.floor((a%(math.pi*2))/(math.pi*.5))+1
        local color=strata[belt]:Lerp(rgb(218,232,236),math.clamp((h-160)/350,0,.52))
        local mat=h<150 and Enum.Material.Ice or Enum.Material.Glacier
        local w,d=rand(115,255),rand(100,270)
        -- Diagonal slopes and low rounded moraine, contained in the original
        -- decorative WedgePart box. Keep the exact old random-number sequence.
        local mound=i%5==0
        local height=h*(mound and .46 or (.62+.14*(math.sin(a*2)+1)))
        local turn=(i%2==0 and math.pi or 0)+.38*math.sin(3*a)
        local c,s=math.abs(math.cos(turn)),math.abs(math.sin(turn))
        local fit=math.min(1,w/(c*w+s*d),d/(s*w+c*d))
        part(ground,cf*C(0,-(h-height)*.5,0)*R(0,turn,0),V(w*fit,height,d*fit),color,mat,mound and "ball" or "wedge")
    end
    for _,v in ipairs(A.samples) do
        local cf=C(base+v)
        ring(ground,cf*C(0,-12,0),42,2,1,14,rgb(103,185,203),neon,.48)
        Civil.place("FrostFan",ground,cf*C(0,-9,0),4.4)
    end
    local orb=ball(ground,base+V(680,450,-1700),650,rgb(208,115,91),Enum.Material.SmoothPlastic)
    M.glow(orb,1040,gold,.35)
end

local mint=rgb(88,255,177)
local violet=rgb(198,126,255)
local gateOptics={}
local function gateway(site)
    local axis=CFrame.lookAt(site.pos,Vector3.zero)*R(math.pi/2,0,0)
    Civil.place("Waymark",space,axis*C(91,23,0)*R(-math.pi/2,0,0),4)
    local glow=site.tag=="ГАЛАКТИКА" and violet or mint
    if site.tag=="ГАЛАКТИКА" then
        ring(space,axis*C(0,-14,0),116,4,4,12,gold,neon,.26)
        ring(space,axis*C(0,14,0),128,3,7,12,violet,neon,.22)
    end
    -- Six service bays interrupt the metal collar, while the route ribbon
    -- keeps its original mint/violet code and exact geometry.
    local length=2*90*math.tan(math.pi/24)
    for i=1,24 do
        local section=axis*R(0,i*math.pi*2/24,0)*C(0,0,90)
        local joint=i%4==0
        part(space,section,V(length*1.01,24,16),joint and rgb(67,82,102) or rgb(126,149,169),joint and Enum.Material.DiamondPlate or Enum.Material.Metal)
    end
    ring(space,axis,79,3,7,24,glow,neon,.18)
    ring(space,axis,65,1,1,24,glow,neon,.54)
    for i=0,5 do
        local arm=axis*R(0,i*math.pi/3,0)*C(0,0,98)
        for j=-1,1 do
            local lamp=part(space,arm*C(j*6,22,0),V(3,3,26-math.abs(j)*8),glow,neon)
            lamp.Transparency=j==0 and .10 or .34
        end
        part(space,arm,V(22,42,37),rgb(49,62,81),Enum.Material.DiamondPlate)
        part(space,arm*C(0,0,11),V(23,43,5),rgb(171,138,84),Enum.Material.Metal)
        part(space,arm*C(0,0,-13),V(23,44,2),glow,neon).Transparency=.27
    end
    local core=ball(space,site.pos,9,glow,neon)
    -- Soft local corona, not the native radial flare. The original emissive
    -- core and route-coloured ring remain at full strength for navigation.
    local halo=M.glow(core,128,glow,1,"rbxasset://textures/ui/InGameMenu/BackgroundGlow.png")
    gateOptics[space]=gateOptics[space] or {}
    table.insert(gateOptics[space],{image=halo,pos=site.pos,alpha=1})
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
    ring(space,C(0,0,53)*R(math.pi/2,0,0),189,5,12,32,mint,neon,.24)
    for i=-1,1,2 do
        for j=-1,1,2 do
            local tower=C(i*96,j*90,45)*R(0,0,-i*j*.68)
            part(space,tower,V(26,158,36),rgb(66,86,98),Enum.Material.DiamondPlate)
            for floor=0,5 do
                -- End markers remain mint; intermediate floors read as industrial
                -- structural bands instead of six equally luminous stripes.
                local navigation=floor==0 or floor==5
                local lit=floor==1 or floor==4
                local band=part(space,tower*C(0,j*(floor*10+12),0),V(27,3,37),(navigation or lit) and mint or rgb(130,151,154),(navigation or lit) and neon or Enum.Material.Metal)
                if navigation or lit then band.Transparency=navigation and .10 or .36 end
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
        ring(space,band,66+i*7,4,8,16,({rgb(73,65,91),rgb(95,83,115),rgb(116,102,136)})[i+1],i==0 and Enum.Material.DiamondPlate or Enum.Material.Metal)
        ring(space,band,62+i*7,1,4,16,violet,neon,.16+i*.08)
    end
    local lens=ball(space,archive.Position,32,rgb(120,92,167),Enum.Material.Glass)
    lens.Reflectance=.11
    M.glow(lens,155,violet,.34)
    local twin=ball(space,sys.sun+V(1240,390,500),630,violet,neon)
    M.glow(twin,2200,violet,.16)
    for i=1,8 do
        local spoke=C(0,0,56)*R(0,0,i*math.pi/4)
        part(space,spoke*C(0,190,0),V(16,87,28),i%2==0 and rgb(48,46,65) or rgb(65,54,78),Enum.Material.DiamondPlate)
        part(space,spoke*C(0,225,0),V(18,6,32),violet,neon).Transparency=i%2==0 and .17 or .37
        part(space,spoke*C(0,257,0),V(3,60,3),gold,neon).Transparency=.32
    end
    ring(space,C(0,0,56)*R(math.pi/2,0,0),190,5,4,24,violet,neon,.30)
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
    local strata={rgb(71,47,51),rgb(92,59,48),rgb(54,47,61),rgb(80,57,65)}
    for i=1,52 do
        local a=i*2.4
        local h=rand(110,354)
        local rim=C(base)*R(0,a,0)*C(0,h*.5-38,rand(840,955))
        local belt=math.floor((a%(math.pi*2))/(math.pi*.5))+1
        local color=strata[belt]:Lerp(rgb(121,85,70),math.clamp((h-170)/360,0,.37))
        part(caldera,rim*R(.12,0,rand(-.3,.3)),V(rand(135,242),h,190),color,h<175 and Enum.Material.Basalt or Enum.Material.Rock,"wedge")
        if i%3==0 then
            part(caldera,rim*C(0,-28,-83),V(6,h*.57,6),magma,neon).Transparency=.22
        end
    end
    for i=1,8 do
        local stream=C(base)*R(0,i*math.pi/4,0)*C(0,-13.7,125)
        for segment=1,7 do
            stream=stream*R(0,rand(-.42,.42),0)
            local heat=(8-segment)/7
            local lava=part(caldera,stream*C(0,0,54),V(rand(3,10),.3,113),rgb(155,49,28):Lerp(magma,heat),neon)
            lava.Transparency=.13+(1-heat)*.22
            stream=stream*C(0,0,108)
            part(caldera,stream*C(18,1,0)*R(.2,0,.2),V(18,6,28),rgb(71,52,54):Lerp(obsidian,heat),Enum.Material.Basalt)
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

local signalCount,signalWidth
function Scene.signals(count,scan)
    -- Caldera is built at most once; its beacon visuals survive local detaches.
    if #lamps==0 then return end
    local width=2+(scan or 0)*6
    if count==signalCount then
        -- During a scan only the live beam changes; quiet snapshots do nothing.
        local lamp=lamps[count+1]
        if lamp and width~=signalWidth then lamp.beam.Size=V(width,155,width) end
        signalWidth=width
        return
    end
    for i,lamp in ipairs(lamps) do
        local done=i<=count
        local current=i==count+1
        local color=done and cyan or current and gold or violet
        lamp.gem.Color=color
        lamp.glow.ImageColor3=color
        lamp.beam.Color=color
        lamp.beam.Transparency=done and .26 or current and .58 or .91
        local beamWidth=current and width or 2
        lamp.beam.Size=V(beamWidth,155,beamWidth)
    end
    signalCount,signalWidth=count,width
end

local function sector(sys)
    local folder=Instance.new("Folder")
    folder.Name=sys.id
    space=folder
    local oldFreight
    if sys.id=="rune" then
        for _,rock in ipairs(rocks[sys.id] or {}) do
            if rock.cluster=="runeShards" and rock.kind=="scrap" and (not oldFreight or rock.size>oldFreight.size) then oldFreight=rock end
        end
    end
    for i,rock in ipairs(rocks[sys.id] or {}) do
        -- New remote formations must not perturb the old planets, outposts
        -- or later sector compositions that share the scene RNG.
        local original=rng
        if rock.cluster then rng=Random.new(2707+i) end
        stone(rock.pos,rock.size,i,rock.kind,rock==oldFreight)
        rng=original
    end
    for _,zone in ipairs(A.patrols or {}) do
        if zone.base and zone.system==sys.id then
            Detail.pirateBase(space,C(zone.pos)*R(.18,.5,0),zone.name,zone.risk)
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
    if not (PortHubGeometry.enabled and sys.id=="outlands") then
    Civil.place("Exchange",space,C(75,35,-8),4,portLivery,"Поручения")
    if sys.id=="thalas" then Civil.place("Lantern",space,C(54,44.4,-17),3,"artel") end
    Civil.place("Harbor",space,C(0,0,122)*R(math.pi/2,0,0),3.5,portLivery)
    end
    -- Optional enlargement is activated only with the matched authoritative
    -- obstacle zones. The existing dock core, camera and Haven stay untouched.
    if PortHubGeometry.enabled and PortHubGeometry[sys.id] then
        Detail.portHub(space,sys.id,PortHubGeometry[sys.id])
    end
    local sun=ball(space,sys.sun,1020,sys.id=="thalas" and mint or rgb(255,220,145),neon)
    M.glow(sun,6300,sys.id=="thalas" and mint or gold,.06)
    M.glow(sun,3400,rgb(255,243,216),.1)
    for _,site in ipairs(sys.sites) do if site.to then gateway(site) end end
    if sys.id=="thalas" then
        tradeSector(sys)
    elseif sys.id=="rune" then
        rimSector(sys)
    elseif A.settlement and A.settlement.enabled and sys.id==A.settlement.system then
        -- Public, charted districts. The server owns every collision envelope.
        for _,row in ipairs(A.settlement.districts) do
            Detail.settlementDistrict(space,C(row.pos),row.model)
        end
    elseif A.raid and A.raid.enabled and sys.id==A.raid.system then
        -- The charted port, gateways and static debris above are the entire
        -- background here. Never try to build the unrelated Nacre planets.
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

-- Haven is a shared server collision model. Only its local client colours
-- change with the region: never modify Material, collision, shape or position.
-- Keep navigation Beacons, Guides and Edges at their original signal colours.
local havenPalette={
    thalas={shadow=rgb(40,61,52),frame=rgb(111,107,79),trim=rgb(181,158,111),lamp=rgb(115,224,153),window=rgb(236,165,94)},
    rune={shadow=rgb(45,42,64),frame=rgb(84,91,117),trim=rgb(170,183,208),lamp=rgb(178,150,231),window=rgb(162,186,225)},
}
local havenMetal={Inset="shadow",Spine="shadow",Habitat="shadow",Keel="shadow",Apron="shadow",Dock="frame",Bay="frame",Panel="frame"}
local havenParts,havenRegion,legacyHaven
-- Dock camera looks toward +X: embellish only the five inner Bay faces and
-- the inner face of the right-hand Spine, not every surface of the station.
-- These neutral, nonemissive seams stay legible in all three liveries.
local function detailHavenFace(p)
    local spine=p.Name=="Spine"
    if p.Position.X<=0 or (not spine and p.Name~="Bay") or p:FindFirstChild("Perigee_HavenSeams") then return end
    local gui=Instance.new("SurfaceGui")
    gui.Name="Perigee_HavenSeams"
    gui.Face=Enum.NormalId.Left
    gui.AlwaysOnTop=false
    gui.LightInfluence=.82
    gui.MaxDistance=280
    gui.SizingMode=Enum.SurfaceGuiSizingMode.FixedSize
    gui.CanvasSize=Vector2.new(spine and 980 or 160,spine and 270 or 190)
    gui.Parent=p
    local function seam(x,y,w,h)
        local f=Instance.new("Frame")
        f.Name="TechnologySeam"
        f.BackgroundColor3=rgb(153,168,173)
        f.BackgroundTransparency=.45
        f.BorderSizePixel=0
        f.Position=UDim2.fromScale(x,y)
        f.Size=UDim2.fromScale(w,h)
        f.Parent=gui
    end
    if spine then
        for i=1,5 do seam(i/6-.0015,.08,.003,.84) end
        seam(.02,.10,.96,.012)
        seam(.02,.88,.96,.012)
    else
        -- Recessed service door outline, away from the original upper lamps.
        seam(.12,.22,.018,.65)
        seam(.862,.22,.018,.65)
        seam(.12,.22,.76,.018)
        seam(.12,.852,.76,.018)
        seam(.18,.61,.64,.012)
    end
end

local function retintHaven(id)
    if havenRegion==id then return end
    if not havenParts then
        local model=workspace:FindFirstChild("Haven")
        if not model then return end
        legacyHaven=model;havenParts={}
        local brightRib=rgb(172,198,213)
        for _,p in ipairs(model:GetChildren()) do
            if p:IsA("BasePart") then
                local role
                if p.Material==neon then
                    role=p.Name=="Lamp" and "lamp" or p.Name=="Window" and "window" or nil
                else
                    role=havenMetal[p.Name]
                    if p.Name=="Rib" then role=p.Color==brightRib and "trim" or "frame" end
                end
                if role then table.insert(havenParts,{part=p,original=p.Color,role=role}) end
                detailHavenFace(p)
            end
        end
    end
    -- Local-only: do not leave the former mesh, its seams, the native body
    -- collisions or the old Haven-only HUD occluder at the replacement berth.
    if PortHubGeometry.enabled and id=="outlands" then
        legacyHaven.Parent=nil
    elseif legacyHaven.Parent~=workspace then
        legacyHaven.Parent=workspace
    end
    local palette=havenPalette[id]
    for _,row in ipairs(havenParts) do
        local color=palette and palette[row.role] or row.original
        if row.part.Color~=color then row.part.Color=color end
    end
    havenRegion=id
end

-- Interior-only local lighting; orbital palette and effects are restored verbatim.
local walkLight
function Scene.walkLighting(active)
    if active then
        if walkLight then return end
        walkLight={
            Brightness=Light.Brightness,Ambient=Light.Ambient,OutdoorAmbient=Light.OutdoorAmbient,
            ColorShift_Top=Light.ColorShift_Top,ColorShift_Bottom=Light.ColorShift_Bottom,
            ExposureCompensation=Light.ExposureCompensation,GlobalShadows=Light.GlobalShadows,bloom={}
        }
        Light.Brightness=1.05
        Light.Ambient=rgb(65,70,80)
        Light.OutdoorAmbient=rgb(42,47,56)
        Light.ColorShift_Top=rgb(0,0,0)
        Light.ColorShift_Bottom=rgb(0,0,0)
        Light.ExposureCompensation=-.20
        Light.GlobalShadows=true
        for _,fx in ipairs(Light:GetChildren()) do
            if fx:IsA("BloomEffect") then walkLight.bloom[fx]=fx.Intensity;fx.Intensity=math.min(fx.Intensity,.08) end
        end
    elseif walkLight then
        local saved=walkLight;walkLight=nil
        for k,v in pairs(saved) do if k~="bloom" then Light[k]=v end end
        for fx,value in pairs(saved.bloom) do if fx.Parent==Light then fx.Intensity=value end end
    end
end
local sceneId,sceneSurface
function Scene.setLocation(id,active)
    retintHaven(id)
    -- Dock, space and recovery share the same orbital scene. No detach/re-add
    -- of the cached environment or lighting changes on camera-only mode changes.
    if id==sceneId and active==sceneSurface then return end
    local sys=A.systems[id]
    space.Parent=nil
    space=sectors[id] or sector(sys)
    -- Recompose the same 52 cached billboards only on an actual system cut.
    if id~=sceneId then retintNebula(id) end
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

local function updateGateOptics(parent,eye)
    local gates=parent and gateOptics[parent]
    if not gates or not eye then return end
    for _,g in ipairs(gates) do
        -- At docking distance even 128m spans much of the viewport. Fade
        -- just the nonfunctional halo smoothly; do not dim core or lamps.
        local t=math.clamp(((eye-g.pos).Magnitude-60)/120,0,1)
        local alpha=1-.80*t*t*(3-2*t)
        if g.alpha~=alpha then g.image.ImageTransparency=alpha;g.alpha=alpha end
    end
end

function Scene.nebula(id,mode,eye,dt,transition)
    local parent=mode=="space" and not transition and not sceneSurface and sceneId==id and sectors[id] or nil
    updateGateOptics(parent,eye)
    NebulaDetail.update(NebulaField,parent,id,eye,dt,Light)
end

-- An own-station projection is a local visual, never a shared physical plot.
-- Only the authoritative snapshot can select one; no claim or target is created.
local stationProjection,stationProjectionKey,stationProjectionStatus
local function productionRevision(cfg,station,level)
    if not (cfg and cfg.production==true and level==3 and station) then return nil end
    local production=station.production
    if type(production)~="table" then return nil end
    local n=production.revision
    if (n==0 or n==1 or n==2 or n==3) and production.installed==(n==3) then return n end
end
local productionCaption={
    [0]="СБОР  •  0/3",[1]="СБОРКА  •  1/3",[2]="ДОСТАВКА  •  2/3",[3]="МОДУЛЬ ВВЕДЁН  •  3/3",
}
local function projectionStatus(revision)
    local status=stationProjectionStatus
    if not status or status.revision==revision then return end
    status.revision=revision
    local label=status.label
    if label then
        label.Text=status.original..(revision~=nil and "\n"..productionCaption[revision] or "")
        label.TextWrapped=revision~=nil
        status.sign.Size=UDim2.fromOffset(168,revision~=nil and 38 or 24)
    end
    -- These are the existing decorative wing strips, not new lights or
    -- navigation markers. Progress changes a static two-step visual pattern;
    -- the text and installed geometry distinguish the final committed stage.
    for i,lamp in pairs(status.lamps) do
        lamp.part.Transparency=revision==nil and lamp.original or (revision>=i and .20 or .55)
    end
end
local function updateStationProjection(p,mode,station)
    local cfg=A.settlement
    local level=station and station.level
    local row=cfg and cfg.districtById and station and cfg.districtById[station.district]
    local docked=mode=="dock"
    local valid=cfg and cfg.enabled and p.system==cfg.system and row and row.previewPos and station.valid~=false
        and (docked or (mode=="space" and not (PortHubGeometry.enabled and p.system=="outlands"))) and (level==1 or level==2 or level==3)
    local parent=valid and (docked and workspace or sectors[cfg.system]) or nil
    local revision=productionRevision(cfg,station,level)
    -- V1 commissioning is one universal durability-acknowledged prefix.
    -- The district merely selects its existing visual style, not a purchased
    -- branch or new entitlement. Pending saves never advance the display.
    local installed=revision==3
    local factory=cfg and cfg.tycoon==true and type(station and station.tycoon)=="table" and station.tycoon.active==true
    local key=parent and (mode..":"..row.id..":"..level..(installed and ":commissioned" or "")..(factory and ":factory" or "")) or nil
    if key==stationProjectionKey then projectionStatus(revision);return end
    if stationProjection then stationProjection:Destroy();stationProjection=nil end
    stationProjectionStatus=nil
    stationProjectionKey=key
    if not parent then return end
    -- Dock: miniature in the existing camera's clear, upper-right volume.
    -- Space: world chart's reserved *visual* anchor, clear of route/colliders.
    local scale=docked and .105 or 1
    local origin=docked and C(14,5,15)*R(0,-.55,0) or C(row.previewPos)
    local model,lamps=Detail.shipyardR2(nil,origin,level,row.model,factory,installed)
    if not model then stationProjectionKey=nil;return end
    if scale~=1 then model:ScaleTo(scale) end
    local anchor
    stationProjectionStatus={lamps=lamps,revision=nil}
    for _,part in ipairs(model:GetChildren()) do
        if part:IsA("BasePart") then
            part.LocalTransparencyModifier=.30
            anchor=anchor or part
        end
    end
    if anchor then
        local sign=Instance.new("BillboardGui")
        sign.Name="OwnStationProjection"
        sign.Size=UDim2.fromOffset(168,24)
        sign.StudsOffsetWorldSpace=V(0,scale*48,0)
        sign.MaxDistance=docked and 80 or 1400
        sign.AlwaysOnTop=false
        sign.LightInfluence=0
        sign.Parent=anchor
        local caption=Instance.new("TextLabel")
        caption.Size=UDim2.fromScale(1,1)
        caption.BackgroundTransparency=.24
        caption.BackgroundColor3=dark
        caption.BorderSizePixel=0
        caption.TextColor3=rgb(204,222,230)
        caption.TextStrokeTransparency=.55
        caption.Font=Enum.Font.GothamMedium
        caption.TextSize=12
        caption.Text="ПРОЕКЦИЯ  •  L"..level
        caption.Parent=sign
        stationProjectionStatus.label=caption
        stationProjectionStatus.sign=sign
        stationProjectionStatus.original=caption.Text
    end
    projectionStatus(revision)
    model.Parent=parent
    stationProjection=model
end

-- Cargo markers are entirely snapshot-owned. No local spawn, persistence,
-- ownership or interaction. Replace only on visibility/event changes.
local raidCargo={}
function Scene.raid(p,mode,state)
    local cfg=A.raid
    local parent=cfg and cfg.enabled and p.system==cfg.system and sceneId==cfg.system and mode=="space"
        and not sceneSurface and sectors[cfg.system] or nil
    local event=state and state.eventId
    local available={}
    if parent and type(event)=="string" and #event>0 and type(state.markers)=="table" then
        for i,row in ipairs(state.markers) do
            if i>4 then break end
            local index=row.index
            local key=row.id
            if type(index)=="number" and index>=1 and index<=4 and index%1==0
                and key==event..":"..tostring(index) and typeof(row.pos)=="Vector3" then
                available[key]=row.pos
            end
        end
    end
    -- Dispose old-event markers first, so even a complete replacement never
    -- exceeds four resident cargo models (not just four after the update).
    for key,obj in pairs(raidCargo) do
        if not available[key] then obj.model:Destroy();raidCargo[key]=nil end
    end
    for key,pos in pairs(available) do
        local obj=raidCargo[key]
        if not obj then
            raidCargo[key]={model=RaidDetail.cargo(parent,C(pos)),pos=pos}
        elseif obj.pos~=pos then
            obj.model:PivotTo(C(pos));obj.pos=pos
        end
    end
end

-- The guide already reveals the current neutral observation within 850 m.
-- Visualize that same point, not another target; cache one model per note.
local surveyViews,activeSurvey={},nil
local function neutralObservation(p,mode,pos)
    local note=mode=="space" and A.neutralNext(p) or nil
    local dist=note and note.system==p.system and (pos-note.pos).Magnitude or math.huge
    local parent=dist<850 and sectors[note.system] or nil
    local selected=parent and surveyViews[note.id] or nil
    if parent and not selected then
        local model=Detail.neutralObservation(nil,C(note.pos)*R(.18,.45,.12),note.id)
        if model then selected={model=model,parts={},fade=nil};surveyViews[note.id]=selected
            for _,part in ipairs(model:GetChildren()) do if part:IsA("BasePart") then table.insert(selected.parts,part) end end
        end
    end
    if activeSurvey~=selected then
        if activeSurvey then activeSurvey.model.Parent=nil end
        activeSurvey=selected
    end
    if selected then
        local t=math.clamp((dist-600)/250,0,1)
        local fade=math.floor(t*t*(3-2*t)*1000+.5)/1000
        if selected.fade~=fade then
            for _,part in ipairs(selected.parts) do part.LocalTransparencyModifier=fade end
            selected.fade=fade
        end
        if selected.model.Parent~=parent then selected.model.Parent=parent end
    end
end

local personal=Instance.new("Folder")
personal.Name="Ward7"
local lastPattern,folder
function Scene.ward(p,mode,now,pos,station)
    chronicleAccent(p,mode,pos)
    updateStationProjection(p,mode,station)
    neutralObservation(p,mode,pos)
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
        local distance=(a-eye).Magnitude
        if distance>1600 then continue end
        local blast=kind=="impact" or kind=="boom"
        local obj
        if blast then
            obj=ball(workspace,a,5,gold,neon)
            local d=kind=="boom" and 66 or 27
            M.glow(obj,d*2,gold,.24)
            Tween:Create(obj,TweenInfo.new(.48),{Size=V(d,d,d),Transparency=1}):Play()
            if kind=="impact" then
                if distance<900 then Fx.hit(distance) end
            else sound(workspace,"impact_explosion_03.mp3",.18,.85) end
        else
            local width=kind=="rocket" and 2 or .65
            local color=kind=="enemy" and red or kind=="rocket" and gold or cyan
            local length=(a-b).Magnitude
            if length<.01 then continue end
            obj=part(workspace,CFrame.lookAt((a+b)*.5,b),V(width,width,length),color,neon)
            Tween:Create(obj,TweenInfo.new(.15),{Transparency=1}):Play()
            if kind=="laser" and distance<80 then sound(workspace,"action_get_up.mp3",.08,3.8) end
        end
        Debris:AddItem(obj,blast and .48 or .16)
    end
end
return Scene
