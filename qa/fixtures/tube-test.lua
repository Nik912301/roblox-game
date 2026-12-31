
local center=V(0,0,0)
local model=Instance.new("Model")
local room=F.create(model,center,1,"Strizh")
local r=room.model
local names={"QuietCorridor","RingJunction","IndustrialCorridor"}
local config={{-160,-25,12,18.4,7},{-25,5,24,20,10},{5,202,12,18.4,7}}
local output={}
for i,name in ipairs(names)do
 local m=r[name];local a,b,w,h,d=table.unpack(config[i])
 local roof=m.RoomCeiling
 assert(roof and roof.CanCollide and math.abs(roof.Position.Y-h-.5)<1e-5)
 local n=0
 for _,p in ipairs(m:GetChildren())do if p.Name=="OctagonShoulder" then
  n+=1;assert(p.CanCollide and p.CanQuery and p.Anchored)
 end end
 assert(n==4)
 local function hit(pt)
  for _,p in ipairs(m:GetChildren())do
   if p:IsA("BasePart") and p.CanCollide then
    local q=p.CFrame:PointToObjectSpace(pt):Abs();local half=p.Size*.5
    if q.X<=half.X and q.Y<=half.Y and q.Z<=half.Z then return true end
   end
  end
  return false
 end
 local kneeZ=w-d*.56;local kneeY=h-.75
 for _,x in ipairs({a+.65,(a+b)/2,b-.65})do
  for _,side in ipairs({-1,1})do
   for _,q in ipairs({{w,15.4,kneeZ,kneeY},{kneeZ,kneeY,w-d,h}})do
    for j=0,30 do
      local f=j/30
      assert(hit(V(x,q[2]+(q[4]-q[2])*f,side*(q[1]+(q[3]-q[1])*f))),name.." disconnected shoulder")
    end
   end
   assert(hit(V(x,h+.1,side*(w-d))),name.." roof seam")
  end
  for z=-7,7 do
    for y=1,5 do assert(not hit(V(x,y,z)),name.." 14 stud central pedestrian width blocked")end
  end
 end
end
-- Export actual emitted base, incl side door framing and visible furniture.
for _,p in ipairs(r:GetDescendants())do if p:IsA("BasePart") and p.Transparency<.85 then
 local fields={p.Name,p.Shape,p.Material}
 for _,u in ipairs({p.Position-center,p.Size,p.CFrame.RightVector,p.CFrame.up,p.CFrame.back,p.Color})do
  for _,n in ipairs({u.X,u.Y,u.Z})do fields[#fields+1]=tostring(n) end
 end
 output[#output+1]=table.concat(fields,"|")
end end
return "PASS new lower physical tube: 3 liners, 12 solid shoulder facets, continuous roof joints, clear 14 stud central span",table.concat(output,"\n")
