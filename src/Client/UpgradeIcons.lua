-- Original compact Perigee pictograms. Simple geometric UI art only; no
-- textures, viewport cameras, gameplay state, actions or remote commands.
local Icons={}
local rgb=Color3.fromRGB
local palette={ice=rgb(102,228,237),amber=rgb(251,179,93),violet=rgb(185,151,240),steel=rgb(135,167,196),white=rgb(221,239,249),dark=rgb(56,83,111)}
local dim={ice=rgb(110,145,157),amber=rgb(152,132,108),violet=rgb(136,128,160),steel=rgb(105,128,150),white=rgb(148,163,177),dark=rgb(62,81,104)}
-- x, y (centre), width, height, rotation, colour; all in a normalized 24-unit square.
-- Hulls use recognizable silhouettes based on Perigee's existing five classes.
local hulls={
    ["1"]={{7,13,9,5,-18,"steel"},{17,13,9,5,18,"steel"},{12,12,5,15,0,"white"},{12,7,3,4,0,"ice"}},
    ["2"]={{7.6,13,11,2.4,-56,"steel"},{16.4,13,11,2.4,56,"steel"},{12,12,3,17,0,"white"},{12,7,2,4,0,"ice"}},
    ["3"]={{5.8,12,5,9,0,"ice"},{18.2,12,5,9,0,"ice"},{12,13,4,14,0,"steel"},{12,6,6,3,0,"white"}},
    ["4"]={{6.7,12.5,6.6,12.5,0,"amber"},{17.3,12.5,6.6,12.5,0,"amber"},{12,12,3.8,16,0,"steel"},{6.7,12.5,5,1.8,0,"dark"},{17.3,12.5,5,1.8,0,"dark"}},
    ["5"]={{6.5,12,6,13,0,"steel"},{17.5,12,6,13,0,"steel"},{12,11,7,16,0,"white"},{12,7,5,3,0,"ice"},{12,18,5,2,0,"dark"}},
}
local module={
    -- An abstract energy cell / two emitted rays, not a real weapon diagram.
    gun={{8,12,7,7,45,"violet"},{15.5,9,6.5,1.7,-18,"ice"},{15.5,15,6.5,1.7,18,"ice"}},
    shield={{12,4.5,12,2,0,"ice"},{5.4,10.2,2,10,-8,"ice"},{18.6,10.2,2,10,8,"ice"},{8.5,17.4,8,2,40,"ice"},{15.5,17.4,8,2,-40,"ice"},{12,11,3.6,6,0,"white"}},
    speed={{7.4,9,7,2.3,43,"ice"},{7.4,15,7,2.3,-43,"ice"},{15.2,9,7,2.3,43,"white"},{15.2,15,7,2.3,-43,"white"}},
    hp={{8,12,9,13,0,"steel"},{15,12,9,13,0,"white"},{12,12,2,12,0,"dark"},{6.2,8,1.6,1.6,0,"amber"},{17.8,16,1.6,1.6,0,"amber"}},
    hold={{12,12,16,13,0,"amber"},{12,6.2,16,1.8,0,"white"},{12,12,2.4,13,0,"steel"},{12,11,16,1.6,0,"dark"}},
}
local special={
    ["3"]={{12,13,4,4,45,"white"},{7.5,8,6,1.8,-42,"violet"},{16.5,8,6,1.8,42,"violet"},{5,15,1.8,7,10,"ice"},{19,15,1.8,7,-10,"ice"}},
    ["4"]={{6.5,12,7,12,0,"amber"},{17.5,12,7,12,0,"amber"},{6.5,11,7,1.8,0,"dark"},{17.5,11,7,1.8,0,"dark"},{12,12,2,14,0,"white"}},
    ["5"]={{12,7.5,15,5,0,"violet"},{12,12,13,4,0,"steel"},{12,16.5,10,5,0,"white"}},
}
local stations={
    ["1"]={{12,12,9,9,0,"white"},{5,12,4,7,0,"steel"},{19,12,4,7,0,"steel"},{12,12,3,3,0,"ice"}},
    ["2"]={{12,12,8,10,0,"white"},{5,12,4,11,0,"steel"},{19,12,4,11,0,"steel"},{5,12,3,3,0,"amber"},{19,12,3,3,0,"amber"},{12,12,2,6,0,"ice"}},
    ["3"]={{12,13,8,10,0,"white"},{5,13,4,11,0,"steel"},{19,13,4,11,0,"steel"},{5,13,3,3,0,"amber"},{19,13,3,3,0,"amber"},{12,5.5,2.5,5,0,"steel"},{12,3.8,8,2.5,0,"ice"}},
}
local projects={survey={{4.5,7.8,1.8,6,0,"ice"},{7.8,4.5,6,1.8,0,"ice"},{19.5,16.2,1.8,6,0,"ice"},{16.2,19.5,6,1.8,0,"ice"},{12,12,5,5,45,"white"}},
    terminal={{12,10,14,10,0,"steel"},{12,10,10,6,0,"dark"},{12,10,6,2,0,"ice"},{12,16.5,2.6,4,0,"white"},{12,19,10,2,0,"steel"}}}
local access={
    lab=special["3"],jade={{12,12,13,13,45,"steel"},{12,12,9,9,45,"ice"}},sail={{8,11,9,2.2,-50,"white"},{16,11,9,2.2,50,"white"},{12,15,2.2,10,0,"ice"}},
    C03={{8,12,7,12,0,"steel"},{16,12,7,12,0,"white"},{8,10,5,1.8,0,"ice"},{16,10,5,1.8,0,"ice"}},
    C10={{12,12,13,13,45,"violet"},{12,12,8,8,45,"dark"},{12,12,4,4,45,"ice"}},
    station=stations["1"],raid={{12,5.5,13,2,0,"amber"},{5.7,10.5,2,9,0,"amber"},{18.3,10.5,2,9,0,"amber"},{12,16,13,2,0,"amber"},{12,10.5,3,3,45,"white"}},
}
local sets={hull=hulls,module=module,special=special,station=stations,project=projects,access=access,reference=access}
local fallback={{12,12,10,10,45,"steel"},{12,12,5,5,45,"white"}}
function Icons.draw(parent,kind,key,size,locked)
    local set=sets[kind]
    local art=set and set[tostring(key)] or fallback
    local colors=locked==true and dim or palette
    local root=Instance.new("Frame")
    root.Name="UpgradeIcon";root.Size=UDim2.fromOffset(size,size);root.BackgroundTransparency=1
    root.BorderSizePixel=0;root.Active=false;root.Selectable=false;root.ClipsDescendants=true
    root.ZIndex=parent.ZIndex+1;root.Parent=parent
    for _,q in ipairs(art) do
        local f=Instance.new("Frame")
        f.AnchorPoint=Vector2.new(.5,.5);f.Position=UDim2.fromScale(q[1]/24,q[2]/24);f.Size=UDim2.fromScale(q[3]/24,q[4]/24)
        f.Rotation=q[5];f.BackgroundColor3=colors[q[6]];f.BorderSizePixel=0;f.Active=false;f.Selectable=false
        f.ZIndex=root.ZIndex+1;f.Parent=root
    end
    return root
end
return Icons
