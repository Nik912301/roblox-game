
local center=V(36000,12000,0)
local prof={owned={["1"]=true}}
local room=assert(adapter.createRoom({center=center,slot=1,ship=1,profile=prof}))
local f=room.factory
assert(room.model.Name=="PersonalStation_1" and (room.spawn.Position-center-V(187,.5,104)).Magnitude<.001)
assert(f.model.QuietCorridor and f.model.RingJunction and f.model.IndustrialCorridor)
assert(f.model.CommandCentre and f.model.Warehouse and f.model.Factory and f.model.CargoHold and f.model.Hangar)
assert(f.model.CommandCentre.RoomFloor.Size.X==50 and f.model.Hangar.RoomFloor.Size.X==162)
assert(f.model.Hangar.ParkedOwnedHull_1 and f.model.Hangar.FreePad)
local cabinCount=0
for _,m in ipairs(f.model:GetChildren())do if string.find(m.Name,"Cabin_",1,true)==1 then cabinCount+=1 end end
assert(cabinCount==8)
local function occludes(p,pt,clear)
 if p.Position.Y-center.Y-p.Size.Y*.5>6 then return false end
 local q=p.CFrame:PointToObjectSpace(center+pt)
 return math.abs(q.X)<=p.Size.X*.5+clear and math.abs(q.Z)<=p.Size.Z*.5+clear and math.abs(q.Y)<=p.Size.Y*.5+clear
end
local function path(a,b,check)
 local delta=b-a
 local n=math.ceil(delta.Magnitude/1.5)
 for i=0,n do check(a+delta*(i/math.max(1,n)))end
end
local function checkParts()
 local count,solids=0,0
 local floors,blockers={},{}
 for _,p in ipairs(f.model:GetDescendants())do
  if p:IsA("BasePart")then
   count+=1;assert(p.Anchored and not p.CanTouch)
   local offset=p.Position-center;local h=p.Size*.5
   local rx,ry,rz=p.CFrame.RightVector:Abs(),p.CFrame.up:Abs(),p.CFrame.back:Abs()
   local half=rx*h.X+ry*h.Y+rz*h.Z
   assert(math.abs(offset.X)+half.X<=210.5 and math.abs(offset.Z)+half.Z<=125.5,p.Name.." room boundary")
   assert(offset.Y-half.Y>=-1.00001 and offset.Y+half.Y<=49.1,p.Name.." height")
   if p.CanCollide then
    solids+=1;assert(p.CanQuery)
    if p.Name=="RoomFloor" then table.insert(floors,p)
    elseif p.Name~="RoomCeiling" then table.insert(blockers,p)end
   else assert(not p.CanQuery) end
  end
 end
 local function clear(pt)
  local ground=false
  for _,p in ipairs(floors)do
   local q=p.CFrame:PointToObjectSpace(center+pt)
   if math.abs(q.X)<=p.Size.X*.5+.001 and math.abs(q.Z)<=p.Size.Z*.5+.001 then ground=true;break end
  end
  assert(ground,("No floor at %.2f %.2f"):format(pt.X,pt.Z))
  for _,p in ipairs(blockers)do
   assert(not occludes(p,pt,1.35),("%s blocks at %.2f %.2f"):format(p.Name,pt.X,pt.Z))
  end
 end
 -- Real entry and station actions via corridor, not directly through walls.
 local points={V(187,3,104),V(187,3,0),V(101,3,0),V(101,3,-27),V(101,3,0),
 V(172,3,0),V(172,3,-27),V(172,3,0),V(187,3,0),V(187,3,112)}
 for i=2,#points do path(points[i-1],points[i],clear)end
 -- Axial nose, both banks of cabins, warehouse and reserve door continuity.
 path(V(-165,3,0),V(-175,3,0),clear)
 path(V(-175,3,0),V(-175,3,17),clear)
 path(V(-175,3,17),V(-197,3,17),clear)
 local separated=false
 for _,p in ipairs(blockers)do if occludes(p,V(-136,3,-12),.1) then separated=true;break end end
 assert(separated,"cabin has no partition outside its portal")
 path(V(-165,3,0),V(187,3,0),clear)
 for _,x in ipairs({-145,-110,-75,-40})do
  path(V(x,3,0),V(x,3,-38),clear)
  path(V(x,3,0),V(x,3,38),clear)
 end
 path(V(31,3,0),V(31,3,-94),clear)
 path(V(20,3,0),V(20,3,95),clear)
 -- Repeat with 4-stud-wide branch paths, allowing wall exterior to be solid.
 for _,x in ipairs({99,103,170,174})do
  path(V(x,3,0),V(x,3,-21),clear)
 end
 return count,solids
end
assert(F.update(f,0,false,true));local a,b=checkParts();assert(f.installed==nil and f.motion==nil)
assert(F.update(f,0,true,true,3,6) and f.installed==nil,"optimistic equipment")
assert(F.update(f,1,false,false) and f.installed and f.motion.Transparency==1)
local c,d=checkParts();assert(c>a+40 and d>b)
-- Audit the actual emitted part instances, not just planned room footprints.
local walls,all={},{}
for _,q in ipairs(f.model:GetDescendants()) do
 if q:IsA("BasePart") then
  all[#all+1]=q
  if q.Name:match("Wall$") then walls[#walls+1]=q end
 end
end
for i,u in ipairs(walls) do for j=1,i-1 do
 local v=walls[j]
 local along=u.Name=="NorthWall" or u.Name=="SouthWall"
 local same=along==(v.Name=="NorthWall" or v.Name=="SouthWall")
 local samePlane=math.abs(along and u.Position.Z-v.Position.Z or u.Position.X-v.Position.X)<.001
 if same and samePlane then
  local h=(u.Size+v.Size)*.5
  local diff=(u.Position-v.Position):Abs()
  assert(diff.X>=h.X-.001 or diff.Y>=h.Y-.001 or diff.Z>=h.Z-.001,"overlapping bulkheads: "..u.Parent.Name.."/"..v.Parent.Name)
 end
end end
-- Each view comes from actual Controller.snapshot; use OBB inverse transform,
-- 0.3 step and 0.2 avatar-camera radius, exempt subject itself near target.
local checked=0
for _,v in ipairs(snapshotViews(center)) do
 checked+=1
 local delta=v.target-v.eye
 for j=0,math.floor((delta.Magnitude-4)/.3) do
  local pos=v.eye+delta.Unit*(j*.3)
  for _,p in ipairs(all) do
   if p.Transparency<.85 then
    local q=p.CFrame:PointToObjectSpace(pos):Abs()
    local h=p.Size*.5+V(.2,.2,.2)
    assert(q.X>=h.X or q.Y>=h.Y or q.Z>=h.Z,v.id.." camera blocked by "..p.Name)
   end
  end
 end
end
assert(checked==7)
F.stock(f,{17,18});assert(f.model.Batch_17 and f.model.Batch_18)
local count,solid=checkParts();assert(count==c+2 and solid==d+2)
F.stock(f,{18});assert(not f.model.Batch_17 and f.boxes[1].Name=="Batch_18" and not f.boxes[2])
local existing=f.installed
assert(F.update(f,1,true,true,5,6));local p1=f.motion.Position;assert(f.motion.Transparency==0)
assert(F.update(f,1,true,true,1,6));assert((p1-f.motion.Position).Magnitude>4)
local w=writes;assert(F.update(f,1,true,true,1,6) and writes==w)
assert(F.update(f,1,false,true) and f.motion.Transparency==1)
assert(F.update(f,1,false,false) and f.installed==existing)
assert(not F.update(f,2,true,false) and f.installed==existing)
F.stock(f,{});F.update(f,0,false,false);assert(not f.installed and not f.motion)
local e,g=checkParts();assert(e==a and g==b)
local room2=assert(adapter.createRoom({center=center+V(768,0,0),slot=2,ship=2,profile={owned={["1"]=true}}}))
assert(not room2.factory.model.Hangar.ParkedOwnedHull_2,"unowned displayed")
assert(#Workspace:GetChildren()==2)
adapter.destroyRoom(room2);adapter.destroyRoom(room);assert(#Workspace:GetChildren()==0)
return ("PASS R2: separated chambers and bilateral 8 cabin shells on axial 420x250 envelope, actual owned selected ship only, %d→%d detail parts (%d→%d solids), stock IDs, continuous sampled main/warehouse/command/reserve/cabin routes and actual action clearance, durable tier/real order/reuse/cleanup; no real Studio render"):format(a,c,b,d)
