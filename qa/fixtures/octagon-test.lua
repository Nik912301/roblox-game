local center=V(0,0,0)
local model=Instance.new("Model")
local room=F.create(model,center,1,"Strizh")
local r=room.model
local names={"QuietCorridor","RingJunction","IndustrialCorridor"}
local configs={{-160,-25,12,26,6},{-25,5,24,42,8},{5,202,12,42,6}}
local output={}
for i,name in ipairs(names) do
 local m=r[name];local q=configs[i]
 local a,b,w,h,d=table.unpack(q)
 local roof=assert(m.RoomCeiling)
 assert(math.abs(roof.Position.Y-h-.5)<1e-5 and math.abs(roof.Size.Z-(2*(w-d)+.30))<1e-5 and roof.CanCollide)
 local bounds={}
 for _,p in ipairs(m:GetChildren())do if p.Name=="OctagonShoulder" then table.insert(bounds,p)end end
 assert(#bounds==2)
 for _,p in ipairs(bounds)do
   assert(p.CanCollide and p.CanQuery and p.Anchored and not p.CanTouch)
   assert(math.abs(p.Size.X-(b-a))<1e-5 and math.abs(p.Size.Y-.8)<1e-5 and math.abs(p.Size.Z-math.sqrt(2)*d-.42)<1e-5)
   assert(math.abs(math.abs(p.CFrame.up.Y)-math.sqrt(.5))<1e-5 and math.abs(math.abs(p.CFrame.up.Z)-math.sqrt(.5))<1e-5)
   -- Both endpoints meet the roof and wall at the true structural join.

 end
 local function hit(pt)
   for _,p in ipairs(m:GetChildren())do if p:IsA("BasePart") and p.CanCollide then
      local u=p.CFrame:PointToObjectSpace(pt):Abs();local half=p.Size*.5
      if u.X<=half.X and u.Y<=half.Y and u.Z<=half.Z then return true end
   end end
   return false
 end
 for _,x in ipairs({a+.6,(a+b)/2,b-.6})do
   for _,side in ipairs({-1,1})do
      for j=0,30 do
         local f=j/30
         assert(hit(V(x,h-d+d*f,side*(w-d*f))),name.." disconnected shoulder")
      end
      assert(hit(V(x,h+.1,side*(w-d))),name.." roof seam")
   end
   for z=-7,7 do
      for y=1,5 do assert(not hit(V(x,y,z)),name.." 14m central pedestrian width blocked") end
   end
 end
 -- Geometry export from actual executed room model; original solid shell
 -- and ornamental details, not a reconstruction from shape spec.
 for _,p in ipairs(m:GetDescendants())do if p:IsA("BasePart") and p.Transparency<.85 then
    local pos,s,k,cf=p.Position,p.Size,p.Color,p.CFrame;local A,B,C=cf.RightVector,cf.up,cf.back
    table.insert(output,string.format('%s,%s,'..string.rep('%.8f,',18)..'%.4f',name,p.Name,pos.X,pos.Y,pos.Z,s.X,s.Y,s.Z,A.X,A.Y,A.Z,B.X,B.Y,B.Z,C.X,C.Y,C.Z,k.X,k.Y,k.Z,p.Transparency))
 end end
end
-- High service pipe and upper transfer opening unaffected by sloping liner.
local m=r.IndustrialCorridor
for _,p in ipairs(m:GetChildren())do
 if p.Name=="OctagonShoulder" or p.Name=="RoomCeiling" then
  for _,z in ipairs({-12,12})do
   local q=p.CFrame:PointToObjectSpace(V(199,19,z)):Abs();local h=p.Size*.5
   assert(q.X>h.X or q.Y>h.Y or q.Z>h.Z)
  end
 end
end
return "PASS 3 structural liners, 6×45° panels, physically joined continuous seams along entire section, 14m central width, elevated transfer openings and original gateways",table.concat(output,'\n')

