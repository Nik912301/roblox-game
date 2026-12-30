-- Local, non-interactive dust volumes. Native smoke textures are already
-- used by the orbital backdrop. No physics, world RNG, or global fog changes.
local D={}
local C,V=CFrame.new,Vector3.new
local rgb=Color3.fromRGB
local white=rgb(255,255,255)
local patterns={
    arc={{-.46,.02,.13,1.25,.78,-28},{-.02,.21,-.23,1.16,.87,12},{.46,.06,.24,1.05,.72,31}},
    ribbon={{-.48,-.11,-.29,1.28,.65,-22},{-.01,.07,-.04,1.25,.76,9},{.45,.17,.28,1.12,.62,29}},
    fan={{-.32,-.18,.25,1.20,.85,-46},{.02,.08,-.24,1.14,.91,4},{.39,.24,.21,1.12,.83,42}},
}
local cache={}
local active,effect,medium
local strength=0
local appliedTint,appliedStrength
local function smooth(x)
    x=math.clamp(x,0,1)
    return x*x*(3-2*x)
end
local function sprite(folder,at,w,h,color,rotation,star,base,radius)
    local anchor=Instance.new("Part")
    anchor.Name=star and "DistantLight" or "DustLayer"
    anchor.Size=V(1,1,1);anchor.CFrame=C(at);anchor.Transparency=1
    anchor.Anchored=true;anchor.CanCollide=false;anchor.CanTouch=false;anchor.CanQuery=false;anchor.CastShadow=false
    anchor.Parent=folder
    local board=Instance.new("BillboardGui")
    board.Size=UDim2.fromScale(w,h);board.AlwaysOnTop=false;board.LightInfluence=0;board.MaxDistance=18000
    board.Parent=anchor
    local image=Instance.new("ImageLabel")
    image.BackgroundTransparency=1;image.Size=UDim2.fromScale(1,1)
    image.Image=star and "rbxasset://textures/sparkle.png" or "rbxasset://textures/particles/smoke_main.dds"
    image.ImageColor3=color;image.ImageTransparency=1;image.Rotation=rotation;image.Parent=board
    return {image=image,at=at,base=base,radius=radius,star=star,alpha=0,last=0}
end
local function build(id,rows)
    local folder=Instance.new("Folder")
    folder.Name="LocalNebula_"..id
    local result={folder=folder,sprites={},volumes={}}
    for i,row in ipairs(rows) do
        if i>2 then break end
        local r=row.radius
        local density=math.clamp(row.density,0,1)
        table.insert(result.volumes,row)
        local pattern=patterns[row.style] or patterns.arc
        for j,s in ipairs(pattern) do
            local at=row.center+V(s[1],s[2],s[3])*r
            local color=row.color:Lerp(row.accent,(j-1)*.39)
            -- Built-in smoke alpha peaks at only 85/255. Use a stronger
            -- sprite multiplier for a readable distant cloud; actual peak
            -- per-layer opacity remains below .25, with near-eye fade.
            local opacity=(.62+.12*density)*(j==2 and .90 or 1)
            local layer=sprite(folder,at,r*s[4],r*s[5],color,s[6],false,opacity,r)
            table.insert(result.sprites,layer)
        end
        -- A distant glint only, fading entirely before it becomes a nearby
        -- object that might be confused with loot or a target marker.
        local star=sprite(folder,row.center+V(.27,.29,-.39)*r,r*.075,r*.075,row.accent,0,true,.26,r)
        table.insert(result.sprites,star)
    end
    return result
end
local function clearMedium()
    if effect and effect.Enabled then effect.Enabled=false end
    strength=0;medium=nil;appliedTint=nil;appliedStrength=nil
end
local function clearActive()
    if active then
        active.folder.Parent=nil
        for _,s in ipairs(active.sprites) do
            if s.last~=0 then s.image.ImageTransparency=1 end
            s.alpha=0;s.last=0
        end
        active=nil
    end
    clearMedium()
end
local function approach(a,b,blend)
    if math.abs(a-b)<.002 then return b end
    return a+(b-a)*blend
end
-- Called with the actual already-smoothed camera position in a space scene.
-- An independent optional effect just softens/tints the rendered world within
-- the cloud; HUD, Lighting.FogStart/FogEnd and all navigation stay unchanged.
function D.update(field,parent,id,eye,dt,light)
    local rows=field.enabled and parent and field[id]
    if not rows or #rows==0 or not eye then clearActive();return end
    local region=cache[id]
    if active~=region or not region then
        clearActive()
        region=region or build(id,rows)
        cache[id]=region;active=region;region.folder.Parent=parent
    elseif active.folder.Parent~=parent then active.folder.Parent=parent end
    local blend=1-math.exp(-math.clamp(dt,0,.2)*5)
    for _,s in ipairs(region.sprites) do
        local distance=(s.at-eye).Magnitude
        local ratio=distance/s.radius
        local near=s.star and smooth((ratio-1.10)/.75) or smooth((ratio-.20)/.90)
        local far=smooth((17500-distance)/3500)
        s.alpha=approach(s.alpha,s.base*near*far,blend)
        local visible=math.floor(s.alpha*1000+.5)/1000
        if visible~=s.last then s.image.ImageTransparency=1-visible;s.last=visible end
    end
    -- Density is smooth across the actual volume, strongest at its core.
    -- Choose a single strongest influence rather than stacking screen effects.
    local amount,best=0,nil
    for _,v in ipairs(region.volumes) do
        local r=(eye-v.center).Magnitude
        local q=smooth((v.radius-r)/math.max(1,v.radius-v.inner))*math.clamp(v.density,0,1)
        if q>amount then amount=q;best=v end
    end
    if best then medium=best end
    strength=approach(strength,amount,blend)
    if strength<.002 and amount==0 then clearMedium();return end
    if not medium then return end
    if not effect then
        effect=Instance.new("ColorCorrectionEffect");effect.Name="LocalNebulaHaze";effect.Enabled=false;effect.Parent=light
    end
    local level=math.floor(strength*1000+.5)/1000
    if level~=appliedStrength or medium~=appliedTint then
        effect.TintColor=white:Lerp(medium.color,level*.10)
        effect.Contrast=-level*.035;effect.Saturation=-level*.04
        appliedStrength=level;appliedTint=medium
    end
    if not effect.Enabled then effect.Enabled=true end
end
return D
