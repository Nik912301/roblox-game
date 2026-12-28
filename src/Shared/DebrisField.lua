-- Identical rock positions on the flight server and in every client sector.
local A=require(script.Parent.Atlas)
local C,R,V=CFrame.new,CFrame.Angles,Vector3.new
local rng=Random.new(2707)
local function rand(a,b) return rng:NextNumber(a,b) end
local field={nacre={},rune={},thalas={}}
local function add(id,pos,size)
    table.insert(field[id],{pos=pos,size=size})
end
local b=A.byId.belt.pos
for _=1,55 do
    local x=rand(-970,970)
    local p=b+V(x,rand(-160,160)+x*.19,rand(-220,220)+.0007*x*x)
    if (p-b).Magnitude>180 then add("nacre",p,rand(12,54)) end
end
add("nacre",b,51)
local tilt=C(A.byId.gas.pos)*R(.23,0,-.34)
for i=1,28 do
    add("nacre",(tilt*R(0,i*1.85,0)*C(0,rand(-43,43),rand(1280,1760))).Position,rand(12,46))
end
local archive=C(A.systems.rune.byId.echo.pos)
for i=1,16 do
    add("rune",(archive*R(i*.15,i*2.4,.15)*C(0,0,rand(190,340))).Position,rand(8,28))
end
return field
