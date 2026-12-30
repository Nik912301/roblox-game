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
return G
