-- Local geometry only, for a future server-confirmed production branch.
-- This never starts a job, dispenses resources, creates a physical plot or
-- implies that a branch is owned. Caller supplies the station origin (not a site).
local D={}
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local rgb=Color3.fromRGB
local metal,neon=Enum.Material.Metal,Enum.Material.Neon
local charcoal,steel,silver=rgb(33,43,66),rgb(102,122,142),rgb(170,203,222)
local hue={logistics=rgb(240,175,88),research=rgb(145,215,231),engineering=rgb(158,220,165)}
local function part(m,name,cf,size,color,material,shape,alpha)
    local p=Instance.new("Part")
    p.Name=name;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
    p.Material=material or metal;p.Color=color;p.Size=size;p.CFrame=cf
    if shape then p.Shape=shape end
    p.Transparency=alpha or 0;p.Parent=m
    return p
end
function D.module(parent,cf,key)
    local accent=hue[key]
    if not accent then return nil end
    local m=Instance.new("Model");m.Name="StationProduction_"..key
    local function at(name,x,y,z,sx,sy,sz,col,mat,shape,alpha)
        return part(m,name,cf*C(x,y,z),V(sx,sy,sz),col,mat,shape,alpha)
    end
    -- Front service deck attached to the original L2/L3 core. No geometry
    -- extends sideways into the existing pods, crosses the front status bar,
    -- or occupies the L3 collector at z >= -15.5.
    at("Mount",0,13,-23.5,24,5,15,steel)
    if key=="logistics" then
        -- Two identifiable sorting bins, a low central material track and
        -- a pair of quiet amber status strips, not animated machinery.
        for _,sign in ipairs({-1,1}) do
            at("SorterBin",sign*8,18.3,-24.5,6.8,5.6,10,accent)
            at("BinInset",sign*8,21.2,-24.5,5,.25,7.6,charcoal)
            at("BinMarker",sign*8,18.8,-29.65,4.6,.8,.3,accent,neon,nil,.22)
        end
        at("SorterTrack",0,16.1,-24.5,4.4,1.3,12,silver,Enum.Material.DiamondPlate)
        at("TrackSpine",0,17,-24.5,2.1,.3,11,charcoal)
    elseif key=="research" then
        -- A low-profile instrument dome, not another collector/tower.
        part(m,"DomeSeat",cf*C(0,16,-25.1)*R(0,0,math.pi/2),V(3.8,19,19),steel,metal,Enum.PartType.Cylinder)
        at("ObservationDome",0,21.3,-24.5,17,12,17,rgb(75,126,150),Enum.Material.Glass,Enum.PartType.Ball,.16)
        at("DomeCap",0,27,-24.5,5,1.4,5,steel)
        for _,sign in ipairs({-1,1}) do
            at("ReadoutWing",sign*9.5,17.4,-24.5,3,2.5,11,silver)
            at("ReadoutStripe",sign*9.5,18.9,-24.5,2.2,.35,7.4,accent,neon,nil,.28)
        end
    else
        -- An open, unmistakable vertical service frame. The opening is
        -- merely a silhouette, never a traversable or interactive collider.
        for _,sign in ipairs({-1,1}) do
            at("GantryPost",sign*10,22,-24.5,4,13,7,silver)
            at("Footing",sign*10,16,-24.5,5,2,9,charcoal)
            at("PostStripe",sign*10,22,-28.15,1.2,8,.35,accent,neon,nil,.26)
        end
        at("GantryBeam",0,29,-24.5,24,4,7,steel)
        at("InspectionHead",0,26,-24.5,7,3,6,rgb(69,91,107))
    end
    m.WorldPivot=cf;m.Parent=parent
    return m
end
return D
