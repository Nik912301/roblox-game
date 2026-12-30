local D={}
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local rgb=Color3.fromRGB
local ice,amber,ink,silver=rgb(90,237,255),rgb(255,171,67),rgb(22,39,61),rgb(170,203,222)
local neon=Enum.Material.Neon
local function panel(m,cf,size,col,mat,shape)
    local p=Instance.new(shape=="fin" and "WedgePart" or "Part")
    p.Name="Inlay"
    p.Anchored=true
    p.CanQuery=false
    p.CanTouch=false
    p.CanCollide=false
    p.CastShadow=false
    p.Material=mat or Enum.Material.Metal
    p.Color=col
    p.Size=size
    p.CFrame=cf
    if shape=="disc" then p.Shape=Enum.PartType.Cylinder end
    p.Parent=m
    return p
end
function D.ship(m,id,l,e)
    l=l or {}
    local glow=e and ({rgb(255,104,75),rgb(235,111,255),amber,rgb(201,112,124)})[e] or ice
    glow=glow or amber
    local wing=({6.4,5.6,7.7,6,7.1})[id]
    for _,s in ipairs({-1,1}) do
        local function at(x,y,z) return C(s*x,y,z) end
        local tip=at(wing*1.05,.6,e and -.9 or 3.2)
        panel(m,tip,V(.8,.21,2.4),ink)
        panel(m,tip*C(0,.15,0),V(.33,.1,1.8),glow,neon)
        if e then
            local tall=({1.6,2.8,4,0.8})[e] or 1.6
            panel(m,tip*R(0,0,s*(e==2 and .65 or -.38)),V(.42,tall,3.8),glow,nil,"fin")
            if e==2 then
                -- Raider: paired bulky external bays.
                panel(m,at(wing*.76,-.38,1.3),V(1.6,1.45,3.7),ink,Enum.Material.CorrodedMetal)
                panel(m,at(wing*.76,.4,1.3),V(1.3,.12,3.2),glow,neon)
            elseif e==3 then
                -- Guard: raised protective ribs and twin emitters.
                for j=0,2 do panel(m,at(wing*.62,.82,j*1.35-1.6),V(3.2,.42,.67),silver,Enum.Material.DiamondPlate) end
                panel(m,at(wing*.95,1.06,-.4),V(.7,.19,2.2),glow,neon)
            elseif e==4 then
                -- Ambusher: flat dark wing with muted marker at the tip.
                panel(m,at(wing*.84,.03,-.35)*R(0,-s*.55,0),V(4.5,.24,2.5),ink,nil,"fin")
                panel(m,at(wing*.96,.21,-2),V(.3,.08,.8),glow,neon)
            end
        end
        local gun=math.min(4,l.gun or 0)
        if gun>0 then
            panel(m,at(2.35,-.18,-5.7),V(.75,.74,1.45),silver)
            panel(m,at(2.35,-.18,-6.47),V(.8,.8,.08*gun),glow,neon)
        end
        local hp=math.min(4,l.hp or 0)
        -- The three light frames have no add-on plates at level zero. The
        -- freighter and heavy cruiser have a separately identifiable base shell.
        local plate=e and 0 or (id>=4 and 1 or 0)
        if hp>0 or plate>0 then
            local stage=math.max(hp,plate)
            panel(m,at(3.13,.14,0),V(.3+stage*.09,1.65,5+stage*.6),silver,Enum.Material.DiamondPlate)
        end
        for j=1,math.min(4,l.speed or 0) do
            panel(m,at(2.35,.1,5.61-.36*(j-1))*R(0,math.pi/2,0),V(.16,2.18,2.18),j%2==1 and glow or silver,nil,"disc")
        end
        for j=1,math.min(4,l.hold or 0) do
            panel(m,at(1.05,-1.15,4-j*1.32),V(1.15,.85,1.15),amber,Enum.Material.CorrodedMetal)
        end
    end
    if id==3 and (l.scanner or 0)>0 then
        local pivot=C(0,1.66,-3.3)*R(0,math.pi/2,0)
        panel(m,pivot,V(.56,1.45,1.45),ink,nil,"disc")
        panel(m,pivot*C(.32,0,0),V(.18,1.08,1.08),rgb(184,139,255),neon,"disc")
        for _,sign in ipairs({-1,1}) do
            panel(m,C(sign*.78,1.63,-3.44)*R(0,0,-sign*.42),V(.16,1.38,.68),silver)
        end
    end
    local shield=math.min(4,l.shield or 0)
    if shield>0 then
        local axis=C(0,1.84,3.14)*R(0,0,math.pi/2)
        panel(m,axis,V(.55,2.5,2.5),ink,nil,"disc")
        panel(m,axis*C(.31,0,0),V(.12,1+shield*.31,1+shield*.31),glow,neon,"disc")
        panel(m,axis*C(.4,0,0),V(.12,.75,.75),silver,nil,"disc")
    end
end
-- Local faction livery: art and signage only, no claim of sector ownership.
local factionStyle={
    artel={name="Артель",color=rgb(237,174,86)},
    watch={name="Дозор",color=rgb(92,185,235)},
    spectrum={name="Спектр",color=rgb(179,135,237)},
    ash={name="Пепел",color=rgb(233,104,75)},
}
function D.factionMark(parent,cf,key,size,role)
    local style=factionStyle[key]
    if not style then return end
    local tint=style.color
    local board=panel(parent,cf,V(size,size,.11*size),ink)
    board.Name="FactionMark_"..key
    local face=cf*C(0,0,-.074*size)
    local function stroke(x,y,angle,length,width)
        panel(parent,face*C(x*size,y*size,0)*R(0,0,angle),V(length*size,width*size,.04*size),tint,neon)
    end
    if key=="artel" then
        -- Three stacked beams: trade and engineering.
        for i=-1,1 do stroke(0,.22*i,0,.68,.095) end
    elseif key=="watch" then
        -- A directed chevron over a horizontal watch line.
        stroke(-.17,.12,.65,.43,.09)
        stroke(.17,.12,-.65,.43,.09)
        stroke(0,-.22,0,.56,.09)
    elseif key=="spectrum" then
        -- A diamond and one small solid center (research prism).
        for i=0,3 do
            local angle=i*math.pi/2+math.pi/4
            stroke(.24*math.cos(angle),.24*math.sin(angle),angle+math.pi/2,.34,.075)
        end
        stroke(0,0,math.pi/4,.14,.12)
    else
        -- A broken diagonal instead of flashing warning lights.
        stroke(-.19,-.17,.88,.45,.12)
        stroke(.19,.17,.88,.45,.12)
    end
    local sign=Instance.new("BillboardGui")
    sign.Name="FactionInscription"
    sign.Size=UDim2.fromOffset(168,25)
    sign.StudsOffsetWorldSpace=V(0,size*.9,0)
    sign.MaxDistance=900
    sign.AlwaysOnTop=false
    sign.LightInfluence=0
    sign.Parent=board
    local line=Instance.new("TextLabel")
    line.Size=UDim2.fromScale(1,1)
    line.BackgroundTransparency=.24
    line.BackgroundColor3=ink
    line.BorderSizePixel=0
    line.TextColor3=tint
    line.TextStrokeTransparency=.55
    line.Font=Enum.Font.GothamMedium
    line.TextSize=12
    line.Text=style.name..(role and "  •  "..role or "")
    line.Parent=sign
    return board
end
local natural={Tide=Enum.Material.Ice,Ochre=Enum.Material.Sand,Basalt=Enum.Material.Slate,Glacier=Enum.Material.Glacier,FrostFan=Enum.Material.Ice}
local warm={Exchange=true,Caravan=true,Courier=true,Folio=true,Harbor=true,Lantern=true,Waymark=true}
function D.civil(m,name,scale,faction,role)
    local best,area=nil,0
    local style=factionStyle[faction]
    local accent=style and style.color or (warm[name] and amber or ice)
    for _,p in ipairs(m:GetChildren()) do
        if style and p.Material==neon then
            p.Color=p.Color:Lerp(accent,.72)
        elseif p.Material~=neon then
            if natural[name] then
                p.Material=natural[name]
            else
                local sz=p.Size
                local dark=p.Color.R<.38
                p.Material=dark and Enum.Material.Metal or Enum.Material.SmoothPlastic
                p.Color=p.Color:Lerp(accent,dark and .06 or .1)
                if p:IsA("Part") and p.Shape==Enum.PartType.Block and sz.X*sz.Y>area then
                    best,area=p,sz.X*sz.Y
                end
            end
        end
    end
    if not best then return end
    local a=best.Size
    local cf=best.CFrame*C(0,a.Y*.24,-a.Z*.5)
    local h=math.min(a.Y*.24,scale*.48)
    panel(m,cf,V(a.X*.84,h,.11*scale),ink)
    for i=-1,1 do
        panel(m,cf*C(i*a.X*.26,0,-.07*scale),V(a.X*.21,h*.45,.055*scale),i==0 and silver or accent,neon)
    end
    if style and role then
        local size=math.clamp(math.min(a.X,a.Y)*.48,2.4,22)
        D.factionMark(m,best.CFrame*C(0,0,-a.Z*.5-size*.085),faction,size,role)
    end
end
function D.rock(m,cf,r,i)
    if i%3==0 then
        for j=-1,1 do
            panel(m,cf*C(j*r*.21,r*.47,0)*R(0,0,-j*.31),V(.18*r,(.65-.18*math.abs(j))*r,.26*r),i%2==0 and ice or amber,Enum.Material.Ice,"fin")
        end
    elseif i%3==1 then
        panel(m,cf*R(.25,.36,.52),V(1.38*r,.11*r,1.29*r),rgb(183,125,81),Enum.Material.CorrodedMetal)
    end
end
function D.discovery(space,kind,cf)
    local violet=rgb(177,134,255)
    if kind=="wreck" then
        for i=0,11 do
            if i==3 or i==4 or i==8 then continue end
            local arc=cf*R(0,0,i*math.pi/6)*C(0,58,0)
            panel(space,arc,V(30,8,12),ink,Enum.Material.CorrodedMetal)
            panel(space,arc*C(0,0,-6.2),V(18,2,1),i%4==0 and amber or silver,i%4==0 and neon or Enum.Material.Metal)
        end
        for i=1,8 do
            local shard=cf*R(i*.21,i*.7,i*2.4)*C(0,46+i*3,0)
            panel(space,shard,V(4+i,2,6+i),silver,Enum.Material.Foil,"fin")
        end
    elseif kind=="rift" then
        for i=1,15 do
            local a=i*2.39996
            local shard=cf*C(math.sin(a)*26,(i-8)*9,math.cos(a)*21)*R(.24,a,.3)
            local p=panel(space,shard,V(3,19+7*math.sin(a),6),violet,neon,"fin")
            p.Transparency=.32+.27*math.cos(a)
        end
    else
        for i=1,3 do
            local q=cf*R(0,2.0944*i,0)*C(0,0,93)
            panel(space,q*R(0,0,.785),V(8,8,8),ink)
            for k=1,i do panel(space,q*C((k-(i+1)/2)*2.4,0,4.2),V(1,5,1),violet,neon) end
        end
    end
end
-- A pirate base is a compact, unmistakable silhouette, sized to its
-- server sphere (server movement, not these local parts, handles collisions).
function D.pirateBase(parent,cf,name)
    local model=Instance.new("Model")
    model.Name=name or "PirateOutpost"
    local rust,alarm=rgb(88,44,38),rgb(255,92,68)
    panel(model,cf,V(70,52,80),ink,Enum.Material.Metal)
    panel(model,cf*C(0,0,-34),V(49,36,22),rust,Enum.Material.DiamondPlate)
    panel(model,cf*C(0,0,-46),V(37,13,2),alarm,neon)
    panel(model,cf*C(0,24,0),V(56,16,67),rust,Enum.Material.CorrodedMetal)
    for i=0,3 do
        local q=cf*R(0,i*math.pi/2,0)
        panel(model,q*C(45,0,0),V(24,16,28),rust,Enum.Material.DiamondPlate)
        panel(model,q*C(57,0,0),V(4,11,12),alarm,neon)
        panel(model,q*C(35,25,0),V(15,9,29),silver,Enum.Material.CorrodedMetal)
    end
    for _,sign in ipairs({-1,1}) do
        panel(model,cf*C(sign*17,39,7),V(5,23,5),silver)
        panel(model,cf*C(sign*17,52,7),V(7,4,7),alarm,neon)
        panel(model,cf*C(sign*45,-18,0),V(21,8,36),rust,nil,"fin")
    end
    D.factionMark(model,cf*C(0,17,-50),"ash",16,"База")
    model.WorldPivot=cf
    model.Parent=parent
    return model
end
return D
