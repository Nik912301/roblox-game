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
                -- Ambusher: paired raised, faceted cowls, distinct from the
                -- Interceptor's flat wing. Retain the existing lateral projection.
                local slope=.27
                local projected=math.cos(.55)*4.5+math.sin(.55)*2.5
                local width=(projected-math.sin(.55)*2.5-math.cos(.55)*math.sin(slope)*1.0)/(math.cos(.55)*math.cos(slope))
                panel(m,at(wing*.84,.62,-.35)*R(0,-s*.55,-s*slope),V(width,1.0,2.5),rgb(104,120,139),Enum.Material.DiamondPlate,"fin")
                panel(m,at(wing*.96,.21,-2),V(.3,.08,.8),glow,neon)
            end
        end
        local gun=math.min(4,l.gun or 0)
        if gun>0 then
            -- Purchased fictional emitter levels used to differ only in the
            -- thin lit face's depth. Scale its existing matte collar and face
            -- visibly within the wider fixed side hull; no new parts or glow.
            local collarW,collarH=.75,.74
            local faceW,faceH=.8,.8
            if not e then
                collarW,collarH=.68+.11*gun,.66+.09*gun
                faceW,faceH=.62+.10*gun,.62+.08*gun
            end
            panel(m,at(2.35,-.18,-5.7),V(collarW,collarH,1.45),silver)
            panel(m,at(2.35,-.18,-6.47),V(faceW,faceH,.08*gun),glow,neon)
        end
        local hp=math.min(4,l.hp or 0)
        -- The three light frames have no add-on plates at level zero. The
        -- freighter and heavy cruiser have a separately identifiable base shell.
        local plate=e and 0 or (id>=4 and 1 or 0)
        if hp>0 or plate>0 then
            -- Factory heavy shell is shorter than the first add-on plate.
            -- It keeps visible armor on bare freighters/cruisers without
            -- making level 0 and the purchased level 1 visually identical.
            local stock=hp==0
            panel(m,at(3.13,.14,0),V(stock and .39 or .3+hp*.09,1.65,stock and 3.8 or 5+hp*.6),
                stock and rgb(106,126,143) or silver,Enum.Material.DiamondPlate)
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
    if e==5 then
        -- The elite is a fictional six-segment hollow halo around the ordinary
        -- hull, not a larger collision body. All 14 adornments are inert.
        local phaseIce=rgb(119,193,241)
        for i=0,5 do
            local cf=C(0,0,-.55)*R(0,0,i*math.pi/3)*C(0,7.7,0)
            local shell=panel(m,cf,V(6.25,.78,2.05),ink,Enum.Material.Metal)
            shell.Name="EliteHalo"
            local signal=panel(m,cf*C(0,.42,0),V(5.3,.16,1.52),phaseIce,neon)
            signal.Name="BossPhase"
            signal.Transparency=.14
        end
        for _,side in ipairs({-1,1}) do
            local facet=panel(m,C(side*5.7,1.55,-.4)*R(0,.2*side,.5*side),V(1.7,2.8,3.8),silver,nil,"fin")
            facet.Name="EliteHalo"
        end
    end
    local shield=math.min(4,l.shield or 0)
    if shield>0 then
        local axis=C(0,1.84,3.14)*R(0,0,math.pi/2)
        panel(m,axis,V(.55,2.5,2.5),ink,nil,"disc")
        panel(m,axis*C(.31,0,0),V(.12,1+shield*.31,1+shield*.31),glow,neon,"disc")
        panel(m,axis*C(.4,0,0),V(.12,.75,.75),silver,nil,"disc")
    end
    -- Tier 2 fittings are visible on local and remote ships using the same
    -- existing fit key. No physical bounds or gameplay values change here.
    if not e and l.rare then
        local function rare(cf,size,color,material,shape)
            local p=panel(m,cf,size,color,material,shape)
            p.Name="RareEquipment"
            return p
        end
        if id==3 then
            -- Upgraded scanner: twin sensor dishes with distinct mast and rings.
            local hue=rgb(195,153,248)
            rare(C(0,2.4,-3.3),V(.22,1.35,.22),silver)
            for _,side in ipairs({-1,1}) do
                local cf=C(side*.72,2.82,-3.32)*R(0,math.pi/2,side*.33)
                rare(cf,V(.19,1.02,1.02),silver,nil,"disc")
                rare(cf*C(.11,0,0),V(.06,.68,.68),hue,neon,"disc")
            end
        elseif id==4 then
            -- Expanded cargo bay: separate braced containers outside the doors.
            for _,side in ipairs({-1,1}) do
                local cf=C(side*5.7,-.15,1.15)
                rare(cf,V(1.05,1.78,3.8),amber,Enum.Material.CorrodedMetal)
                rare(cf*C(0,.82,0),V(1.12,.14,4.0),silver)
                rare(cf*C(side*.54,.28,0),V(.06,.18,2.65),ice,neon)
            end
        elseif id==5 then
            -- Reinforced shielded plating: dark layered shoulder armor.
            for _,side in ipairs({-1,1}) do
                local cf=C(side*4.68,1.7,-.6)*R(0,0,side*.15)
                rare(cf,V(2.15,.42,3.7),silver,Enum.Material.DiamondPlate)
                rare(cf*C(0,.27,0),V(1.68,.22,2.7),ink,Enum.Material.Metal)
                rare(cf*C(side*.54,.41,0),V(.15,.08,2.36),amber,neon)
            end
        end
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
local authoredLivery={Courier=true,Relay=true,Garden=true,Harbor=true,Prism=true,Parallax=true,Lantern=true,Waymark=true,Basalt=true,Glacier=true,FrostFan=true,Strata=true,Caravan=true,Arbor=true,Exchange=true,Folio=true,Tide=true,Ochre=true}
function D.civil(m,name,scale,faction,role)
    local best,area=nil,0
    local style=factionStyle[faction]
    local accent=style and style.color or (warm[name] and amber or ice)
    for _,p in ipairs(m:GetChildren()) do
        if style and p.Material==neon then
            p.Color=p.Color:Lerp(accent,authoredLivery[name] and .28 or .72)
        elseif p.Material~=neon then
            if natural[name] then
                if not authoredLivery[name] then p.Material=natural[name] end
            else
                local sz=p.Size
                local dark=p.Color.R<.38
                if authoredLivery[name] then
                    if style then p.Color=p.Color:Lerp(accent,.07) end
                else
                    p.Material=dark and Enum.Material.Metal or Enum.Material.SmoothPlastic
                    p.Color=p.Color:Lerp(accent,dark and .06 or .1)
                end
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
        local stripe=panel(m,cf*C(i*a.X*.26,0,-.07*scale),V(a.X*.21,h*.45,.055*scale),i==0 and silver or accent,neon)
        -- Scene may reuse these existing, inert service indicators without
        -- touching the separate faction sign or adding geometry.
        if name=="Relay" then stripe.Name="RelayServiceStrip_"..i end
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
-- Three abandoned relay fragments along the archive trail. Each reuses the
-- existing non-colliding panel primitive; their extent stays below 25 m.
function D.archiveMarker(parent,cf,key)
    local model=Instance.new("Model")
    model.Name="ResearchRelic_"..key
    local violet,mint=rgb(191,152,246),rgb(101,221,183)
    if key=="archiveLoom" then
        -- An old navigation buffer: disconnected bus rails and a dim core.
        panel(model,cf,V(8,6,9),ink,Enum.Material.CorrodedMetal)
        panel(model,cf*C(0,0,-4.6),V(5,.8,.2),ice,neon).Transparency=.22
        for _,side in ipairs({-1,1}) do
            local rail=cf*C(side*7.4,0,0)*R(0,0,side*.42)
            panel(model,rail,V(2.8,14,7),silver,Enum.Material.Metal)
            panel(model,rail*C(0,0,-3.6),V(.45,11,.2),ice,neon).Transparency=.22
        end
        panel(model,cf*C(3.2,5.6,2.2)*R(.18,.46,.38),V(1.4,5.8,2.6),silver,Enum.Material.CorrodedMetal)
    elseif key=="archiveGarden" then
        -- Retired greenhouse relay: asymmetric folding panels and central mast.
        panel(model,cf,V(7,7,7),ink,Enum.Material.Metal)
        panel(model,cf*C(0,4.4,0),V(.85,3.6,.85),silver)
        panel(model,cf*C(0,6.6,0)*R(.4,.1,.76),V(2.7,2.7,2.7),mint,neon).Transparency=.24
        for _,side in ipairs({-1,1}) do
            local wing=cf*C(side*8.2,0,side*1.1)*R(.1,side*.46,side*.12)
            panel(model,wing,V(12,.65,6.7),ink,Enum.Material.Metal)
            for j=-1,1 do
                panel(model,wing*C(j*3.4,.4,0),V(2.55,.14,5.8),mint,Enum.Material.Glass).Transparency=.28
            end
        end
    elseif key=="archiveEcho" then
        -- Three floating mirror shards form a silent violet signal cradle.
        local core=panel(model,cf*R(.31,.8,.45),V(5.5,9,5.5),violet,neon,"fin")
        core.Transparency=.38
        for i=0,2 do
            local arc=cf*R(0,2*math.pi*i/3,0)*C(0,-2+i*2,11)*R(.4,.2,.3)
            panel(model,arc,V(3.5,15,7),silver,Enum.Material.Glass,"fin").Transparency=.35
            panel(model,arc*C(0,0,-3.8),V(.8,8,.35),violet,neon).Transparency=.35
        end
    else
        model:Destroy()
        return
    end
    model.WorldPivot=cf
    model.Parent=parent
    return model
end
-- An open visualization of an existing survey position, never a physical
-- object or additional discovery. No label, ray, collider or interactive part.
function D.neutralObservation(parent,cf,key)
    if key~="neutralRidge" and key~="neutralShards" then return nil end
    local m=Instance.new("Model");m.Name="SurveyView_"..key
    if key=="neutralRidge" then
        -- A three-sided viewing fan echoes the mineral strata. Open centre
        -- leaves the entire approach readable, even when flown through.
        for i=0,2 do
            local axis=cf*R(0,0,i*math.pi*2/3)*C(0,28,0)
            panel(m,axis,V(10,16,5),rgb(113,169,180),Enum.Material.Glass,"fin").Transparency=.55
            panel(m,axis*C(0,0,-2.6),V(1.6,10,.5),ice,neon).Transparency=.58
        end
    else
        -- Two asymmetric salvage-style observation brackets distinguish
        -- the old caravan survey from mineral sampling; the middle is empty.
        for _,side in ipairs({-1,1}) do
            local axis=cf*C(side*26,0,0)
            panel(m,axis,V(2.5,24,4),silver,Enum.Material.Glass).Transparency=.55
            for _,endSign in ipairs({-1,1}) do
                panel(m,axis*C(-side*5,endSign*10.8,0),V(13,2.5,4),silver,Enum.Material.Glass).Transparency=.55
            end
            panel(m,axis*C(0,side*4,-2.1),V(1.5,8,.35),ice,neon).Transparency=.58
        end
    end
    m.WorldPivot=cf;m.Parent=parent
    return m
end
-- Exterior hub annexes share their exact opaque boxes with the server.
-- These are regional public architecture, never private plots or dock IDs.
local hubColors={
    nacre={body=rgb(86,109,137),frame=rgb(47,64,86),plate=rgb(147,170,191),accent=rgb(131,207,219)},
    thalas={body=rgb(101,123,112),frame=rgb(49,77,73),plate=rgb(153,139,112),accent=rgb(205,179,128)},
    rune={body=rgb(99,95,124),frame=rgb(58,54,78),plate=rgb(146,143,169),accent=rgb(177,160,214)},
    outlands={body=rgb(98,118,132),frame=rgb(43,62,81),plate=rgb(155,166,174),accent=rgb(111,227,209)},
}
-- Public R2 finish pass. Decorative skins are shallow, noninteractive and
-- constrained to existing structural rows. No new routes, collision zones,
-- ownership, traffic, lights or texture assets.
local function r2Finish(m,row)
    local role,cf,s=row.role,row.cf,row.size
    local seam=rgb(72,91,105);local frame=rgb(121,142,155)
    local panelGrey=rgb(221,226,228);local amber=rgb(199,141,81);local window=rgb(34,81,106)
    local glassEdge=rgb(117,160,174);local solarTrace=rgb(92,126,150)
    local function skin(name,q,size,col,shape,mat)
        local part=panel(m,q,size,col,mat or Enum.Material.Metal,shape)
        part.Name="Finish_"..name
        return part
    end
    -- Circular collars stay on the original pressure-vessel cross-section.
    local function collar(x,width,col)
        skin("Flange",cf*C(x,0,0),V(width,s.Y+.14,s.Z+.14),col,"disc")
    end
    -- Narrow glazing/plates on the tangential face of an elliptical shell.
    -- The edge overhang is bounded by the 4-stud strip width; do not make
    -- a new, misleading rectangular obstacle out of a round chamber.
    local function arc(name,x,t,w,wide,col,mat)
        local a,b=s.Y*.5,s.Z*.5
        local y,z=a*math.cos(t),b*math.sin(t)
        local normal=math.atan2(z/(b*b),y/(a*a))
        skin(name,cf*C(x,y,z)*R(normal,0,0),V(w,.16,math.min(wide,4)),col,nil,mat)
    end
    local cylinder=role=="TransferHub" or role=="ForwardSpine" or role=="ServiceSpine" or role=="IndustrialSpine"
        or role=="CommandBridge" or role=="Habitat" or role=="TechnologyHousing" or role=="HangarHousing"
    if cylinder then
        local length=s.X
        for _,u in ipairs({-.37,.37}) do collar(length*u,3.8,seam) end
        if role=="CommandBridge" then collar(-length*.13,5.5,glassEdge) end
        if role=="HangarHousing" then collar(length*.20,6.8,amber) end
        if role=="IndustrialSpine" then collar(-length*.15,6.4,panelGrey) end
        if role=="CommandBridge" or role=="Habitat" then
            -- Habitation modules repeat glazing at a recognizable common
            -- scale. The broad bridge band remains the distinctive feature.
            for i=0,5 do
                local t=i*math.pi/3
                for _,u in ipairs({-.23,0,.23}) do
                    arc("Viewport",length*u,t,6.2,3.8,window,Enum.Material.Glass)
                    arc("ViewportLintel",length*u+3.45,t,.5,3.8,glassEdge)
                end
            end
        elseif role=="HangarHousing" or role=="TechnologyHousing" then
            for i=0,3 do
                local t=i*math.pi/2
                arc("AccessRail",0,t,length*.40,3.8,frame)
                arc("ServiceStripe",-length*.25,t,8,3.2,amber)
            end
        else
            for i=0,3 do
                local t=i*math.pi/2+math.pi/4
                arc("LongitudinalPanel",0,t,length*.57,3.8,frame)
            end
        end
    elseif role=="SolarCell" then
        -- Photovoltaic cell field has perpendicular busbars and fine gaps.
        -- Existing blue arrays retain their broad silhouette and thin edges.
        for _,side in ipairs({-1,1}) do
            local z=side*(s.Z*.5+.035)
            for _,u in ipairs({-.25,.25}) do
                skin("SolarBus",cf*C(s.X*u,0,z),V(.42,s.Y*.91,.06),solarTrace)
            end
            for _,v in ipairs({0}) do
                skin("SolarJoint",cf*C(0,s.Y*v,z+side*.07),V(s.X*.90,.36,.06),seam)
            end
        end
    elseif role=="HangarRadiator" or role=="TechnologyVent" then
        -- Parallel radiator channels on the existing dark exchanger faces,
        -- rather than random functionless extrusions.
        for i=-2,2 do
            skin("HeatExchange",cf*C(i*s.X*.16,0,s.Z*.5+.035),V(s.X*.08,s.Y*.84,.06),frame)
        end
    elseif role=="HangarInset" or role=="StandardDockInset" then
        -- The inset is a door, not a hollow navigable hangar. Give the
        -- closed plate latching/segment lines and modest amber markings.
        local x=s.X*.5+.035
        for _,u in ipairs({-.32,0,.32}) do
            skin("DoorSeam",cf*C(x,s.Y*u,0),V(.06,.9,s.Z*.66),frame)
        end
        for _,u in ipairs({-.31,.31}) do
            skin("DoorLatch",cf*C(x+.07,s.Y*u,0),V(.06,3,s.Z*.13),amber)
        end
    elseif role=="RingShell" then
        local x=s.X*.5+.035
        local z=s.Z*.5-.8
        for _,side in ipairs({-1,1}) do
            skin("RingSection",cf*C(side*x,0,0),V(.06,s.Y*.66,s.Z*.78),panelGrey)

        end
    elseif role=="BerthWall" then
        -- Inward-facing wall markings replace empty broad surfaces without
        -- occupying the player's path or introducing fictitious terminals.
        local inner=row.center.X>0 and -1 or 1
        local x=inner*(s.X*.5+.035)
        for i=-2,2 do
            local z=i*s.Z*.17
            skin("BerthBulkhead",cf*C(x,-s.Y*.26,z),V(.06,s.Y*.28,s.Z*.135),frame)
            skin("BerthPanelSeam",cf*C(x,-s.Y*.08,z),V(.06,.7,s.Z*.135),seam)
        end
    elseif role=="BerthLift" then
        for i=-2,2 do
            skin("LiftSection",cf*C(0,i*s.Y*.17,-s.Z*.5-.035),V(s.X*.78,1.4,.06),frame)
        end
        skin("LiftUtilityRail",cf*C(0,0,-s.Z*.5-.105),V(1.6,s.Y*.89,.06),seam)
    elseif role=="BerthApron" then
        -- Paint guide marks on the actual berth, avoid clutter at ship level.
        for _,side in ipairs({-1,1}) do
            for i=-2,2 do
                skin("LandingMark",cf*C(side*s.X*.34,s.Y*.5+.035,i*s.Z*.16),V(4,.06,2.4),amber)
            end
        end
    end
end
function D.portHub(parent,system,rows)
    local look=hubColors[system]
    if not look or type(rows)~="table" then return nil end
    local m=Instance.new("Model");m.Name="PortExterior_"..system
    if system=="outlands" then
        local paint={ice=rgb(194,209,215),silver=rgb(163,187,198),steel=rgb(110,135,150),frame=rgb(50,67,81),
            copper=rgb(196,133,77),blue=rgb(37,94,129),solarA=rgb(48,88,135),solarB=rgb(61,104,151),light=rgb(90,203,213)}
        for _,row in ipairs(rows) do
            local piece=panel(m,row.cf,row.size,paint[row.paint],row.paint=="light" and neon or Enum.Material.Metal,row.shape)
            piece.Name=row.role
            r2Finish(m,row)
        end
        m.WorldPivot=C(0,0,0);m.Parent=parent;return m
    end
    for _,row in ipairs(rows) do
        local role=row.role
        local frame=role=="truss" or role=="tie" or role=="neck" or role=="spine"
        local color=frame and look.frame or (role=="deck" or role=="dock") and look.plate or look.body
        local material=frame and Enum.Material.DiamondPlate or Enum.Material.Metal
        local cf=C(row.center)
        local shell=panel(m,cf,row.size,color,material)
        shell.Name=row.id
        -- Painted structural bands lie along the major annex faces. There
        -- are no giant glows, billboards, emitters, invisible extra masses or
        -- fictitious traffic. Detail extends at most .08m from a matched box.
        if role=="dock" or role=="pod" or role=="sensor" or role=="deck" then
            for _,side in ipairs({-1,1}) do
                local y=role=="pod" and row.size.Y*.20 or 0
                local strip=panel(m,cf*C(0,y,side*(row.size.Z*.5+.04)),V(row.size.X*.78,math.min(3.2,row.size.Y*.18),.08),look.accent,Enum.Material.Metal)
                strip.Name="HubPaint"
            end
        end
    end
    m.WorldPivot=C(0,0,0);m.Parent=parent
    return m
end
-- A pirate base is a compact, unmistakable silhouette, sized to its
-- server sphere (server movement, not these local parts, handles collisions).
function D.pirateBase(parent,cf,name,risk)
    local model=Instance.new("Model")
    model.Name=name or "PirateOutpost"
    local fort=risk==4
    local rust,alarm=rgb(103,64,52),rgb(218,90,68)
    -- A compact sloping hideout (P3), versus a squared defensive fort (P4).
    -- The core, all mounting frames and their existing box extents stay fixed.
    panel(model,cf,V(70,52,80),ink,Enum.Material.Metal)
    panel(model,cf*C(0,0,-34),V(49,36,22),rust,Enum.Material.DiamondPlate)
    panel(model,cf*C(0,0,-46),V(37,13,2),alarm,neon).Transparency=.23
    panel(model,cf*C(0,24,0),V(56,16,67),fort and rgb(106,91,93) or rust,Enum.Material.CorrodedMetal,fort and "block" or "fin")
    for i=0,3 do
        local q=cf*R(0,i*math.pi/2,0)
        panel(model,q*C(45,0,0),V(24,16,28),rust,Enum.Material.DiamondPlate,fort and "block" or "fin")
        panel(model,q*C(57,0,0),V(4,11,12),alarm,neon).Transparency=.18
        panel(model,q*C(35,25,0),V(15,9,29),fort and rgb(153,154,158) or rgb(118,123,128),Enum.Material.CorrodedMetal,fort and "fin" or "block")
    end
    for _,sign in ipairs({-1,1}) do
        -- A P4 fort uses heavier existing mast housings, within the original
        -- station envelope. Their centres, height and cap mount stay unchanged.
        panel(model,cf*C(sign*17,39,7),V(fort and 12 or 5,23,fort and 9 or 5),fort and silver or rgb(115,124,134),Enum.Material.Metal)
        panel(model,cf*C(sign*17,52,7),V(7,4,7),alarm,neon).Transparency=.20
        panel(model,cf*C(sign*45,-18,0),V(21,8,36),rust,nil,"fin")
    end
    D.factionMark(model,cf*C(0,17,-50),"ash",16,"База")
    model.WorldPivot=cf
    model.Parent=parent
    return model
end
-- Preview/local geometry only. The disabled settlement chart registers no
-- new sectors, and callers must pair these district silhouettes with the
-- authoritative 90m station obstacle before showing them during flight.
local districtHue={logistics=rgb(255,185,91),research=rgb(143,216,231),engineering=rgb(159,222,160)}
function D.settlementDistrict(parent,cf,key)
    local hue=districtHue[key]
    if not hue then return nil end
    local model=Instance.new("Model")
    model.Name="SettlementDistrict_"..key
    local steel=rgb(96,119,141)
    panel(model,cf,V(70,24,46),ink,Enum.Material.Metal)
    for _,side in ipairs({-1,1}) do
        panel(model,cf*C(side*33,8,0)*R(0,0,side*.26),V(16,23,43),silver,Enum.Material.DiamondPlate,"fin")
        panel(model,cf*C(side*34,17,-20),V(10,2,12),hue,neon).Transparency=.18
    end
    if key=="logistics" then
        -- Broad paired containers and short loading-frame arches.
        for _,side in ipairs({-1,1}) do
            for z=-1,1 do
                local pod=cf*C(side*43,0,z*23)
                panel(model,pod,V(23,20,19),steel,Enum.Material.CorrodedMetal)
                panel(model,pod*C(0,5,-10),V(19,2,.8),hue,neon)
            end
        end
        panel(model,cf*C(0,19,0),V(52,11,11),silver,Enum.Material.Metal)
    elseif key=="research" then
        -- A raised sensor barrel and three sloping observer vanes.
        local face=cf*C(0,31,0)*R(0,0,math.pi/2)
        panel(model,face,V(13,40,40),steel,Enum.Material.Metal,"disc")
        panel(model,face*C(7,0,0),V(3,30,30),hue,neon,"disc").Transparency=.24
        for i=0,2 do
            local wing=cf*R(0,2*math.pi*i/3,0)*C(0,12,40)*R(-.38,0,0)
            panel(model,wing,V(23,4,36),steel,Enum.Material.Glass,"fin").Transparency=.21
            panel(model,wing*C(0,2.1,0),V(18,.7,25),hue,neon).Transparency=.30
        end
    elseif key=="engineering" then
        -- Two identifiable dock gantries, deliberately not turrets or weapons.
        for _,side in ipairs({-1,1}) do
            panel(model,cf*C(side*43,20,0),V(12,48,29),steel,Enum.Material.DiamondPlate)
            panel(model,cf*C(side*30,40,0),V(35,12,29),silver,Enum.Material.Metal,"fin")
            panel(model,cf*C(side*43,28,-15),V(8,21,1),hue,neon).Transparency=.22
        end
        panel(model,cf*C(0,46,0),V(58,8,15),ink,Enum.Material.Metal)
    end
    panel(model,cf*C(0,5,-24),V(28,4,2),hue,neon)
    model.WorldPivot=cf
    model.Parent=parent
    return model
end
function D.settlementStation(parent,cf,tier,key)
    local hue=districtHue[key]
    if not hue or tier~=1 and tier~=2 and tier~=3 then return nil end
    local model=Instance.new("Model")
    model.Name="PersonalStation_"..key.."_"..tier
    -- Local terminal preview: physical plot ownership is never inferred from parts.
    panel(model,cf,V(40,25,48),ink,Enum.Material.Metal)
    for _,side in ipairs({-1,1}) do
        panel(model,cf*C(side*24,3,0),V(9,17,51),silver,Enum.Material.DiamondPlate,"fin")
        panel(model,cf*C(side*24,12,-8),V(2,2,29),hue,neon)
        if tier>=2 then
            panel(model,cf*C(side*37,-2,7),V(23,22,32),rgb(102,122,142),Enum.Material.Metal)
            panel(model,cf*C(side*37,9,-3),V(18,2,9),hue,neon).Transparency=.13
        end
    end
    if tier>=3 then
        panel(model,cf*C(0,21,0),V(34,19,31),silver,Enum.Material.DiamondPlate)
        panel(model,cf*C(0,38,0)*R(0,0,math.pi/2),V(5,31,31),hue,Enum.Material.Metal,"disc")
        panel(model,cf*C(0,42,0)*R(0,0,math.pi/2),V(2,23,23),hue,neon,"disc").Transparency=.22
    end
    panel(model,cf*C(0,3,-25),V(24,5,1.5),hue,neon)
    model.WorldPivot=cf
    model.Parent=parent
    return model
end
-- R2 is the accepted own-station *projection* silhouette. It deliberately
-- occupies only the previously verified 56m visual envelope, not a world plot.
-- Built sections derive from committed settlement tier and explicit receipts.
function D.shipyardR2(parent,cf,tier,key,factory,commissioned)
    local hue=districtHue[key]
    if not hue or tier~=1 and tier~=2 and tier~=3 then return nil end
    local m=Instance.new("Model");m.Name="ShipyardR2_"..key.."_"..tier
    local scale=.21
    local white=rgb(188,202,207);local light=rgb(161,182,193)
    local metal=rgb(103,125,142);local deep=rgb(41,58,74);local blue=rgb(35,81,116)
    local orange=rgb(181,119,69)
    local function box(name,x,y,z,w,h,d,col,material,shape,rotation)
        local p=panel(m,cf*C(x*scale,y*scale,z*scale)*(rotation or R(0,0,0)),V(w,h,d)*scale,col,material or Enum.Material.Metal,shape)
        p.Name=name;return p
    end
    local function cyl(name,x,y,z,len,d1,d2,col)
        return box(name,x,y,z,len,d1,d2,col,Enum.Material.Metal,"disc")
    end
    -- Start with the hub, which is also the stable projection caption anchor.
    cyl("TransferHub",-6,0,0,45,58,54,white)
    cyl("CommandBridge",-202,0,5,40,38,34,white)
    cyl("BridgeNose",-232,0,5,9,23,22,light)
    cyl("ObservationBand",-225,0,5,7,40,36,blue)
    cyl("BridgeCollar",-181,0,4,8,27,25,metal)
    cyl("ForwardSpine",-139,0,0,82,36,32,metal)
    cyl("SpineWaist",-89,0,0,20,27,25,deep)
    cyl("ServiceSpine",-57,0,0,46,43,38,metal)
    for _,x in ipairs({-163,-108,-74,-40}) do cyl("SpineCollar",x,0,0,5,44,40,light) end
    -- Two rounded habitation blocks around the forward command section.
    for _,side in ipairs({-1,1}) do
        cyl("Habitat",-132,side*27,0,76,29,25,white)
        cyl("HabitatFront",-174,side*27,0,10,20,19,light)
        cyl("HabitatAft",-91,side*27,0,12,22,20,light)
        for _,x in ipairs({-151,-119}) do
            cyl("HabitatRib",x,side*27,0,4,31,27,metal)
            box("HabitatWindow",x+8,side*27,12.6,9,5,1.1,blue,Enum.Material.Glass)
        end
        box("HabitatMount",-151,side*16,0,10,31,12,deep)
        box("HabitatMount",-109,side*16,0,9,30,11,metal)
    end
    -- The distinctive articulated ring is a static metal frame, not a gate.
    local radius=65;local tangent=2*radius*math.tan(math.pi/20)
    for i=0,19 do
        local r=R(i*math.pi/10,0,0)
        local pos=r:VectorToWorldSpace(V(0,radius,0))
        box("RingShell",-10,pos.Y,pos.Z,13,8,tangent*1.01,i%5==0 and metal or white,Enum.Material.Metal,nil,r)
    end
    for i=0,7 do
        local r=R(i*math.pi/4,0,0)
        local pos=r:VectorToWorldSpace(V(0,43.5,0))
        box("RingSpoke",-10,pos.Y,pos.Z,4,36,4,light,Enum.Material.Metal,nil,r)
    end
    cyl("IndustrialSpine",55,0,0,78,43,39,white)
    for _,x in ipairs({34,64,86}) do box("CargoServicePanel",x,0,21,17,17,4,metal) end
    -- Open rear truss, capped standard dock and twin solar farms.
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
                box("SolarCell",x,side*(87+i*20),0,23,18.5,2.2,i%2==0 and rgb(42,72,109) or rgb(51,87,126),Enum.Material.Glass)
            end
        end
    end
    cyl("StandardDock",209,0,0,40,38,35,light)
    cyl("StandardDockRim",228,0,0,5,40,37,orange)
    cyl("StandardDockInset",231,0,0,1.7,30,27,deep)
    if tier>=2 then
        -- Receipt L2 is the technological compartment, not an active factory.
        for _,side in ipairs({-1,1}) do
            box("TechnologyMount",72,side*27,0,14,52,15,deep)
            cyl("TechnologyHousing",91,side*44,0,62,40,35,white)
            for _,x in ipairs({70,110}) do cyl("TechnologyCollar",x,side*44,0,5,43,38,metal) end
            box("TechnologyVent",89,side*44,17.8,24,21,5,deep)
            box("TechnologyServiceStripe",101,side*64,0,17,2,5,orange)
        end
    end
    local lamps={}
    if tier>=3 then
        -- Receipt L3 is the shipyard shell, not a claimed fleet or parked ship.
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
            local lamp=box("CommissionStatus",102,y,19,10,2,1.1,hue,neon)
            lamp.Transparency=.23;lamps[side<0 and 1 or 2]={part=lamp,original=lamp.Transparency}
        end
    end
    if factory==true then
        -- Only a durable existing tycoon activation shows this actual L1
        -- factory attachment. Pause/pending work never removes its shell.
        box("FactoryMount",53,0,24,30,18,8,metal)
        box("FactoryHopper",45,-4,32,11,12,12,light)
        box("FactorySorter",62,4,31,14,11,14,deep)
        box("FactoryHousingBand",62,4,38.2,11,4,1.2,orange)
    end
    if tier==3 and commissioned==true then
        -- Preserve the distinct durable commissioning variants in R2 scale.
        box("CommissionMount",91,0,26,24,17,8,metal)
        if key=="logistics" then
            for _,side in ipairs({-1,1}) do box("CommissionSorter",91,side*7,33,13,6,9,hue) end
        elseif key=="research" then
            local dome=box("CommissionObservation",91,0,34,18,15,15,blue,Enum.Material.Glass)
            dome.Transparency=.16
        else
            for _,side in ipairs({-1,1}) do box("CommissionGantryPost",91,side*9,34,4,4,17,light) end
            box("CommissionGantryBeam",91,0,41,6,22,4,hue)
        end
    end
    m.WorldPivot=cf;m.Parent=parent
    return m,lamps
end
return D
