-- Candidate physical exterior dock wings. Keep feature OFF until exact
-- obstacle/route validation and integrated Studio flight verification.
-- Every row is an axis-aligned opaque primary part, shared with server
-- collision; no enlarged docking/port sphere and no player ownership.
local V=Vector3.new
local G={enabled=true}
local connector={
    {112,222,65,9,96,12,"truss"},{138,222,65,9,96,12,"truss"},
    {125,180,65,40,8,20,"tie"},{125,264,65,40,8,20,"tie"},{125,222,65,40,6,20,"tie"},
    {147,282,70,28,44,24,"neck"},
}
local wings={
    nacre={
        {190,360,80,42,160,50,"spine"},
        {190,310,80,124,30,74,"dock"},{190,410,80,124,30,74,"dock"},
        {150,360,80,26,64,78,"pod"},{230,360,80,26,64,78,"pod"},
        {190,360,80,110,8,18,"deck"},
    },
    thalas={
        {190,360,80,32,170,44,"spine"},
        {162,325,80,46,45,92,"pod"},{218,325,80,46,45,92,"pod"},
        {162,395,80,46,45,92,"pod"},{218,395,80,46,45,92,"pod"},
        {190,360,80,116,12,100,"deck"},
    },
    rune={
        {190,360,80,48,170,50,"spine"},
        {190,424,80,98,24,90,"dock"},{190,296,80,98,24,90,"dock"},
        {148,360,80,16,90,90,"sensor"},{232,360,80,16,90,90,"sensor"},
        {190,360,80,120,12,30,"deck"},
    },
}
for _,id in ipairs({"nacre","thalas","rune"}) do
    local rows={};G[id]=rows
    for _,side in ipairs({-1,1}) do
        for _,list in ipairs({connector,wings[id]}) do
            for _,r in ipairs(list) do
                table.insert(rows,{id="portExterior:"..tostring(#rows+1),center=V(side*r[1],side*r[2],r[3]),size=V(r[4],r[5],r[6]),role=r[7]})
            end
        end
    end
end
-- R2 shared assembly port, not the player's small purchased-district preview.
-- Model-space X is the long axis. Roll the solar wings toward the horizon
-- and mount the station below the established dock at world zero.
do
    local C,R=CFrame.new,CFrame.Angles
    local scale=1.92
    local cf=C(0,-195,28)*R(math.rad(72),math.rad(-5),0)
    local white,light,metal,deep,blue,orange="ice","silver","steel","frame","blue","copper"
    local function rgb(r,g,b) return r==42 and "solarA" or "solarB" end
    local rows={};G.outlands=rows
    local function add(name,pose,size,color,material,shape,dock)
        table.insert(rows,{id="portExterior:"..tostring(#rows+1),center=pose.Position,cf=pose,size=size,
            role=name,paint=color,material=material,shape=shape,dock=dock})
    end
    local function box(name,x,y,z,w,h,d,col,material,shape,rotation)
        add(name,cf*C(x*scale,y*scale,z*scale)*(rotation or R(0,0,0)),V(w,h,d)*scale,col,material,shape)
    end
    local function cyl(name,x,y,z,len,d1,d2,col) box(name,x,y,z,len,d1,d2,col,"metal","disc") end
    cyl("TransferHub",-6,0,0,45,58,54,white)
    cyl("CommandBridge",-202,0,5,40,38,34,white)
    cyl("BridgeNose",-232,0,5,9,23,22,light)
    cyl("ObservationBand",-225,0,5,7,40,36,blue)
    cyl("BridgeCollar",-181,0,4,8,27,25,metal)
    cyl("ForwardSpine",-139,0,0,82,36,32,metal)
    cyl("SpineWaist",-89,0,0,20,27,25,deep)
    cyl("ServiceSpine",-57,0,0,46,43,38,metal)
    for _,x in ipairs({-163,-108,-74,-40}) do cyl("SpineCollar",x,0,0,5,44,40,light) end
    for _,side in ipairs({-1,1}) do
        cyl("Habitat",-132,side*27,0,76,29,25,white)
        cyl("HabitatFront",-174,side*27,0,10,20,19,light)
        cyl("HabitatAft",-91,side*27,0,12,22,20,light)
        for _,x in ipairs({-151,-119}) do
            cyl("HabitatRib",x,side*27,0,4,31,27,metal)
            box("HabitatWindow",x+8,side*27,12.6,9,5,1.1,blue,"glass")
        end
        box("HabitatMount",-151,side*16,0,10,31,12,deep)
        box("HabitatMount",-109,side*16,0,9,30,11,metal)
    end
    local radius=65;local tangent=2*radius*math.tan(math.pi/20)
    for i=0,19 do
        local r=R(i*math.pi/10,0,0)
        local pos=r:VectorToWorldSpace(V(0,radius,0))
        box("RingShell",-10,pos.Y,pos.Z,13,8,tangent*1.01,i%5==0 and metal or white,"metal",nil,r)
    end
    for i=0,7 do
        local r=R(i*math.pi/4,0,0)
        local pos=r:VectorToWorldSpace(V(0,43.5,0))
        box("RingSpoke",-10,pos.Y,pos.Z,4,36,4,light,"metal",nil,r)
    end
    cyl("IndustrialSpine",55,0,0,78,43,39,white)
    for _,x in ipairs({34,64,86}) do box("CargoServicePanel",x,0,21,17,17,4,metal) end
    for _,y in ipairs({-12,12}) do for _,z in ipairs({-11,11}) do
        box("TrussRail",143,y,z,106,3.8,3.8,metal)
    end end
    for _,x in ipairs({99,145,192}) do
        box("TrussCrossY",x,0,-11,5,28,4,light)
        box("TrussCrossZ",x,-12,0,5,4,27,light)
        box("TrussCrossZ",x,12,0,5,4,27,light)
    end
    for _,side in ipairs({-1,1}) do
        box("SolarArm",42,side*49,0,7,66,8,metal)
        for _,x in ipairs({29,55}) do
            box("SolarRail",x,side*122,0,3,86,3,light)
            for i=0,3 do
                box("SolarCell",x,side*(87+i*20),0,23,18.5,2.2,i%2==0 and rgb(42,72,109) or rgb(51,87,126),"glass")
            end
        end
    end
    cyl("StandardDock",209,0,0,40,38,35,light)
    cyl("StandardDockRim",228,0,0,5,40,37,orange)
    cyl("StandardDockInset",231,0,0,1.7,30,27,deep)
    do
            for _,side in ipairs({-1,1}) do
            box("TechnologyMount",72,side*27,0,14,52,15,deep)
            cyl("TechnologyHousing",91,side*44,0,62,40,35,white)
            for _,x in ipairs({70,110}) do cyl("TechnologyCollar",x,side*44,0,5,43,38,metal) end
            box("TechnologyVent",89,side*44,17.8,24,21,5,deep)
            box("TechnologyServiceStripe",101,side*64,0,17,2,5,orange)
        end
    end

    do
            for _,side in ipairs({-1,1}) do
            local y=side*50
            box("ShipyardMount",137,side*29,0,14,57,15,metal)
            cyl("HangarHousing",174,y,0,91,55,49,metal)
            cyl("HangarFrontCollar",133,y,0,10,57,51,light)
            cyl("HangarThroatRim",222,y,0,8,58,52,white)
            cyl("HangarInset",227,y,0,2,47,41,deep)
            for _,x in ipairs({156,187}) do cyl("HangarRib",x,y,0,4,57,51,light) end
            for _,x in ipairs({155,179,201}) do box("HangarRadiator",x,y,26,15,31,3,deep) end
            box("HangarMark",220,y+side*24,9,8,3,12,orange)
        end
    end
    -- Retain the playable origin and its open axial berth. Explicit foundation
    -- pads are the ONLY surfaces that permit contact docking (same port ID).
    -- The lower station is physically tied to both berth walls.
    local function berth(n,x,y,z,w,h,d,col,dock) add(n,C(x,y,z),V(w,h,d),col,"metal",nil,dock) end
    berth("BerthApron",0,-9,4,91,5,111,"frame",true)
    for _,side in ipairs({-1,1}) do
        berth("BerthWall",side*48,9,5,7,41,108,"silver",true)
        berth("BerthLift",side*48,-92,28,12,169,20,"steel")
        berth("BerthGlass",side*44.3,15,3,.8,6,89,"blue",true)
        berth("BerthGuide",side*29,-6.25,4,2,.5,90,"light",true)
        for _,z in ipairs({-31,1,33}) do berth("BerthRib",side*48,14,z,11,44,5,"steel",true) end
    end
    berth("BerthTransferDeck",0,-173,28,108,14,24,"ice")
end
return G


