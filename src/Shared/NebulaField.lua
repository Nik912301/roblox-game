-- Visual geography only. Coordinates are final local-system metres, never
-- scaled again. No dependency on Atlas or on server/mission/combat state.
local V,C=Vector3.new,Color3.fromRGB
local N={enabled=true,
    nacre={
        {id="blueVeil",center=V(1800,2400,-7100),radius=1800,inner=690,color=C(50,96,157),accent=C(110,183,213),density=.42,style="arc"},
        {id="goldDust",center=V(5000,1800,10000),radius=1950,inner=740,color=C(142,112,64),accent=C(226,187,115),density=.34,style="fan"},
    },
    thalas={
        {id="jadeMist",center=V(1500,2100,-3900),radius=1600,inner=610,color=C(39,112,101),accent=C(104,190,154),density=.40,style="ribbon"},
    },
    rune={
        {id="violetWake",center=V(1500,2600,-2500),radius=1700,inner=650,color=C(85,67,140),accent=C(164,132,215),density=.43,style="arc"},
    },
    outlands={
        {id="silverCurrent",center=V(5000,1800,-2300),radius=1600,inner=610,color=C(63,103,127),accent=C(158,194,214),density=.34,style="ribbon"},
    },
    cinderReach={
        {id="ashPearl",center=V(-8500,1900,4000),radius=2250,inner=850,color=C(107,83,115),accent=C(207,163,151),density=.45,style="fan"},
    },
}
return N
