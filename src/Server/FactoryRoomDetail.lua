-- Authoritative presentation only: six compartments in the main personal base.
-- No ownership, wallet, production, cargo or entitlement is administered here.
local F={}
local V=Vector3.new
F.buildConsole=V(101,3,-27)
F.buildRadius=5
F.loadingConsole=V(172,3,-27)
local C=Color3.fromRGB
local dark,steel,light=C(35,47,63),C(91,110,132),C(127,140,151)
local cyan,amber,green,blue=C(70,152,163),C(179,132,71),C(84,150,108),C(93,126,167)
local ivory=C(183,191,194)
local function part(parent,center,name,x,y,z,w,h,d,color,solid,material)
    local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.Size=V(w,h,d);p.CFrame=CFrame.new(center+V(x,y,z))
    p.Color=color;p.Material=material or Enum.Material.Metal;p.CanCollide=solid;p.CanTouch=false;p.CanQuery=solid;p.CastShadow=solid;p.Parent=parent
    return p
end
local function sign(p,text,face,col,large)
    local gui=Instance.new("SurfaceGui");gui.Name="ConsoleSign";gui.Face=face or Enum.NormalId.Front;gui.AlwaysOnTop=false
    gui.MaxDistance=large and 132 or 45;gui.CanvasSize=Vector2.new(900,200);gui.Parent=p
    local label=Instance.new("TextLabel");label.Size=UDim2.fromScale(1,1);label.BackgroundColor3=dark
    label.TextColor3=col or ivory;label.TextScaled=true;label.Font=Enum.Font.GothamBold;label.TextWrapped=true;label.Text=text;label.Parent=gui
    return label
end
local function marker(model,c,name,x,z,text,color,y,w,face)
    local horizontal=face==Enum.NormalId.Left or face==Enum.NormalId.Right
    local panel=part(model,c,name,x,y or 8,z,horizontal and .18 or (w or 18),1.75,horizontal and (w or 18) or .18,dark,false)
    local title=sign(panel,text,face,color,true)
    part(model,c,name.."Light",x,(y or 8)-1.0,z,horizontal and .26 or (w or 18),.14,horizontal and (w or 18) or .26,color,false,Enum.Material.Neon)
    return title
end
local function floorPad(m,c,name,x,z,w,d,col)
    part(m,c,name,x,.065,z,w,.13,d,C(48,58,66),false,Enum.Material.SmoothPlastic)
    for _,s in ipairs({-1,1}) do
        part(m,c,name.."Edge",x+s*(w/2-.4),.15,z,.55,.045,d-.7,col,false,Enum.Material.Neon)
        part(m,c,name.."Edge",x,.15,z+s*(d/2-.4),w-1.42,.045,.55,col,false,Enum.Material.Neon)
    end
end
local function kiosk(m,c,name,x,z,face,text,col)
    part(m,c,name.."Foot",x,.48,z,3.8,.96,2.8,steel,true)
    part(m,c,name.."Stand",x,1.9,z,1.5,2.6,1.5,light,true)
    local horizontal=face==Enum.NormalId.Left or face==Enum.NormalId.Right
    local screen=part(m,c,name.."Screen",x,3.2,z,horizontal and .65 or 3.1,1.6,horizontal and 3.1 or .65,dark,true)
    local label=sign(screen,text,face,col,false)
    part(m,c,name.."Trim",x,4.08,z,horizontal and .82 or 3.1,.12,horizontal and 3.1 or .82,col,false,Enum.Material.Neon)
    return label
end
local canonicalShipModels
local function ship(m,c,x,z,shipId,shipName)
    -- StarterPlayerScripts owns the single canonical model factory. It is
    -- pure instance construction, valid on both server and client. Keep
    -- it as the source of truth instead of cloning any player-owned object
    -- or inventing an additional ship. The caller has verified ownership.
    if not canonicalShipModels then
        local scripts=game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
        local perigee=scripts and scripts:FindFirstChild("Perigee")
        local source=assert(perigee and perigee:FindFirstChild("Models"),"canonical vessel renderer missing")
        canonicalShipModels=require(source)
    end
    local hull=canonicalShipModels.ship(nil,shipId,false,{})
    hull.Name="ParkedOwnedHull_"..shipId
    -- Display the stock canonical hull of this selected owned type, not a
    -- simulated flight object. Keep the same static body/detail pieces.
    local core
    for _,obj in ipairs(hull:GetDescendants()) do
        if obj:IsA("BasePart") then
            if not core then core=obj end
        elseif obj:IsA("Trail") or obj:IsA("BillboardGui") or obj:IsA("Attachment") or obj:IsA("ParticleEmitter") then
            obj:Destroy()
        end
    end
    core=assert(core,"canonical vessel missing geometry")
    hull:ScaleTo(3.50)
    -- A conservative hull bound computes actual height above the pad,
    -- including swept wings, heavy armor and other rotated components.
    local lo,hi=V(math.huge,math.huge,math.huge),V(-math.huge,-math.huge,-math.huge)
    for _,obj in ipairs(hull:GetChildren()) do
        if obj:IsA("BasePart") then
            local half=obj.Size*.5
            for _,a in ipairs({-1,1}) do for _,b in ipairs({-1,1}) do for _,d in ipairs({-1,1}) do
                local point=obj.CFrame:PointToWorldSpace(V(a*half.X,b*half.Y,d*half.Z))
                lo=lo:Min(point);hi=hi:Max(point)
            end end end
        end
    end
    local offset=c+V(x-(lo.X+hi.X)*.5,.65-lo.Y,z-(lo.Z+hi.Z)*.5)
    hull:PivotTo(CFrame.new(offset))
    -- At the calibrated size, major original hull surfaces themselves are
    -- solid (not an oversized proxy). Thin paint, glow and small details
    -- remain inert, preserving the existing circulation/boarding route.
    for _,obj in ipairs(hull:GetChildren())do
        if obj:IsA("BasePart") then
            local s=obj.Size
            local solid=obj==core or obj.Material~=Enum.Material.Neon
                and math.min(s.X,s.Y,s.Z)>=1.8 and math.max(s.X,s.Y,s.Z)>=5
            obj.CanCollide=solid;obj.CanQuery=solid
        end
    end
    local bottom=core.Position.Y-c.Y-core.Size.Y*.5
    for _,side in ipairs({-1,1}) do
        local height=math.max(.15,bottom-.13)
        part(m,c,"MaintenanceCradle",core.Position.X-c.X,.13+height*.5,core.Position.Z-c.Z+side*6.3,
            core.Size.X*.79,height,4.2,steel,true)
    end
    hull.Parent=m
    local zp=z-31
    part(m,c,"BerthPlaquePost",x,1.3,zp,.5,2.6,.5,dark,false)
    marker(m,c,"OwnedShipSign",x,zp,shipName,cyan,3.55,9)
end

-- R2 plan: separate rooms off an axial pedestrian corridor.
-- Doors are actual gaps in collision walls; high cargo conduits do not
-- create walkable exits. Floor/ceiling only exist in the built compartments.
local purple=C(150,127,162)
local mint=C(91,156,132)
local steelWall=C(54,63,72)
local roofCol=C(46,54,65)
local H=48
local function portal(x,w,low,high) return {x-w/2,x+w/2,low or 0,high or 15} end
local function fixtureLight(m,c,name,x,z,y,color)
    local p=part(m,c,name,x,y,z,7,.25,1.1,C(131,139,145),false,Enum.Material.SmoothPlastic)
    local l=Instance.new("PointLight");l.Enabled=true;l.Range=48;l.Brightness=.62;l.Color=color;l.Shadows=false;l.Parent=p
end
-- Per-construction ownership of each bulkhead interval. A shorter adjoining room
-- may share only part of a longer wall; keep its exposed end caps intact.
local wallPlans=setmetatable({},{__mode="k"})
local function wall(m,c,name,alongX,fixed,a,b,opens,color)
    local shellRoot=m.Parent
    local plans=wallPlans[shellRoot] or {};wallPlans[shellRoot]=plans
    local key=(alongX and "z" or "x")..fixed
    local used=plans[key] or {};plans[key]=used
    local free={{a,b}}
    for _,v in ipairs(used) do
        local remaining={}
        for _,q in ipairs(free) do
            if v[1]>=q[2] or v[2]<=q[1] then table.insert(remaining,q)
            else
                if q[1]<v[1] then table.insert(remaining,{q[1],v[1]}) end
                if q[2]>v[2] then table.insert(remaining,{v[2],q[2]}) end
            end
        end
        free=remaining
    end
    table.insert(used,{a,b})
    if #free==0 then return end
    local function visible(u)
        for _,q in ipairs(free) do if q[1]<=u and u<=q[2] then return true end end
        return false
    end
    opens=opens or {};table.sort(opens,function(l,r)return l[1]<r[1]end)
    local function emit(lo,hi,low,high)
        if hi-lo<.08 or high-low<.08 then return end
        local mid=(lo+hi)/2
        part(m,c,name,alongX and mid or fixed,(low+high)/2,alongX and fixed or mid,
            alongX and hi-lo or .8,high-low,alongX and .8 or hi-lo,color,true)
    end
    local function segment(lo,hi,low,high)
        for _,q in ipairs(free) do emit(math.max(lo,q[1]),math.min(hi,q[2]),low,high) end
    end
    local prev=a
    for _,q in ipairs(opens)do
        local l,r,low,high=q[1],q[2],q[3],q[4]
        assert(l>=prev-.001 and r<=b+.001 and l<r and low>=0 and high<=H)
        segment(prev,l,0,H);segment(l,r,0,low);segment(l,r,high,H)
        -- Every opening receives a readable door kit, scaled to its function.
        -- The metal frame hugs the wall faces; clear aperture is unchanged.
        if visible((l+r)*.5) then
            local mid=(l+r)/2
            local function trim(name,u,y,w,h,t,col,solid,material)
                return part(m,c,name,alongX and u or fixed,y,alongX and fixed or u,
                    alongX and w or t,h,alongX and t or w,col,solid,material)
            end
            if low>0 then
                -- Enclosed overhead utility transfer is not a pedestrian window.
                -- The actual visual conveyor crosses behind a service casing,
                -- whose solid panel stops the open sky/hole effect.
                trim("FreightThroatCover",mid,(low+high)*.5,r-l,high-low,1.05,roofCol,true)
                for _,k in ipairs({l-.32,r+.32})do trim("FreightThroatUpright",k,(low+high)/2,.64,high-low+1.1,1.74,steel,false)end
                for _,y in ipairs({low-.37,high+.37})do trim("FreightThroatHeader",mid,y,r-l+1.3,.74,1.74,steel,false)end
                for j=1,3 do trim("FreightThroatLouvre",mid,low+j*(high-low)/4,r-l-.85,.26,1.28,light,false) end
            else
                local width=r-l
                local residential=width<=12.1
                local heavy=m.Name=="IndustrialCorridor"
                local hangar=heavy and width==16 and mid==187
                local command=(m.Name=="QuietCorridor" and not alongX and fixed==-160)
                local col=residential and purple or hangar and blue or heavy and amber or cyan
                local frameWidth=residential and .72 or hangar and 1.4 or heavy and 1.1 or .92
                local frameDepth=hangar and 3.2 or heavy and 2.4 or residential and 1.65 or 2.05
                local head=hangar and 2.1 or heavy and 1.65 or command and 1.85 or 1.10
                for _,side in ipairs({-1,1})do
                    local edge=(side<0 and l or r)+side*frameWidth/2
                    trim("DoorFrame",edge,high/2,frameWidth,high,frameDepth,steel,false)
                    trim("DoorSeal",edge-side*.15,high/2,.27,high-.35,frameDepth+.25,dark,false)
                    trim("DoorPillarAccent",edge+side*.10,high/2,.24,high*.72,frameDepth+.39,col,false)
                    if hangar then
                        trim("HangarDoorHoist",edge+side*1.1,high*.48,1.35,high*.85,2.4,dark,false)
                        for j=1,3 do trim("HangarDoorSeal",edge+side*1.1,high*j/4,.90,.48,2.7,col,false) end
                    elseif heavy then
                        trim("CargoDoorPiston",edge+side*.85,high*.47,.52,high*.82,1.8,light,false)
                        for j=1,3 do trim("CargoDoorCaution",edge+side*.85,1.9*j,.78,.42,2.1,col,false) end
                    elseif command then
                        trim("CommandDoorPanel",edge+side*.85,4.2,1.05,5,1.55,light,false)
                    end
                end
                trim("DoorHeader",mid,high+head/2,width+2*frameWidth,head,frameDepth,steel,false)
                trim("DoorHeaderInset",mid,high+head*.55,width-.7,head*.48,frameDepth+.18,roofCol,false)
                trim("DoorHeaderStatus",mid,high+head*.55,width*.44,.2,frameDepth+.31,col,false)
            end
        end
        prev=r
    end
    segment(prev,b,0,H)
end
local function room(parent,c,name,x0,x1,z0,z1,tint,opens)
    local m=Instance.new("Model");m.Name=name;m.Parent=parent
    local x,z=(x0+x1)/2,(z0+z1)/2
    local w,d=x1-x0,z1-z0
    local floor=part(m,c,"RoomFloor",x,-.5,z,w,1,d,tint,true,Enum.Material.Concrete)
    part(m,c,"RoomCeiling",x,H+.5,z,w,1,d,roofCol,true)
    opens=opens or {}
    wall(m,c,"NorthWall",true,z0,x0,x1,opens.n,steelWall)
    wall(m,c,"SouthWall",true,z1,x0,x1,opens.s,steelWall)
    wall(m,c,"WestWall",false,x0,z0,z1,opens.w,steelWall)
    wall(m,c,"EastWall",false,x1,z0,z1,opens.e,steelWall)
    -- No overlay grid: the circulation bands now read as the actual route.
    -- Ceiling coffers frame luminaires; a wide, low housing keeps light flush.
    local quiet=string.sub(name,1,6)=="Cabin_"
    local foyer=name=="CommandCentre" or name=="QuietCorridor"
    local ceiling=(quiet and 22) or (name=="CommandCentre" and 22) or (foyer and 27) or H
    local slab=m:FindFirstChild("RoomCeiling")
    slab.CFrame=CFrame.new(c+V(x,ceiling+.5,z))
    local nx=math.clamp(math.ceil(w/55),1,4)
    local nz=math.clamp(math.ceil(d/65),1,2)
    local lamp=quiet and C(255,217,180) or (name=="Factory" and C(254,223,174) or C(207,227,234))
    for i=1,nx do for j=1,nz do
        local lx,lz=x0+(i-.5)*w/nx,z0+(j-.5)*d/nz
        part(m,c,"CofferMount",lx,ceiling-.45,lz,10,.9,3.8,steel,false)
        fixtureLight(m,c,"RoomLight",lx,lz,ceiling-1.08,lamp)
    end end
    if not quiet and name~="CommandCentre" and name~="QuietCorridor" and name~="IndustrialCorridor" and name~="RingJunction" then
        local span=z1-z0
        local n=math.max(1,math.floor(span/35))
        for i=1,n do
            local rz=z0+(i-.5)*span/n
            for _,side in ipairs({-1,1})do
                local edge=side<0 and x0 or x1
                local rx=edge-side*5.2
                local shoulder=part(m,c,"VaultHaunch",rx,ceiling-3.5,rz,11,1.3,3.3,steel,false)
                shoulder.CFrame=shoulder.CFrame*CFrame.Angles(0,0,-side*.5)
            end
        end
    end
    return m
end
local function roomLabel(m,c,name,x,z,text,color,face)
    -- Corridor liner is low, so put side-facing wayfinding on the
    -- neighbouring bulkhead at readable height, not inside the ceiling.
    if m.Name:match("^Cabin_") then
        return marker(m,c,name,x+10.25,z,text,color,11.3,7.2,face)
    elseif name=="WarehouseLabel" or name=="FactoryLabel" or name=="LoadingLabel" or name=="ReserveLabel" then
        return marker(m,c,name,x+13.8,z,text,color,11.3,7.1,face)
    elseif name=="HangarLabel" then
        return marker(m,c,name,174.8,z,text,color,11.3,7.3,face)
    end
    return marker(m,c,name,x,z,text,color,17.1,13,face)
end
local function createCabin(parent,c,x,z,caption,furnished,accent,north)
    local m=room(parent,c,"Cabin_"..x.."_"..z,x-15,x+15,north and -56 or 12,north and -12 or 56,
        C(77,82,103),north and {s={portal(x,12)}} or {n={portal(x,12)}})
    roomLabel(m,c,"CabinSign",x,north and -11.48 or 11.48,caption,accent,north and Enum.NormalId.Back or Enum.NormalId.Front)
    if furnished then
        local back=north and -51 or 51
        -- A quiet cabin with its own bed, cupboard, desk, bench and ambient lights.
        part(m,c,"Bed",x-8,1,back+(north and 7 or -7),11,2,14,steel,true)
        part(m,c,"Mattress",x-8,2.2,back+(north and 7 or -7),10.4,.4,13.4,C(165,158,180),false)
        part(m,c,"Pillow",x-8,2.6,back+(north and 2.5 or -2.5),9,.4,3.8,ivory,false)
        part(m,c,"Wardrobe",x+10,5.3,back,7,10.6,5,dark,true)
        local front=back+(north and 2.64 or -2.64)
        for _,dx in ipairs({8.4,11.6})do
            part(m,c,"LockerDoor",x+dx,5.3,front,3.05,9.7,.23,C(94,103,116),false)
        end
        part(m,c,"ReadingLamp",x-8,5.8,north and -55.34 or 55.34,8,.35,.44,C(255,215,163),false,Enum.Material.Neon)
        part(m,c,"Desk",x+8,1.6,back+(north and 12 or -12),10,3.2,6,steel,true)
        local scr=part(m,c,"CabinDeskScreen",x+8,4,back+(north and 13 or -13),7,1.8,.4,dark,false)
        sign(scr,"ЛИЧНАЯ КАЮТА",north and Enum.NormalId.Back or Enum.NormalId.Front,purple,false)
        part(m,c,"Bench",x+7,1.2,z,7,2.4,4,C(108,105,134),true)
        part(m,c,"BedHead",x-8,2.55,north and -51.3 or 51.3,11.1,5.1,.5,C(99,90,111),false)
        local window=part(m,c,"CabinPanorama",x,11,north and -55.4 or 55.4,23,5,.3,dark,false,Enum.Material.Glass)
        local side=north and 1 or -1
        local deskZ=back+side*12
        part(m,c,"CabinDeskDrawer",x+8,.95,deskZ+side*3.1,7.8,1.6,.22,roofCol,false)
        part(m,c,"PersonalTray",x+4,3.36,deskZ,2.3,.22,2.1,steel,false)
        part(m,c,"CabinDeskLamp",x+4,5.15,deskZ-side*2.65,2.6,.28,.6,C(175,144,108),false)
        part(m,c,"CabinChair",x+8,1.85,deskZ+side*5.25,2.4,.54,2.4,dark,false)
        part(m,c,"CabinChairBack",x+8,2.8,deskZ+side*6.28,2.4,1.5,.32,C(92,88,105),false)
        part(m,c,"CabinUtilityShelf",x-8,8.0,back-side*3,11,.45,2.4,steel,false)
        part(m,c,"CabinStorageCase",x-10,8.85,back-side*3,4,1.25,1.5,C(104,95,84),false)
        part(m,c,"CabinStorageCase",x-5.8,8.85,back-side*3,3.7,1.25,1.5,C(77,81,91),false)
        part(m,c,"CabinWallPanel",x+13.9,8,z+side*3,.60,5.4,5.5,dark,false)
        part(m,c,"CabinWallIndicator",x+13.54,8.6,z+side*3,.10,2.25,3.8,C(87,111,118),false)
        local foot=back+side*25
        part(m,c,"CabinRug",x-3,.028,foot-2*side,13,.056,10,C(101,86,79),false,Enum.Material.Fabric)
        part(m,c,"CabinSofaBase",x-9,.74,foot+3*side,8.5,1.48,3.4,C(120,98,86),true)
        part(m,c,"CabinSofaCushion",x-9,1.69,foot+3*side,7.2,.42,2.8,C(158,131,112),false,Enum.Material.Fabric)
        part(m,c,"CabinSofaBack",x-9,2.3,foot+4.5*side,8.5,2.6,.65,C(120,98,86),false,Enum.Material.Fabric)
        for _,dx in ipairs({-4.1,4.1})do
            part(m,c,"CabinSofaArm",x-9+dx,1.7,foot+3*side,.55,1.4,3.5,C(120,98,86),false)
        end
        part(m,c,"CabinNicheFrame",x-14.17,7.9,z-2*side,.58,5.15,10.4,C(95,83,79),false)
        part(m,c,"CabinNichePanel",x-13.82,7.9,z-2*side,.12,4.1,9.5,dark,false)
        for _,dy in ipairs({-1.5,1.5})do
            part(m,c,"CabinNicheShelf",x-13.5,7.9+dy,z-2*side,.58,.14,8,steel,false)
        end
        window.Color=C(49,87,108);window.Reflectance=.12
        for _,k in ipairs({-11.6,0,11.6})do
            part(m,c,"CabinCasement",x+k,11,north and -55.12 or 55.12,.32,5.25,.25,light,false)
        end
    else
        local panel=part(m,c,"ReserveNotice",x,5,north and -54 or 54,22,4,.2,dark,false)
        sign(panel,"РЕЗЕРВ ПОМЕЩЕНИЯ",north and Enum.NormalId.Back or Enum.NormalId.Front,purple,true)
    end
    return m
end
-- R4-A: occupied interior has a continuous faceted pressure liner, not
-- merely a rectangular corridor decorated with isolated angled ribs.
-- Keep original shared bulkheads serving the adjoining rooms, behind this
-- inner envelope. The unchanged floor and every doorway remain full width.
-- Lower main pressure-tube liner: two real facets per shoulder form an
-- arcuate cross section while preserving every 15-stud door aperture.
-- Crest 18.4 studs, wall springline 15.4; wider junction crest 20.
local function octagon(m,c,x0,x1,halfWidth,roof,bevel,frames,accent)
    local x=(x0+x1)*.5
    local length=x1-x0
    local slab=m:FindFirstChild("RoomCeiling")
    local previous=slab.Position.Y-c.Y-.5
    local topHalf=halfWidth-bevel
    slab.Size=V(length,1,2*topHalf+.24)
    slab.CFrame=CFrame.new(c+V(x,roof+.5,0))
    local wallY=15.4
    local kneeY=roof-.75
    local kneeZ=halfWidth-bevel*.56
    local facets={{halfWidth,wallY,kneeZ,kneeY},{kneeZ,kneeY,topHalf,roof}}
    local shellCol=C(100,113,124)
    local function facet(name,fx,len,side,q,h,drop,col,solid,mat)
        local dz=q[1]-q[3];local dy=q[4]-q[2]
        local angle=math.atan2(dy,dz)
        local z=(q[1]+q[3])/2
        local y=(q[2]+q[4])/2
        local p=part(m,c,name,fx,y-drop,side*(z-drop*math.sin(angle)),len,h,
            math.sqrt(dz*dz+dy*dy)+.20,col,solid,mat)
        p.CFrame=p.CFrame*CFrame.Angles(side*angle,0,0)
        return p
    end
    for _,side in ipairs({-1,1})do
        for _,q in ipairs(facets)do facet("OctagonShoulder",x,length,side,q,.65,0,shellCol,true) end
        -- low-volume continuous light stripe follows the actual springline.
        part(m,c,"TubeSpringline",x,15.48,side*(halfWidth-.49),length-.30,.15,.15,C(68,123,136),false,Enum.Material.Neon)
    end
    for _,q in ipairs(m:GetChildren())do
        if q.Name=="CofferMount" or q.Name=="RoomLight" then
            q.CFrame=CFrame.new(q.Position+V(0,roof-previous,0))
        end
    end
    for _,fx in ipairs(frames)do
        for _,side in ipairs({-1,1})do
            for _,q in ipairs(facets)do facet("OctagonFrameSlope",fx,1.05,side,q,.24,.31,steel,false)end
        end
        part(m,c,"OctagonFrameCrown",fx,roof-.18,0,1.05,.24,2*topHalf-.12,steel,false)
    end
    -- Bottom skirting only on wall intervals extending to the deck.
    -- No skirting crosses an actual door gap, pad, or room entry.
    local walls=m:GetChildren()
    for _,w in ipairs(walls)do
        if w:IsA("BasePart") and (w.Name=="NorthWall" or w.Name=="SouthWall") and
            w.Size.X>2 and w.Position.Y-c.Y-w.Size.Y/2<.02 and math.abs(math.abs(w.Position.Z-c.Z)-halfWidth)<.05 then
            local side=w.Position.Z<c.Z and -1 or 1
            local q=part(m,c,"TubeLowerKnee",w.Position.X-c.X,1.1,side*(halfWidth-.65),
                w.Size.X-.30,.33,1.95,C(69,82,92),true)
            q.CFrame=q.CFrame*CFrame.Angles(-side*math.atan2(1.7,.95),0,0)
        end
    end
end

local function shell(parent,c)
    -- Union of connected volumes matching the approved top-down R2 map.
    local northCabins,southCabins={},{}
    for _,x in ipairs({-145,-110,-75,-40})do
        table.insert(northCabins,portal(x,12));table.insert(southCabins,portal(x,12))
    end
    local corridorA=room(parent,c,"QuietCorridor",-160,-25,-12,12,C(76,84,93),
        {n=northCabins,s=southCabins,w={portal(0,20)},e={portal(0,20)}})
    roomLabel(corridorA,c,"QuietLabel",-95,-11.48,"02 • ЖИЛОЙ СЕКТОР",purple,Enum.NormalId.Back)
    local ring=room(parent,c,"RingJunction",-25,5,-24,24,C(95,124,145),{w={portal(0,20)},e={portal(0,20)}})
    roomLabel(ring,c,"RingLabel",-10,-23.48,"УЗЕЛ КОЛЬЦА",cyan,Enum.NormalId.Back)
    local industrial=room(parent,c,"IndustrialCorridor",5,202,-12,12,C(76,84,93),
        {w={portal(0,20)},n={portal(31,18),portal(101,20),portal(172,18),portal(199,5,15,23)},
            s={portal(20,14),portal(187,16),portal(199,5,15,23)}})
    octagon(corridorA,c,-160,-25,12,18.4,7,{-156,-128,-93,-58,-29},purple)
    octagon(ring,c,-25,5,24,20,10,{-19,-1},cyan)
    octagon(industrial,c,5,202,12,18.4,7,{9,57,79,123,150,198},cyan)
    -- Low-level guidance strips stay at the same lighting specification,
    -- fixed to a real wall panel outside each doorway.
    for _,section in ipairs({{corridorA,{-156,-128,-93,-58,-29},purple},
                              {industrial,{9,57,79,123,150,198},cyan}})do
        for _,fx in ipairs(section[2])do for _,side in ipairs({-1,1})do
            part(section[1],c,"FrameGuide",fx,3.8,side*11.42,.60,4.8,.12,section[3],false,Enum.Material.Neon)
        end end
    end
    for _,section in ipairs({{corridorA,{-156,-128,-93,-58,-29},purple},
                              {industrial,{9,57,79,123,150,198},cyan}})do
        for _,x in ipairs(section[2])do
            for _,side in ipairs({-1,1})do
                part(section[1],c,"JunctionInset",x,8,side*11.67,4.4,7.1,.22,roofCol,false)
                for _,dy in ipairs({-2,-1,0,1,2})do
                    part(section[1],c,"JunctionVent",x,8+dy,side*11.51,3.9,.26,.12,steel,false)
                end
                part(section[1],c,"JunctionBand",x,11.78,side*11.5,4.2,.35,.18,section[3],false)
            end
        end
    end
    -- Continuous floor path: cyan axis, amber factory branch and green cargo.
    for x=12,195,9 do
        for _,z in ipairs({-5,5})do part(industrial,c,"AxisLight",x,.045,z,5,.06,.24,cyan,false,Enum.Material.Neon) end
    end
    for x=-152,-32,9 do for _,z in ipairs({-5,5})do
        part(corridorA,c,"QuietAxis",x,.045,z,5,.06,.24,purple,false,Enum.Material.Neon)
    end end
    for _,x in ipairs({31,101,172,187})do
        local north=x~=187
        local color=x==101 and amber or x==187 and blue or mint
        for _,z in ipairs({2,6,10,14,18,22,26})do
            if (north and z<=26) or (not north and z<=22) then
                part(parent,c,"BranchLight",x,.06,(north and -1 or 1)*z,.5,.08,2.2,color,false,Enum.Material.Neon)
            end
        end
    end
    local command=room(parent,c,"CommandCentre",-230,-160,-24,24,C(67,78,86),{e={portal(0,20)}})
    roomLabel(command,c,"CommandLabel",-159.48,0,"01 • МОСТИК",cyan,Enum.NormalId.Right)
    local cabins={}
    for i,x in ipairs({-145,-110,-75,-40})do
        local nTitle=({"КАЮТА КАПИТАНА","КАЮТА ПИЛОТА 2","РЕЗЕРВ","РЕЗЕРВ"})[i]
        local sTitle=({"КАЮТА ПИЛОТА 1","КАЮТА ПИЛОТА 3","РЕЗЕРВ","РЕЗЕРВ"})[i]
        cabins[#cabins+1]=createCabin(parent,c,x,-34,nTitle,i<=2,purple,true)
        cabins[#cabins+1]=createCabin(parent,c,x,34,sTitle,i<=2,purple,false)
    end
    local warehouse=room(parent,c,"Warehouse",5,61,-110,-12,C(68,81,80),{s={portal(31,18)},e={portal(-72,11,15,23)}})
    roomLabel(warehouse,c,"WarehouseLabel",31,-11.48,"03 • СКЛАД",mint,Enum.NormalId.Back)
    local factory=room(parent,c,"Factory",61,145,-116,-12,C(94,103,114),
        {s={portal(101,20)},w={portal(-72,11,15,23)},e={portal(-72,11,15,23)}})
    roomLabel(factory,c,"FactoryLabel",101,-11.48,"04 • ФАБРИКА",amber,Enum.NormalId.Back)
    local loading=room(parent,c,"CargoHold",145,202,-108,-12,C(67,83,85),
        {s={portal(172,18),portal(199,5,15,23)},w={portal(-72,11,15,23)}})
    roomLabel(loading,c,"LoadingLabel",172,-11.48,"05 • ПОГРУЗКА",mint,Enum.NormalId.Back)
    local reserve=room(parent,c,"ExpansionReserve",5,35,12,110,C(65,83,100),{n={portal(20,14)}})
    roomLabel(reserve,c,"ReserveLabel",20,11.48,"РЕЗЕРВ",light,Enum.NormalId.Front)
    local hangar=room(parent,c,"Hangar",40,202,12,120,C(69,78,88),{n={portal(187,16),portal(199,5,15,23)}})
    roomLabel(hangar,c,"HangarLabel",179,11.48,"06 • АНГАР",blue,Enum.NormalId.Front)
    -- Rail-backed wall cassettes on the outside bulkheads. Only the closed
    -- rear walls get architectural glazing/panels; never cover a real portal.
    for _,v in ipairs({{warehouse,5,61,-109.3,mint},{factory,61,145,-115.3,amber},
                         {loading,145,202,-107.3,mint},{hangar,40,202,119.3,blue}}) do
        local bay,x0,x1,rz,accent=v[1],v[2],v[3],v[4],v[5]
        local inward=rz<0 and 1 or -1
        local n=math.max(2,math.floor((x1-x0)/15))
        local bw=(x1-x0-4)/n
        for k=1,n do
            local bx=x0+2+(k-.5)*bw
            part(bay,c,"HullCassette",bx,21,rz,bw-.75,28,.32,C(70,89,108),false)
            part(bay,c,"UpperRail",bx,34.4,rz+inward*.25,bw-.9,.43,.28,light,false)
            part(bay,c,"ZoneRibbon",bx,29.8,rz+inward*.32,bw-2,.35,.30,accent,false)
            part(bay,c,"Skirting",bx,3.2,rz,bw-.75,5.8,.40,dark,false)
        end
    end
    -- High service galleries on the flank walls keep the plant human-scaled.
    -- They stop short of transfer conduits (15-23) and never cross a side door.
    for _,v in ipairs({{warehouse,5.75,-108,-16},{factory,144.25,-113,-16},
                       {loading,201.25,-105,-16},{hangar,40.75,16,117}}) do
        local bay,gx,z0,z1=v[1],v[2],v[3],v[4]
        local n=math.max(2,math.floor((z1-z0)/19))
        local bw=(z1-z0)/n
        for k=1,n do
            local gz=z0+(k-.5)*bw
            part(bay,c,"HighServiceCasing",gx,31,gz,.52,8.5,bw-1.0,C(73,82,92),false)
            part(bay,c,"ExpansionJoint",gx,31,gz+bw/2-.2,.82,8.9,.35,steel,false)
        end
    end
    return {command=command,warehouse=warehouse,factory=factory,loading=loading,hangar=hangar}
end
-- Service fit-out: non-interactive hardware built into the shell; no stock,
-- production capacity, NPC, ship, upgrades or live process is represented.
local graphite=C(39,44,49)
local zinc=C(116,124,128)
local warm=C(106,91,78)
local def=Enum.Material.SmoothPlastic
local function fitting(parent,c,name,x,y,z,w,h,d,col,material)
    local solid=name=="CargoPowerTower" or name=="BridgeAuxRack" or name=="BenchCabinet"
        or name=="MaintenanceCartBody" or name=="ServiceCabinet" or name=="SeatStand"
    return part(parent,c,name,x,y,z,w,h,d,col,solid,material or def)
end
local function alongPipe(m,c,name,a,b,r,color)
    local d=b-a
    local p=fitting(m,c,name,(a.X+b.X)/2,(a.Y+b.Y)/2,(a.Z+b.Z)/2,d.Magnitude,r*2,r*2,color,Enum.Material.Metal)
    p.Shape=Enum.PartType.Cylinder
    if math.abs(d.Y)>.1 then p.CFrame=p.CFrame*CFrame.Angles(0,0,math.pi/2) elseif math.abs(d.Z)>.1 then p.CFrame=p.CFrame*CFrame.Angles(0,math.pi/2,0) end
    return p
end
local function utilityPanel(m,c,x,z,side,accent,serial)
    local y=7
    fitting(m,c,"ServiceCabinet",x,y,z,6.8,12,1.3,graphite)
    fitting(m,c,"ServiceDoorUpper",x,y+2.35,z+side*.77,6.0,5.6,.24,steel)
    fitting(m,c,"ServiceDoorLower",x,y-3.05,z+side*.77,6,4.0,.24,C(74,83,92))
    fitting(m,c,"ServiceHandle",x+2.1,y-2.95,z+side*.96,.3,1.45,.20,zinc)
    for k=0,3 do fitting(m,c,"ExtractLouvre",x,y+1.6+k*.52,z+side*.93,4.9,.18,.18,graphite) end
    for _,dx in ipairs({-2.83,2.83})do for _,dy in ipairs({-5.3,5.35})do
        fitting(m,c,"ServiceFastener",x+dx,y+dy,z+side*.92,.29,.29,.18,zinc)
    end end
    fitting(m,c,"ServiceIDStripe",x,y-.62,z+side*.92,5.9,.32,.16,accent)
    local serialPlate=fitting(m,c,"ServiceID",x-1.6,y-1.5,z+side*.92,2.35,.8,.17,graphite)
    sign(serialPlate,serial,side>0 and Enum.NormalId.Back or Enum.NormalId.Front,ivory,false)
end
local function serviceWall(m,c,x0,x1,z,side,prefix,accent)
    local a,b=x0+4,x1-4
    local n=math.max(1,math.floor((b-a)/17))
    for i=1,n do
        utilityPanel(m,c,a+(i-.5)*(b-a)/n,z+side*1.05,side,accent,prefix..string.format("%02d",i))
    end
    -- Flush utility trunk and three fixed service runs with captive clamps.
    fitting(m,c,"UtilityTray",(a+b)*.5,26,z+side*.84,b-a,2.4,.75,graphite)
    for i=1,3 do
        local y=25.2+(i-1)*.8
        alongPipe(m,c,"ProtectedConduit",V(a,y,z+side*1.46),V(b,y,z+side*1.46),.25,i==2 and accent or zinc)
    end
    for x=a+3,b-1,8 do fitting(m,c,"CableRetainer",x,26,z+side*1.7,.35,2.1,.65,steel) end
    for x=a+8,b-4,17 do
        alongPipe(m,c,"VerticalDrop",V(x,13.3,z+side*1.45),V(x,25,z+side*1.45),.23,zinc)
        fitting(m,c,"JunctionBox",x,15,z+side*1.45,2,2.3,.80,graphite)
    end
end
local function sideWorkstation(m,c,x,z,side,accent)
    -- Compact bench against bulkhead. Mechanical cabinets, tools and terminals.
    fitting(m,c,"BenchCabinet",x,1.65,z,9,3.3,3.3,steel)
    fitting(m,c,"BenchSurface",x,3.48,z,9.3,.36,3.6,zinc)
    for j=-1,1 do
        fitting(m,c,"DrawerFront",x+3*j,1.65,z+side*1.73,2.7,2.6,.16,graphite)
        fitting(m,c,"DrawerPull",x+3*j,2.3,z+side*1.88,1.45,.21,.23,zinc)
    end
    fitting(m,c,"DiagnosticDisplay",x+2.2,4.55,z-side*.77,3.9,1.75,.4,graphite)
    fitting(m,c,"DiagnosticField",x+2.2,4.55,z-side*.5,3.45,1.25,.1,C(52,79,85))
    fitting(m,c,"ToolTray",x-1.9,3.85,z,3.7,.30,2.1,graphite)
    for j=0,2 do fitting(m,c,"ToolSlot",x-3.1+j*.73,4.04,z,.36,.15,1.37,zinc) end
    fitting(m,c,"TaskLamp",x-2.8,5.8,z-side*.7,2.5,.28,.8,accent)
end
local function fitOut(rooms,c)
    -- Utility clusters follow the existing rear walls, never the main aisles,
    -- cargo openings, console trigger radius, or clearance around ship pads.
    serviceWall(rooms.factory,c,62,144,-115,1,"F",amber)
    serviceWall(rooms.warehouse,c,6,60,-109,1,"W",mint)
    serviceWall(rooms.loading,c,146,161,-107,1,"C",mint)
    serviceWall(rooms.loading,c,187,201,-107,1,"D",mint)
    serviceWall(rooms.hangar,c,43,179,119,-1,"H",blue)
    for _,x in ipairs({70,138})do sideWorkstation(rooms.factory,c,x,-108,1,amber) end
    for _,x in ipairs({154,194})do sideWorkstation(rooms.loading,c,x,-99.5,1,mint) end
    for _,x in ipairs({56,117,166})do sideWorkstation(rooms.hangar,c,x,112,-1,blue) end
    -- High ventilation trunk above each machinery aisle, segmented ductwork.
    for _,q in ipairs({{rooms.factory,72,134,-106},{rooms.warehouse,13,53,-100},{rooms.loading,153,194,-97},{rooms.hangar,51,170,109}}) do
        local m,x0,x1,z=q[1],q[2],q[3],q[4]
        fitting(m,c,"VentSupply",(x0+x1)/2,40,z,x1-x0,2.3,3.2,C(77,88,96),Enum.Material.Metal)
        for x=x0+4,x1-1,8 do
            fitting(m,c,"DuctCollar",x,40,z,.45,2.66,3.5,zinc,Enum.Material.Metal)
            fitting(m,c,"DuctHanger",x,44.7,z,.48,6.6,.48,steel,Enum.Material.Metal)
        end
    end
    -- Empty reusable containers occupy shelving, never real inventory or loot.
    -- Open top and dark cavity distinguish bins from shipped Batch_* crates.
    for _,x in ipairs({16,48})do
        for _,z in ipairs({-30,-47,-64,-81,-98})do
            for _,y in ipairs({1.52,6.12})do
                local bx=x+(y<3 and -2.35 or 2.35)
                fitting(rooms.warehouse,c,"EmptyBinBottom",bx,y+.18,z,4.0,.36,4.4,graphite)
                for _,d in ipairs({-1,1})do
                    fitting(rooms.warehouse,c,"EmptyBinSide",bx+d*1.86,y+1.15,z,.26,1.58,4.4,steel)
                    fitting(rooms.warehouse,c,"EmptyBinEnd",bx,y+1.15,z+d*2.08,3.46,1.58,.26,steel)
                end
                fitting(rooms.warehouse,c,"EmptyBinID",bx,y+1.08,z+2.25,1.55,.47,.12,mint)
            end
        end
    end
    -- Fixed hangar maintenance alcoves: power cabinet and hose/reel cart.
    for _,x in ipairs({65,112,155})do
        local m=rooms.hangar;local z=101
        fitting(m,c,"MaintenanceCartBody",x,1.45,z,6,2.1,3.3,graphite)
        fitting(m,c,"MaintenanceCartTop",x,2.65,z,6.4,.30,3.6,zinc)
        for dx=-1,1,2 do for dz=-1,1,2 do
            local wheel=fitting(m,c,"MaintenanceWheel",x+dx*2.3,.65,z+dz*1.75,1.25,1.25,.45,dark)
            wheel.Shape=Enum.PartType.Cylinder;wheel.CFrame=wheel.CFrame*CFrame.Angles(0,math.pi/2,0)
        end end
        fitting(m,c,"PowerCoupler",x-1.6,3.45,z,2.0,1.3,2,blue)
        alongPipe(m,c,"HoseReel",V(x+.4,3.8,z),V(x+2.15,3.8,z),1.05,steel)
        for k=0,3 do
            alongPipe(m,c,"HoseCoil",V(x+.55+k*.43,3.8,z),V(x+.85+k*.43,3.8,z),1.17,graphite)
        end
    end
    -- Two equipment towers frame the back of the loading deck. They do
    -- not add a storage slot or a second loading terminal.
    for _,x in ipairs({149,198})do
        local m=rooms.loading
        fitting(m,c,"CargoPowerTower",x,5.75,-77,4.2,11.5,4.1,graphite)
        for y=2,9,2.3 do
            fitting(m,c,"CargoPowerFace",x,y,-74.85,3.7,1.7,.18,steel)
            fitting(m,c,"PowerStatus",x+1.1,y,-74.72,.38,.38,.12,mint)
        end
    end
    -- The empty second berth retains its original servicing frame.
    -- The enlarged actual vessel needs an unobstructed first bay.
    for _,x in ipairs({148})do
        local m=rooms.hangar
        for _,side in ipairs({-1,1})do
            local gx=x+side*25
            part(m,c,"ServiceGantryFoot",gx,.55,87,3.8,1.1,4.4,graphite,true)
            part(m,c,"ServiceGantryColumn",gx,10,87,2.4,19,3.0,steel,true)
            fitting(m,c,"GantryColumnInset",gx,10,85.38,1.38,15.2,.22,graphite)
            fitting(m,c,"GantryColumnStripe",gx,4.5,85.23,1.36,.62,.16,amber)
        end
        fitting(m,c,"ServiceGantryBeam",x,20.2,87,52.4,2.1,3.2,steel,Enum.Material.Metal)
        fitting(m,c,"ServiceGantryGuide",x,19,87,48.5,.4,1.3,graphite)
        fitting(m,c,"GantryHoist",x-10,17.8,87,3.5,2.1,2.7,zinc)
    end
    do
        local m=rooms.hangar
        -- Ceiling-supported first-berth frame: no columns pass through
        -- the calibrated hull, no equipment is moved into the east aisle.
        for _,gx in ipairs({53,115})do
            fitting(m,c,"ServiceGantryHanger",gx,36,87,1.4,22,1.4,steel)
        end
        fitting(m,c,"ServiceGantryBeam",84,25.2,87,64,2.1,3.2,steel,Enum.Material.Metal)
        fitting(m,c,"ServiceGantryGuide",84,24,87,60,.4,1.3,graphite)
        fitting(m,c,"GantryHoist",74,22.8,87,3.5,2.1,2.7,zinc)
    end
    -- Dockside mounted repair alcove: fixed tool arm and service frame,
    -- clearly separated from actual parked craft and cargo routing.
    local m=rooms.hangar
    for _,x in ipairs({49,166})do
        part(m,c,"ServiceAlcoveDeck",x,.35,102,12,.7,12,graphite,true)
        for _,side in ipairs({-1,1})do
            part(m,c,"ServiceAlcovePier",x+side*5,5.3,107,1.8,10.6,2.1,steel,true)
        end
        fitting(m,c,"ServiceAlcoveHeader",x,11.1,107,12,1,2.4,zinc)
        fitting(m,c,"ToolBoard",x,6.6,107,9,7.3,1.2,graphite)
        for _,dx in ipairs({-3,0,3})do
            fitting(m,c,"ToolHolder",x+dx,8.5,106.27,2.3,.45,.4,zinc)
            fitting(m,c,"ToolHandle",x+dx,7.1,106.17,.55,2.5,.51,steel)
            fitting(m,c,"ToolHead",x+dx,5.75,106.1,1.3,.8,.60,blue)
        end
    end
    -- Cargo: empty docking hardware and recessed freight shutter at rear.
    -- Not a new door or shipment promise: transfer point is existing loading console.
    local m=rooms.loading
    local x=174
    fitting(m,c,"FreightShutter",x,10.3,-105.9,22,18.6,1.25,graphite)
    for y=2,18,2 do fitting(m,c,"ShutterSlat",x,y,-105.14,20.8,1.32,.37,steel) end
    for _,side in ipairs({-1,1})do
        part(m,c,"FreightFrame",x+side*11.8,10.2,-104.9,2,20.4,2.1,zinc,true)
        for y=3,16,2.1 do fitting(m,c,"FreightCaution",x+side*11.8,y,-103.76,1.4,.7,.14,amber) end
    end
    fitting(m,c,"FreightFrameHeader",x,20.9,-104.9,25.6,2,2.1,zinc)
    local p=fitting(m,c,"FreightFrameID",x,20.9,-103.78,10.0,1.55,.14,graphite)
    sign(p,"05 / CARGO",Enum.NormalId.Back,mint,false)
    -- Frame and hoist run along the approved existing crane axis.
    fitting(m,c,"CraneLiftFrame",172,13.2,-90,8.6,1.8,4.6,zinc)
    for _,dx in ipairs({-3,3})do
        fitting(m,c,"HoistCable",172+dx,11,-90,.18,3.8,.18,graphite)
        fitting(m,c,"HoistLock",172+dx,8.85,-90,1.4,1.4,1.35,amber)
    end
    for _,x in ipairs({158,190})do
        part(m,c,"EmptyPalletRackFoot",x,.5,-65,8,1,5,steel,true)
        for _,dx in ipairs({-3.5,3.5})do part(m,c,"PalletRackFrame",x+dx,3.2,-65,.8,4.4,4.8,zinc,true) end
        for y=2.2,4.8,2.6 do fitting(m,c,"PalletRackCrossbar",x,y,-67.25,7.0,.35,.4,mint) end
    end
    -- Paired service runs follow the industrial spine and branch into real
    -- neighbouring compartments. Flanged elbows at the tee, captive brackets
    -- at wall penetrations. No decorative tubing crosses the pedestrian aperture.
    local axis=rooms.factory.Parent:FindFirstChild("IndustrialCorridor")
    for _,q in ipairs({{31,-1,rooms.warehouse,mint},{101,-1,rooms.factory,amber},
                         {172,-1,rooms.loading,mint},{187,1,rooms.hangar,blue}}) do
        local x,side,m,col=q[1],q[2],q[3],q[4]
        local z0=side*9.5
        for _,dx in ipairs({-2.2,2.2})do
            local px=x+dx;local y=24.6
            alongPipe(axis,c,"ServiceSpineBranch",V(px,y,z0),V(px,y,side*11.3),.40,zinc)
            alongPipe(m,c,"ServiceRoomBranch",V(px,y,side*12.7),V(px,y,side*29),.40,zinc)
            local elbow=fitting(axis,c,"ServiceElbow",px,y,z0,.88,.88,.88,zinc)
            elbow.Shape=Enum.PartType.Ball
            fitting(axis,c,"BranchFlange",px,y,side*11.6,1.12,1.12,.28,col)
            fitting(m,c,"BranchFlange",px,y,side*12.4,1.12,1.12,.28,col)
            for _,z in ipairs({side*18,side*26})do fitting(m,c,"BranchPipeClamp",px,y+0.65,z,1.30,1.65,.32,steel) end
            alongPipe(m,c,"ServiceDownpipe",V(px,17,side*29),V(px,y,side*29),.40,zinc)
            local bend=fitting(m,c,"ServiceElbow",px,y,side*29,.88,.88,.88,zinc);bend.Shape=Enum.PartType.Ball
            fitting(m,c,"BranchManifold",px,16.3,side*29,1.35,1.4,1.2,col)
        end
    end
    for _,side in ipairs({-1,1})do
        alongPipe(axis,c,"ServiceSpineMain",V(12,24.6,side*9.5),V(193,24.6,side*9.5),.44,steel)
        for x=17,190,17 do
            fitting(axis,c,"SpinePipeRetainer",x,25.2,side*9.5,.4,1.7,1.24,light)
        end
    end
    -- Hangar ground servicing strips are flush, not hovering decoration.
    for _,x in ipairs({50,170})do
        for z=36,96,10 do
            fitting(rooms.hangar,c,"GroundServiceInlay",x,.015,z,1.5,.03,6,C(98,104,110))
            fitting(rooms.hangar,c,"GroundServiceTick",x+1.15,.016,z,0.65,.032,2.5,blue)
        end
    end
    -- Sculpted inert chart relief, not a second map/navigation interface.
    local m=rooms.command
    local chartOrigin=V(-195,3.98,0)
    for k=1,3 do
        local r=k*1.25
        for j=0,15 do
            local a=j*math.pi/8
            local b=(j+1)*math.pi/8
            local ax,az=chartOrigin.X+r*math.cos(a),r*math.sin(a)
            local bx,bz=chartOrigin.X+r*math.cos(b),r*math.sin(b)
            local dx,dz=bx-ax,bz-az
            local rail=fitting(m,c,"ChartOrbit",(ax+bx)/2,4.08,(az+bz)/2,math.sqrt(dx*dx+dz*dz),.07,.085,C(94,149,154))
            rail.CFrame=rail.CFrame*CFrame.Angles(0,-math.atan2(dz,dx),0)
        end
    end
    for _,q in ipairs({{0,0,.72},{1.25,0,.36},{-1.42,1.72,.47},{1.84,-3.15,.42}})do
        local p=fitting(m,c,"ChartRelief",chartOrigin.X+q[1],4.08+q[3]/2,q[2],q[3],q[3],q[3],C(129,182,193))
        p.Shape=Enum.PartType.Ball
    end

end
-- Physical lock is presentation of a server-committed entitlement only.
-- Leave missing entries untouched for old saves and legacy test callers.
local accessLocations={
    captain={-145,-12},crew1={-145,12},crew2={-110,-12},crew3={-110,12},
    reserveN3={-75,-12},reserveS3={-75,12},reserveN4={-40,-12},reserveS4={-40,12},
    warehouse={31,-12,18},factory={101,-12,20},loading={172,-12,18},
    hangar={187,12,16},reserve={20,12,14},
}
local priced={factory=true,crew1=true,crew2=true,crew3=true}
local function makeAccess(view)
    local c,model=view.center,view.model
    view.access={};view.prices={}
    for id,q in pairs(accessLocations)do
        view.access[id]={q=q}
        if priced[id] then
            local dz=q[2]<0 and -6.5 or 6.5
            local pad=part(model,c,"PurchasePad_"..id,q[1],.12,dz,6,.24,5,C(85,71,47),false,Enum.Material.SmoothPlastic)
            -- Side plaque separate from path and actual action trigger.
            local side=q[2]<0 and 1 or -1
            local pole=part(model,c,"PurchasePlaque_"..id,q[1]+4.3,1.4,dz,.38,2.8,.38,steel,false)
            local panel=part(model,c,"PurchasePrice_"..id,q[1]+4.3,3.55,dz,3.7,1.3,.36,dark,false)
            local label=sign(panel,"Закрыто",side>0 and Enum.NormalId.Back or Enum.NormalId.Front,amber,false)
            local backLabel=sign(panel,"Закрыто",side>0 and Enum.NormalId.Front or Enum.NormalId.Back,amber,false)
            pad.Transparency=1;panel.Transparency=1;pole.Transparency=1
            label.Parent.Enabled=false;backLabel.Parent.Enabled=false
            view.access[id].pad=pad;view.access[id].panel=panel;view.access[id].pole=pole
            view.access[id].label=label;view.access[id].backLabel=backLabel
        end
    end
end
function F.setPrices(view,prices)
    if type(prices)~="table" then return end
    for id,v in pairs(prices)do
        local state=view.access and view.access[id]
        if state and state.label and (type(v)=="number" and v>=0 and v<1e9 or type(v)=="string" and #v<=64) then
            local text=type(v)=="number" and tostring(v).." кр." or v
            if view.prices[id]~=text then
                view.prices[id]=text;state.label.Text=text;state.backLabel.Text=text
                state.purchasable=type(v)=="number" and (id=="factory" or id=="crew1")
                if state.open==false and state.pad then state.pad.Transparency=state.purchasable and 0 or 1 end
            end
        end
    end
end
local function setRoomPower(view,state,cabin,id,open)
    if open then
        for _,item in ipairs(state.power or {})do
            if item.light then item.light.Enabled=item.enabled
            elseif item.part then item.part.Material=item.material;item.part.Color=item.color end
        end
        state.power=nil
        return
    end
    state.power={}
    local room=cabin or view.model:FindFirstChild(({warehouse="Warehouse",factory="Factory",loading="CargoHold",hangar="Hangar",reserve="ExpansionReserve"})[id] or "")
    local function dim(q)
        if q:IsA("PointLight") or q:IsA("SurfaceLight") or q:IsA("SpotLight") then
            state.power[#state.power+1]={light=q,enabled=q.Enabled}
            q.Enabled=false
        elseif q:IsA("BasePart") and q.Material==Enum.Material.Neon then
            state.power[#state.power+1]={part=q,material=q.Material,color=q.Color}
            q.Material=Enum.Material.SmoothPlastic;q.Color=C(43,46,49)
        end
    end
    if room then
        for _,q in ipairs(room:GetDescendants())do dim(q)end
    end
    -- Branch strips past the bulkhead are part of the room; leave the lobby's
    -- aisle and neighbouring entrances lit. They are children of shellRoot.
    local portal=state.q
    for _,q in ipairs(view.model:GetChildren())do
        if q.Name=="BranchLight" and q:IsA("BasePart") then
            local offset=q.Position-view.center
            if math.abs(offset.X-portal[1])<.1 and offset.Z*portal[2]>0 and math.abs(offset.Z)>12 then dim(q)end
        end
    end
end
function F.setAccess(view,entitlements)
    if type(entitlements)~="table" or not view.access then return end
    for id,open in pairs(entitlements)do
        local state=view.access[id]
        if state and type(open)=="boolean" and state.open~=open then
            state.open=open
            local q=state.q;local x,z,w=q[1],q[2],q[3] or 12
            local cabin=w==12 and view.model:FindFirstChild("Cabin_"..x.."_"..(z<0 and -34 or 34))
            if not open then
                local leaf=Instance.new("Model");leaf.Name="LockedDoor_"..id;leaf.Parent=view.model
                state.door=leaf
                part(leaf,view.center,"LockBulkhead",x,7.5,z,w-.025,15,.95,C(65,70,76),true)
                part(leaf,view.center,"LockSeam",x,7.5,z,.14,14.4,1.08,dark,false)
                for _,side in ipairs({-1,1})do
                    part(leaf,view.center,"LockPlate",x+side*w*.24,7.5,z,w*.38,10.8,1.08,steel,false)
                    part(leaf,view.center,"LockIndicator",x+side*.65,5.1,z,.23,1.1,1.19,amber,false)
                end
                if cabin then
                    state.hidden={}
                    for _,p in ipairs(cabin:GetChildren())do
                        local n=p.Name
                        if not (n=="RoomFloor" or n=="RoomCeiling" or n:match("Wall$") or n:match("^Door") or n:match("Sign")) then
                            local function hide(q)
                                if q:IsA("BasePart") then
                                    state.hidden[#state.hidden+1]={part=q,trans=q.Transparency,collide=q.CanCollide,query=q.CanQuery}
                                    q.Transparency=1;q.CanCollide=false;q.CanQuery=false
                                elseif q:IsA("SurfaceGui") then
                                    state.hidden[#state.hidden+1]={gui=q,enabled=q.Enabled};q.Enabled=false
                                elseif q:IsA("PointLight") then
                                    state.hidden[#state.hidden+1]={gui=q,enabled=q.Enabled};q.Enabled=false
                                end
                            end
                            hide(p);for _,q in ipairs(p:GetDescendants())do hide(q)end
                        end
                    end
                end
                setRoomPower(view,state,cabin,id,false)
            else
                setRoomPower(view,state,cabin,id,true)
                if state.door then state.door:Destroy();state.door=nil end
                if cabin and state.hidden then
                    for _,item in ipairs(state.hidden)do
                        if item.part then
                            item.part.Transparency=item.trans;item.part.CanCollide=item.collide;item.part.CanQuery=item.query
                        elseif item.gui then item.gui.Enabled=item.enabled end
                    end
                    state.hidden=nil
                end
            end
            if state.pad then
                local visible=not open
                local purchasable=state.purchasable==true
                state.pad.Transparency=visible and purchasable and 0 or 1;state.panel.Transparency=visible and 0 or 1;state.pole.Transparency=visible and 0 or 1
                state.label.Parent.Enabled=visible;state.backLabel.Parent.Enabled=visible
            end
        end
    end
end
-- R4-B Orbit: lower physical ceiling, chamfered/segmented collision envelope,
-- perimeter operators only. The original bulkhead doorway stays untouched.
local function orbitLine(m,c,name,x,z,X,Z,y,h,depth,col,solid,mat)
    local dx,dz=X-x,Z-z
    local p=part(m,c,name,(x+X)/2,y,(z+Z)/2,math.sqrt(dx*dx+dz*dz),h,depth,col,solid,mat)
    p.CFrame=p.CFrame*CFrame.Angles(0,-math.atan2(dz,dx),0)
    return p
end
local function orbitBridge(m,c)
    -- Approved R4 tapered sketch 02, actual 70 x 48 plan. Rounded 15-stud
    -- nose flares continuously into the wider rear, not a box with ribs.
    local outline={{-230,-7.5},{-227,-10.7},{-220,-12.7},{-208,-15},{-191,-19},{-174,-23},{-162,-24},{-160,-19},
                   {-160,19},{-162,24},{-174,23},{-191,19},{-208,15},{-220,12.7},{-227,10.7},{-230,7.5}}
    for i=1,#outline do
        local a,b=outline[i],outline[i%#outline+1]
        local x,z,X,Z=a[1],a[2],b[1],b[2]
        if x==-160 and X==-160 then
            -- Existing shared forward corridor bulkhead and its aperture.
            continue
        end
        local clipped=x~=X and z~=Z
        if clipped then
            orbitLine(m,c,"OrbitBulkhead",x,z,X,Z,11,22,.85,steelWall,true)
        end
        -- A low plinth plus coherent upper wall band follows the actual shape.
        -- On existing outer straight segments move inwards so no coplanar face.
        local dx,dz=X-x,Z-z
        local len=math.sqrt(dx*dx+dz*dz)
        local nx,nz=dz/len,-dx/len
        if ((x+X)*.5+195)*nx+((z+Z)*.5)*nz>0 then nx,nz=-nx,-nz end
        local ax,az,bx,bz=x+nx*.65,z+nz*.65,X+nx*.65,Z+nz*.65
        -- End-trim keeps adjacent bands from sharing coincident corner faces.
        ax,az,bx,bz=ax+dx/len*.65,az+dz/len*.65,bx-dx/len*.65,bz-dz/len*.65
        orbitLine(m,c,"OrbitWallPlinth",ax,az,bx,bz,2.1,4.2,.22,C(75,86,94),false)
        orbitLine(m,c,"OrbitWallHeader",ax,az,bx,bz,15.65,5.9,.30,roofCol,false)
        orbitLine(m,c,"OrbitBorder",ax,az,bx,bz,12.58,.18,.44,C(65,126,139),false,Enum.Material.Neon)
        if clipped then
            orbitLine(m,c,"OrbitCornerInset",ax,az,bx,bz,8.35,7.5,.24,C(77,95,105),false)
            -- Each physical ceiling facet follows the corresponding tapered
            -- wall segment. Outer edge 17.5, inner edge 22; narrow prow uses
            -- progressively shallower horizontal bevels to preserve headroom.
            local depth=math.clamp(math.abs((z+Z)/2)*.34,2.7,7.5)
            local yaw=-math.atan2(dz,dx)
            local side=(nx*math.sin(yaw)+nz*math.cos(yaw))<0 and 1 or -1
            local mx,mz=(x+X)/2+nx*depth/2,(z+Z)/2+nz*depth/2
            local roof=part(m,c,"OrbitCeilingBevel",mx,19.75,mz,len+.24,.68,
                math.sqrt(depth^2+4.5^2)+.18,roofCol,true)
            roof.CFrame=roof.CFrame*CFrame.Angles(0,yaw,0)*CFrame.Angles(side*math.atan2(4.5,depth),0,0)
            orbitLine(m,c,"OrbitBevelSeam",x+nx*depth,z+nz*depth,X+nx*depth,Z+nz*depth,
                21.63,.18,.22,steel,false)
        end
    end
    -- Existing straight nose window lowered below true 22-stud ceiling.
    local pano=part(m,c,"BridgePanorama",-229.11,9.5,0,.2,7.4,14.4,dark,false,Enum.Material.Glass)
    pano.Color=C(48,85,103);pano.Reflectance=.16
    for z=-6,6,6 do
        part(m,c,"PanoramaMullion",-228.82,9.5,z,.55,7.6,.38,light,false)
    end
    for _,y in ipairs({5.6,13.4})do part(m,c,"PanoramaSill",-228.8,y,0,.65,.42,14.8,steel,false)end
    for _,side in ipairs({-1,1})do
        orbitLine(m,c,"NoseAnglePanorama",-229.54,side*7.52,-227.02,side*10.15,9.5,7.2,.22,C(48,85,103),false,Enum.Material.Glass)
        orbitLine(m,c,"NoseAnglePanorama",-226.75,side*10.1,-220.25,side*12.01,9.5,7.2,.22,C(48,85,103),false,Enum.Material.Glass)
    end
    -- Concentric suspended annulus: subtle edge glow, existing PointLights
    -- continue to supply diffuse light. Ring parts do not add lights.
    for j=0,23 do
        local a,b=j*2*math.pi/24,(j+1)*2*math.pi/24
        for _,q in ipairs({{14.6,21.05,1.55,steel},{13.6,20.4,.75,light},{12.8,20.01,.22,C(62,125,138)}})do
            local r=q[1]
            orbitLine(m,c,"OrbitCeilingRing",-195+r*math.cos(a),.78*r*math.sin(a),
                -195+r*math.cos(b),.78*r*math.sin(b),q[2],.34,q[3],q[4],false,
                r<13 and Enum.Material.Neon or Enum.Material.Metal)
        end
    end
    -- Perimeter workspaces plus the approved separate compact captain seat.
    -- Eight actually placed perimeter workplaces
    -- leave the useful 8+ stud passages around the retained chart table.
    local stations={{-211,-10.7,-1.28},{-211,10.7,1.28},{-194,-15.6,-1.36},{-194,15.6,1.36},{-178,-19,-1.39},{-178,19,1.39}}
    for _,q in ipairs(stations)do
        local x,z,rot=q[1],q[2],q[3]
        local function item(name,u,y,v,w,h,d,col,solid,mat)
            local p=part(m,c,name,x+u*math.cos(rot)+v*math.sin(rot),y,
                z-u*math.sin(rot)+v*math.cos(rot),w,h,d,col,solid,mat)
            p.CFrame=p.CFrame*CFrame.Angles(0,rot,0);return p
        end
        item("BridgeWorkstation",0,1.56,0,4.6,3.12,6.6,steel,true)
        item("ConsoleDeck",0,3.25,0,4.8,.26,6.8,light,false)
        item("BridgeConsoleScreen",-1.56,4.23,0,.48,1.70,5.7,dark,false)
        item("MonitorGlass",-1.25,4.24,0,.14,1.16,4.9,C(47,93,109),false)
        item("MonitorStatus",-1.14,4.83,0,.10,.12,4.5,C(65,126,139),false,Enum.Material.Neon)
        for _,v in ipairs({-2,0,2})do
            item("ControlKeyBank",.8,3.47,v,1.55,.18,1.45,dark,false)
            item("ConsoleIndicator",.8,3.62,v,.42,.12,.43,C(69,140,151),false,Enum.Material.Neon)
        end
        item("SeatFoot",4.0,.38,0,1.65,.76,1.82,steel,true)
        item("SeatStand",4.0,1.1,0,.8,1.1,.8,light,true)
        item("SeatCushion",4.0,1.94,0,2.2,.58,2.2,dark,true)
        item("SeatBack",5.04,2.80,0,.46,1.77,2.25,C(72,81,91),false)
        for _,v in ipairs({-1.26,1.26})do item("SeatArm",4.08,2.75,v,1.55,.34,.34,steel,false)end
    end
    -- Two custom forward consoles reproduce the approved shaped sketch.
    -- Solid adjacent hull sections follow the taper; thin angled edge strips
    -- define a continuous polygon silhouette and preserve 6-stud central gap.
    for _,side in ipairs({-1,1})do
        local slices={{-228.5,-227.15,3.0,7.70},{-227.15,-225.4,3.0,8.62},
                      {-225.4,-223.35,3.1,9.4},{-223.35,-221.2,3.2,9.85}}
        for _,q in ipairs(slices)do
            local x0,x1,z0,z1=q[1],q[2],q[3],q[4]
            part(m,c,"TaperConsoleHull",(x0+x1)/2,1.56,side*(z0+z1)/2,x1-x0,3.12,z1-z0,steel,true)
            part(m,c,"TaperConsoleDeck",(x0+x1)/2,3.25,side*(z0+z1)/2,x1-x0,.26,z1-z0,light,false)
        end
        local edges={{-228.5,3.0,-228.5,7.7},{-228.5,7.7,-225.4,9.4},{-225.4,9.4,-221.2,9.85},
                     {-221.2,9.85,-221.2,3.2},{-221.2,3.2,-228.5,3.0}}
        for _,e in ipairs(edges)do
            orbitLine(m,c,"TaperConsoleEdge",e[1],side*e[2],e[3],side*e[4],3.29,.21,.23,dark,false)
        end
        orbitLine(m,c,"TaperConsoleScreen",-227.85,side*3.7,-227.85,side*7.1,4.16,1.53,.39,dark,false)
        orbitLine(m,c,"TaperConsoleGlass",-227.58,side*3.9,-227.58,side*6.9,4.16,1.10,.10,C(47,93,109),false)
        orbitLine(m,c,"TaperConsoleScreen",-227.66,side*7.15,-225.6,side*8.6,4.16,1.53,.36,dark,false)
        orbitLine(m,c,"TaperConsoleGlass",-227.47,side*7.22,-225.42,side*8.41,4.16,1.10,.10,C(47,93,109),false)
        for _,z in ipairs({4.3,6.1,7.8})do
            part(m,c,"TaperControlBank",-223.30,3.47,side*z,1.7,.18,1.35,dark,false)
            part(m,c,"ConsoleIndicator",-223.30,3.62,side*z,.42,.12,.43,cyan,false,Enum.Material.Neon)
        end
        local x,z=-218.2,side*6.2
        part(m,c,"SeatFoot",x,.38,z,1.65,.76,1.82,steel,true)
        part(m,c,"SeatStand",x,1.1,z,.8,1.1,.8,light,true)
        part(m,c,"SeatCushion",x,1.94,z,2.2,.58,2.2,dark,true)
        part(m,c,"SeatBack",x+1.04,2.8,z,.46,1.77,2.25,C(72,81,91),false)
    end
    -- Compact captain position, behind the map island, looking toward the
    -- panoramic nose. An actual seat and low step deck; no second map or
    -- invented interaction. Both approach lanes at |z|>=7 stay open.
    local x=-175.0
    part(m,c,"CaptainDeckStep",x,.15,0,6.6,.30,8.0,steel,true)
    part(m,c,"CaptainDeck",x,.41,0,5.6,.22,6.8,C(82,96,106),true)
    for _,side in ipairs({-1,1})do
        part(m,c,"CaptainDeckEdge",x,.54,side*3.23,5.1,.035,.15,C(66,122,136),false,Enum.Material.Neon)
    end
    part(m,c,"CaptainSeatPedestal",x,1.14,0,1.65,1.24,2.1,dark,true)
    part(m,c,"CaptainSeatShell",x,2.06,0,2.68,.64,2.82,steel,true)
    part(m,c,"CaptainSeatCushion",x,2.46,0,2.22,.28,2.40,C(53,63,73),false,Enum.Material.Fabric)
    local seat=part(m,c,"CaptainSeatBack",x+1.18,3.54,0,.62,2.48,2.65,dark,true)
    seat.CFrame=seat.CFrame*CFrame.Angles(0,0,-.10)
    part(m,c,"CaptainSeatHeadrest",x+1.30,4.92,0,.48,.56,1.60,steel,false)
    for _,side in ipairs({-1,1})do
        part(m,c,"CaptainArmPost",x+.27,2.85,side*1.41,.45,.82,.39,steel,true)
        part(m,c,"CaptainArmrest",x+.15,3.32,side*1.41,2.0,.38,.43,dark,true)
    end
    -- Perimeter service racks: mounted, shallow and separated from seats.
    for _,side in ipairs({-1,1})do
        for _,x in ipairs({-202,-185})do
            local z=side*(x==-202 and 15.0 or 19.1)
            part(m,c,"OrbitAuxRack",x,4.4,z,6.5,8.8,1.9,graphite,true)
            for _,y in ipairs({2,4,6,8})do
                part(m,c,"OrbitRackFace",x,y,z-side*1.03,5.85,1.48,.13,steel,false)
                part(m,c,"OrbitRackReadout",x+2.0,y,z-side*1.13,.72,.28,.10,cyan,false)
            end
        end
    end
    for _,z in ipairs({-9.5,9.5})do
        for _,x in ipairs({-170,-181,-191,-201})do
            part(m,c,"BridgeAisleMarker",x,.015,z,4.8,.03,.20,C(65,126,139),false,Enum.Material.Neon)
        end
    end
end
function F.create(parent,center,selectedShip,selectedName)
    local model=Instance.new("Model");model.Name="ShipyardR2";model.Parent=parent
    local c=center
    local rooms=shell(model,c)
    -- Bridge: original navigation table, two banks of consoles, panorama.
    local command=rooms.command
    orbitBridge(command,c)
    local tableBase=part(command,c,"MapTable",-195,1.8,0,3.6,13,13,steel,true)
    tableBase.Shape=Enum.PartType.Cylinder;tableBase.CFrame=tableBase.CFrame*CFrame.Angles(0,0,math.pi/2)
    local tableTop=part(command,c,"MapHolo",-195,3.8,0,.22,10.6,10.6,C(45,99,111),false,Enum.Material.SmoothPlastic)
    tableTop.Shape=Enum.PartType.Cylinder;tableTop.CFrame=tableTop.CFrame*CFrame.Angles(0,0,math.pi/2)
    -- A low inner chart and an inset bezel, no luminous solid spanning the room.
    local chart=part(command,c,"NavigationDial",-195,3.97,0,.1,8.6,8.6,C(45,64,76),false)
    chart.Shape=Enum.PartType.Cylinder;chart.CFrame=chart.CFrame*CFrame.Angles(0,0,math.pi/2)
    for k=0,11 do
        local a=k*math.pi/6
        local tick=part(command,c,"AzimuthMark",-195+4.65*math.cos(a),3.97,4.65*math.sin(a),.48,.06,.12,light,false)
        tick.CFrame=tick.CFrame*CFrame.Angles(0,-a,0)
    end
    -- Warehouse: actual empty shelving, with unobstructed central supply aisle.
    local warehouse=rooms.warehouse
    for _,x in ipairs({16,48})do
        for _,z in ipairs({-30,-47,-64,-81,-98})do
            for _,s in ipairs({-1,1})do part(warehouse,c,"RackPost",x+s*5.2,5.5,z,.65,11,.8,steel,true)end
            for _,y in ipairs({1.2,5.8,10.4})do part(warehouse,c,"EmptyRackShelf",x,y,z,11,.45,6,light,true)end
            part(warehouse,c,"RackStripe",x,10.75,z+3.1,10.5,.20,.25,mint,false,Enum.Material.Neon)
        end
    end
    -- Subdued warehouse aisle identity, no added illumination instances.
    -- Thin strips on the aisle sides of each rack row, well above aisle floor.
    for _,x in ipairs({22.0,41.9})do
        for _,z in ipairs({-30,-47,-64,-81,-98})do
            part(warehouse,c,"RackAisleMarker",x,6.1,z,.16,.22,4.8,C(64,123,107),false,Enum.Material.Neon)
        end
    end
    -- Cargo hold: empty pallets, genuine stock IDs later. Crane rails and
    -- overhead cargo route above all pedestrian movement.
    local cargo=rooms.loading
    for i=1,2 do floorPad(cargo,c,"Pallet"..i,157+(i-1)*15,-87,12,12,mint)end
    for _,x in ipairs({151,190})do
        part(cargo,c,"CraneSupport",x,9,-89,2,18,2,steel,true)
        part(cargo,c,"CraneRail",x,18,-62,1.5,1.5,53,light,false)
    end
    part(cargo,c,"CraneCrossbeam",170.5,17,-90,40,1.8,2.2,amber,false)
    part(cargo,c,"CraneTrolley",172,15.2,-90,3.2,2.2,3,dark,false)
    for _,z in ipairs({-42,-59})do
        part(cargo,c,"CargoBayMark",172,.065,z,17,.14,9,steel,false)
    end
    kiosk(cargo,c,"LoadingConsole",177.5,-27,Enum.NormalId.Left,"ПОГРУЗКА",mint)
    marker(cargo,c,"LoadingWayfinding",177.5,-27,"ТЕРМИНАЛ",mint,5.08,4.7,Enum.NormalId.Back)
    -- Hangar: arched industrial roof and two clear landing pads. Only one
    -- actual authenticated selected ship gets an inert parked projection.
    local hangar=rooms.hangar
    floorPad(hangar,c,"HangarPad",84,59,74,70,blue)
    floorPad(hangar,c,"HangarPad",148,59,48,70,blue)
    for _,z in ipairs({29,61,93})do
        for _,x in ipairs({45,197})do
            part(hangar,c,"HangarPier",x,16,z,2.2,32,2.1,steel,false)
        end
        part(hangar,c,"HangarRoofRib",121,43,z,151,1.7,2,light,false)
        for _,side in ipairs({-1,1})do
            local x=side<0 and 63 or 179
            local brace=part(hangar,c,"HangarSlope",x,36,z,37,1.7,2,light,false)
            brace.CFrame=brace.CFrame*CFrame.Angles(0,0,side<0 and .4 or -.4)
        end
    end
    if type(selectedShip)=="number" and selectedShip>=1 and selectedShip<=5 and type(selectedName)=="string" then
        ship(hangar,c,84,59,selectedShip,selectedName)
    end

    -- Physical hangar pads need no empty-slot signage.
    marker(hangar,c,"ReturnDoor",187,119.42,"К КОРАБЛЮ",cyan,5.2,12,Enum.NormalId.Front)
    for z=19,108,7 do
        for _,x in ipairs({182,192})do part(hangar,c,"ExitPath",x,.045,z,.28,.05,4,blue,false,Enum.Material.Neon)end
    end
    -- The empty installation floor and neutral terminal exist before purchase.
    local factory=rooms.factory
    floorPad(factory,c,"BuildPad",102,-69,76,80,amber)
    local label=kiosk(factory,c,"BuildConsole",106.5,-27,Enum.NormalId.Left,"ПРОИЗВОДСТВО\nОЖИДАНИЕ",amber)
    local buildTitle=marker(factory,c,"FactoryWayfinding",106.5,-27,"СТАНОК",amber,5.08,4.7,Enum.NormalId.Back)
    fitOut(rooms,c)
    local view={model=model,center=c,label=label,buildTitle=buildTitle,tier=nil,status=nil,installed=nil,boxes={},motion=nil,rooms=rooms}
    makeAccess(view)
    return view
end

local function belt(m,c,name,x1,z1,x2,z2)
    assert(x1==x2 or z1==z2)
    local alongX=z1==z2
    local length=alongX and math.abs(x2-x1) or math.abs(z2-z1)
    local x,z=(x1+x2)/2,(z1+z2)/2
    part(m,c,name.."Base",x,.75,z,alongX and length or 6.4,1.5,alongX and 6.4 or length,dark,true)
    part(m,c,name.."Surface",x,1.56,z,alongX and length or 5.3,.12,alongX and 5.3 or length,C(58,72,86),false)
    for _,s in ipairs({-1,1})do
        part(m,c,name.."Rail",x+(alongX and 0 or s*3),1.85,z+(alongX and s*3 or 0),alongX and length or .35,.34,alongX and .35 or length,light,false)
        part(m,c,name.."Accent",x+(alongX and 0 or s*3.28),1.98,z+(alongX and s*3.28 or 0),alongX and length or .12,.08,alongX and .12 or length,amber,false,Enum.Material.Neon)
    end
    for i=1,math.max(1,math.floor(length/2.5))do
        local count=math.max(1,math.floor(length/2.5));local t=length*(i-.5)/count-length/2
        part(m,c,name.."Roller",x+(alongX and t or 0),1.66,z+(alongX and 0 or t),alongX and .24 or 5.1,.11,alongX and 5.1 or .24,steel,false)
    end
end
local function cylinder(m,c,name,x,z,y,height,diameter,color,solid,material)
    local p=part(m,c,name,x,y,z,height,diameter,diameter,color,solid,material)
    p.Shape=Enum.PartType.Cylinder;p.CFrame=p.CFrame*CFrame.Angles(0,0,math.pi/2)
    return p
end
local function machine(m,c,name,x,z,height,col)
    cylinder(m,c,name.."Plinth",x,z,.8,1.6,14,steel,true)
    cylinder(m,c,name.."Drum",x,z,height/2+1.6,height,11.8,dark,true)
    cylinder(m,c,name.."Cap",x,z,height+1.9,.65,13.1,light,false)
    cylinder(m,c,name.."StatusRing",x,z,height+2.28,.13,10,col,false,Enum.Material.Neon)
    cylinder(m,c,name.."CapCore",x,z,height+2.37,.14,7.7,dark,false)
    for _,s in ipairs({-1,1})do
        part(m,c,name.."MountBracket",x+s*4.75,.65,z+4.4,2.2,1.3,1.8,steel,false)
        part(m,c,name.."MaintenanceSpine",x+s*5.6,height*.52+1.6,z,.6,height*.84,1.1,light,false)
        part(m,c,name.."FluidGuard",x+s*4.7,height*.57+1.6,z-3.9,.6,height*.74,1.3,steel,false)
    end
    for _,frac in ipairs({.28,.68})do
        cylinder(m,c,name.."Collar",x,z,1.6+height*frac,.38,12.15,steel,false)
    end
    local panel=part(m,c,name.."Control",x,5.8,z+5.9,7.2,2.5,.28,steel,false)
    sign(panel,name,Enum.NormalId.Back,col,false)
end
local function bridge(m,c,name,x1,z1,x2,z2,y,w)
    local alongX=z1==z2;assert(alongX or x1==x2)
    local length=alongX and math.abs(x2-x1) or math.abs(z2-z1)
    local x,z=(x1+x2)/2,(z1+z2)/2
    part(m,c,name.."Beam",x,y,z,alongX and length or w,1.6,alongX and w or length,steel,false)
    part(m,c,name.."Track",x,y+.9,z,alongX and length or w-.6,.18,alongX and w-.6 or length,dark,false)
    for _,s in ipairs({-1,1})do
        part(m,c,name.."Rail",x+(alongX and 0 or s*(w/2-.2)),y+1.2,z+(alongX and s*(w/2-.2) or 0),
            alongX and length or .18,.26,alongX and .18 or length,cyan,false,Enum.Material.Neon)
    end
end
function F.update(view,committedTier,enabled,pending,remaining,duration)
    if committedTier~=0 and committedTier~=1 then return false end
    if view.tier~=committedTier then
        if view.installed then view.installed:Destroy();view.installed=nil;view.motion=nil end
        if committedTier==1 then
            local m=Instance.new("Model");m.Name="InstalledFactoryL1";m.Parent=view.model;local c=view.center
            -- One paid workshop tier: two parallel physical paths belonging to
            -- that same order, not a second factory, speed buff or payout.
            for _,z in ipairs({-89,-53})do
                machine(m,c,"ПРИЁМ",77,z,11,amber)
                belt(m,c,"FeedBelt",84,z,94,z)
                machine(m,c,"ОБРАБОТКА",101,z,14,cyan)
                belt(m,c,"SortBelt",108,z,118,z)
                machine(m,c,"КОНТРОЛЬ",125,z,12,mint)
            end
            -- High supply output from warehouse to factory, over the separate
            -- freight throat; elevated transfer leaves corridor entirely open.
            bridge(m,c,"SupplyBridge",50,-72,66,-72,18,7)
            bridge(m,c,"SupplyRow",69,-89,69,-53,18,6)
            bridge(m,c,"CollectionRow",135,-89,135,-53,18,6)
            bridge(m,c,"FactoryCargoBridge",138,-72,191,-72,18,7)
            bridge(m,c,"CargoTurn",194,-72,194,-20.5,18,6)
            bridge(m,c,"CargoConnector",194,-18,199,-18,18,5)
            bridge(m,c,"CargoPedestrianOverpass",199,-15.5,199,23,18,4)
            for _,q in ipairs({{50,-72},{69,-72},{135,-72},{194,-72},{199,23}})do
                part(m,c,"LiftStructure",q[1],9,q[2],2.1,18,2.1,steel,true)
            end
            local indicator=part(m,c,"WorkInProgressSignal",88,2.38,-89,1.8,1.55,1.55,cyan,false,Enum.Material.Neon)
            indicator.Transparency=1
            view.motion=indicator;view.motionKey=nil;view.installed=m
        end
        view.buildTitle.Text=committedTier==1 and "ЦЕХ I" or "СТАНОК";view.tier=committedTier
    end
    local status=committedTier==0 and (pending and "ОЖИДАНИЕ\nПОДТВЕРЖДЕНИЯ" or "ПРОИЗВОДСТВО\nОЖИДАНИЕ")
        or enabled==true and "ЦЕХ I\nРАБОТА" or pending and "ЦЕХ I\nПРОВЕРКА" or "ЦЕХ I\nПАУЗА"
    if status~=view.status then view.label.Text=status;view.status=status end
    if view.motion then
        local valid=enabled==true and type(remaining)=="number" and type(duration)=="number" and duration>0 and remaining>=0 and remaining<=duration
        if valid then
            local t=math.floor(math.clamp(1-remaining/duration,0,1)*200+.5)/200
            if view.motionKey~=t then
                local x,y,z
                if t<.24 then x,y,z=84+10*t/.24,2.38,-89
                elseif t<.5 then x,y,z=108+10*(t-.24)/.26,2.38,-89
                elseif t<.75 then x,y,z=135+59*(t-.5)/.25,19.5,-72
                else x,y,z=194,19.5,-72+54*(t-.75)/.25 end
                view.motion.CFrame=CFrame.new(view.center+V(x,y,z))
                view.motion.Transparency=0;view.motionKey=t
            end
        elseif view.motionKey~=nil then view.motion.Transparency=1;view.motionKey=nil end
    end
    return true
end
function F.stock(view,stock)
    for i=1,2 do
        local name=stock[i] and "Batch_"..stock[i]
        local box=view.boxes[i]
        if box and box.Name~=name then box:Destroy();view.boxes[i]=nil end
        if name and not view.boxes[i] then
            box=part(view.model,view.center,name,157+(i-1)*15,2.5,-87,10,5,10,amber,true)
            sign(box,"ПАРТИЯ "..stock[i].."\n4 Т",Enum.NormalId.Back,ivory,false)
            view.boxes[i]=box
        end
    end
end
function F.destroy(view) view.model:Destroy() end
return table.freeze(F)
