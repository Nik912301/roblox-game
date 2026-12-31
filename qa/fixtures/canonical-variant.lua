local center=V(36000,12000,0)
local counts={}
local exported={}
for id=TEST_ID,TEST_ID do
 local ref=CanonicalModels.ship(nil,id,false,{})
 local parent=Instance.new("Model")
 local f=F.create(parent,center,id,"TestShip")
 local got=f.model.Hangar["ParkedOwnedHull_"..id];assert(got)
 local refParts,gotParts={},{}
 for _,q in ipairs(ref:GetChildren())do if q:IsA("BasePart") then table.insert(refParts,q)end end
 for _,q in ipairs(got:GetDescendants())do
   assert(not(q:IsA("Trail") or q:IsA("BillboardGui") or q:IsA("ParticleEmitter") or q:IsA("Attachment")))
   if q:IsA("BasePart") then table.insert(gotParts,q)end
 end
 assert(#refParts==#gotParts)
 local minY=math.huge;local blockers=0;local shift=gotParts[1].Position-refParts[1].Position*3.5
 for i,q in ipairs(gotParts)do
   local src=refParts[i]
   assert((q.Size-src.Size*3.5).Magnitude<1e-5 and (q.Position-src.Position*3.5-shift).Magnitude<1e-5 and q.Shape==src.Shape and q.ClassName==src.ClassName and (q.Color-src.Color).Magnitude<1e-6 and q.Material==src.Material)
   if q.CanCollide then blockers+=1;assert(q.CanQuery) else assert(not q.CanQuery)end
   local h=q.Size*.5;local cf=q.CFrame
   local d=cf.RightVector:Abs()*h.X+cf.up:Abs()*h.Y+cf.back:Abs()*h.Z
   local ctr=q.Position-center
   minY=math.min(minY,ctr.Y-d.Y)
   assert(math.abs(ctr.X-84)+d.X<=37-.5 and math.abs(ctr.Z-59)+d.Z<=35-.5)
   for _,view in ipairs(snapshotViews(center)) do
      local delta=view.target-view.eye
      local a=q.CFrame:PointToObjectSpace(view.eye)
      local b=q.CFrame:PointToObjectSpace(view.target-delta.Unit*4)
      local extent=q.Size*.5+V(.2,.2,.2)
      local lo,hi=0,1
      for _,axis in ipairs({"X","Y","Z"}) do
       local d=b[axis]-a[axis]
       if math.abs(d)<1e-8 then if math.abs(a[axis])>=extent[axis] then lo,hi=1,0;break end
       else
        local t0=(-extent[axis]-a[axis])/d;local t1=(extent[axis]-a[axis])/d
        lo=math.max(lo,math.min(t0,t1));hi=math.min(hi,math.max(t0,t1))
        if lo>hi then break end
       end
      end
      assert(lo>hi,"ship "..id.." blocks camera "..view.id)
   end
 end
 assert(math.abs(minY-.65)<1e-5 and blockers>=1)
 local hangar=f.model.Hangar
 local pads,hulls=0,0
 for _,p in ipairs(hangar:GetChildren())do
   if p.Name=="HangarPad" then pads+=1 end
   if p.Name:match("^ParkedOwnedHull_") then hulls+=1 end
 end
 assert(pads==2 and hulls==1,"unexpected second owned display or missing empty berth")
 local function ah(q)
  local h=q.Size*.5;local cf=q.CFrame
  return cf.RightVector:Abs()*h.X+cf.up:Abs()*h.Y+cf.back:Abs()*h.Z
 end
 local min,max=V(math.huge,math.huge,math.huge),V(-math.huge,-math.huge,-math.huge)
 for _,shipPart in ipairs(gotParts)do
   local d=ah(shipPart);local x=shipPart.Position-center
   min=min:Min(x-d);max=max:Max(x+d)
   assert(x.X+d.X<180 and x.Z+d.Z<97 and x.Y+d.Y<20)
 end
 for _,p in ipairs(hangar:GetDescendants())do
   if p:IsA("BasePart") and p.Transparency<.85 then
      local x=p.Position-center;local s,k,cf=p.Size,p.Color,p.CFrame;local A,B,C=cf.RightVector,cf.up,cf.back
      table.insert(exported,string.format('%s,%s,%s,%s,'..string.rep('%.8f,',18)..'%.4f',p.Parent==got and "ship" or "hangar",p.Name,p.Shape,p.ClassName,x.X,x.Y,x.Z,s.X,s.Y,s.Z,A.X,A.Y,A.Z,B.X,B.Y,B.Z,C.X,C.Y,C.Z,k.X,k.Y,k.Z,p.Transparency))
      if p.Parent~=got and p.Name~="MaintenanceCradle" then
         local h=ah(p)
         for _,shipPart in ipairs(gotParts)do
            local d=(p.Position-shipPart.Position):Abs();local both=h+ah(shipPart)
            assert(d.X>=both.X-.01 or d.Y>=both.Y-.01 or d.Z>=both.Z-.01,"ship "..id.." overlaps "..p.Name)
         end
      end
   end
 end
 local core=gotParts[1];local bottom=core.Position.Y-center.Y-core.Size.Y*.5
 for _,p in ipairs(hangar:GetChildren())do if p.Name=="MaintenanceCradle" then
   assert(math.abs(p.Position.Y-center.Y+p.Size.Y*.5-bottom)<1e-5,"cradle not supporting core")
 end end
 local eye,target
 for _,v in ipairs(snapshotViews(center))do if v.id=="hangar" then eye=v.eye;target=v.target end end
 local fwd=(target-eye).Unit
 local right=fwd:Cross(V(0,1,0)).Unit
 local up=right:Cross(fwd).Unit
 for _,q in ipairs(gotParts)do
   for _,a in ipairs({-1,1})do for _,b in ipairs({-1,1})do for _,c in ipairs({-1,1})do
     local point=q.CFrame:PointToWorldSpace(V(a*q.Size.X*.5,b*q.Size.Y*.5,c*q.Size.Z*.5))
     local d=point-eye;local z=d:Dot(fwd)
     assert(z>0 and math.abs(d:Dot(right)/z)<math.tan(math.rad(35))*16/9 and math.abs(d:Dot(up)/z)<math.tan(math.rad(35)),"16:9 camera framing")
   end end end
 end
 print(("type %d: %.2f×%.2f×%.2f; %d actual solid details, complete pad, 16:9 camera, no hangar overlaps"):format(id,max.X-min.X,max.Y-min.Y,max.Z-min.Z,blockers))
 table.insert(counts,tostring(#gotParts))
 ref:Destroy();parent:Destroy()
end
print("PASS canonical stock types "..table.concat(counts,"/").." exact parts, 3.50x scale, all 7 views clear per type, physical pad margin and core collider, no flight effects")

return 'OK',table.concat(exported,'\n')
