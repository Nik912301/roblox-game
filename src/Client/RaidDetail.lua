-- Fictional, client-only silhouettes. Only the authoritative raid snapshot may
-- decide when and where these models are shown. No physical or interactive parts.
local D={}
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local rgb=Color3.fromRGB
local metal,rough,neon=Enum.Material.Metal,Enum.Material.CorrodedMetal,Enum.Material.Neon
local basalt,iron,oxide=rgb(33,38,47),rgb(95,102,111),rgb(128,70,53)
local amber,cream=rgb(218,150,81),rgb(209,193,166)
local function part(m,name,cf,size,color,material,wedge,transparency)
    local p=Instance.new(wedge and "WedgePart" or "Part")
    p.Name=name;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
    p.Material=material or metal;p.Color=color;p.Size=size;p.CFrame=cf
    p.Transparency=transparency or 0;p.Parent=m
    return p
end
function D.cruiser(parent,cf)
    local m=Instance.new("Model");m.Name="RaidCruiser"
    local function at(name,x,y,z,sx,sy,sz,col,mat,fin,alpha)
        return part(m,name,cf*C(x,y,z),V(sx,sy,sz),col,mat,fin,alpha)
    end
    -- An old interstellar convoy hull: keel, blunt forebay, paired industrial
    -- pontoons and an open stern notch. Nose faces -Z, as all player hulls do.
    at("Keel",0,0,3,44,22,182,basalt)
    at("Forebay",0,5,-58,54,24,80,iron,metal,true)
    at("LowerBow",0,-9,-64,40,9,65,oxide,rough,true)
    at("Bridge",0,17,-22,35,16,45,iron,metal,true)
    at("BridgeGlass",0,20,-42,27,6,9,rgb(44,63,76),Enum.Material.Glass)
    at("ServiceDeck",0,12,25,36,9,46,cream,metal)
    for _,s in ipairs({-1,1}) do
        at("PontonBeam",s*40,0,10,26,15,144,basalt)
        part(m,"ForeShoulder",cf*C(s*39,7,-46)*R(0,-s*.10,0),V(23,18,55),oxide,rough,true)
        at("UpperCargo",s*40,10,6,20,13,70,iron,metal)
        at("AftPonton",s*40,5,57,24,20,38,oxide,rough)
        at("CrossBrace",s*29,-5,2,23,11,15,cream,metal)
        at("ServiceStripe",s*40,17,7,13,1.3,52,oxide,metal)
        -- Two low-key contact strips on opposite faces; no animation, light,
        -- billboard or through-wall indicator is created by the model itself.
        at("ContactBand",s*40,17.2,-28,13,1.4,8,amber,neon,false,.24)
        at("ContactBandLower",s*40,-8,25,14,1.2,8,amber,neon,false,.30)
        at("SternCap",s*40,4,78,18,13,4,iron,metal)
    end
    -- High-contrast chevrons distinguish the convoy from a station at range.
    for _,s in ipairs({-1,1}) do
        part(m,"ConvoyChevron",cf*C(s*8,25,-20)*R(0,s*.60,0),V(2,1.1,23),amber,metal)
        part(m,"ConvoyChevronLower",cf*C(s*8,-11.2,-20)*R(0,-s*.60,0),V(2,1.1,23),cream,metal)
    end
    m.WorldPivot=cf;m.Parent=parent
    return m
end
function D.cargo(parent,cf)
    local m=Instance.new("Model");m.Name="RaidCargoCrate"
    -- Light, short, unmistakable freight box; no proximity/ownership logic.
    part(m,"CrateBody",cf,V(12,9,12),rgb(114,92,55),rough)
    part(m,"CrateLid",cf*C(0,4.9,0),V(11,1.5,11),cream,metal)
    for _,s in ipairs({-1,1}) do
        part(m,"Retainer",cf*C(s*4.2,0,0),V(1.7,10,12.6),basalt,metal)
        part(m,"AmberHandle",cf*C(0,0,s*6.3),V(5,2,.8),amber,neon,false,.20)
    end
    part(m,"TopSeal",cf*C(0,5.75,0),V(5,.4,5),amber,metal)
    part(m,"BottomSeal",cf*C(0,-5,0),V(5,.4,5),cream,metal)
    m.WorldPivot=cf;m.Parent=parent
    return m
end
return D
