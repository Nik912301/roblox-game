
local center=V(36000,12000,0)
local model=Instance.new("Model")
local room=F.create(model,center,1,"Strizh")
local names={factory="Factory",crew1="Cabin_-145_34",crew2="Cabin_-110_-34",crew3="Cabin_-110_34",reserveN3="Cabin_-75_-34",reserveS3="Cabin_-75_34",reserveN4="Cabin_-40_-34",reserveS4="Cabin_-40_34",reserve="ExpansionReserve"}
local locked,unlocked={},{};local expected={}
local lights=0
for _,q in ipairs(room.model:GetDescendants())do
 if q:IsA("PointLight")then lights+=1;assert(q.Enabled==true)end
end
for id,name in pairs(names)do
 locked[id]=false;unlocked[id]=true
 local m=assert(room.model[name]);local l,n=0,0
 for _,q in ipairs(m:GetDescendants())do
  if q:IsA("PointLight")then expected[q]={light=true,enabled=q.Enabled};l+=1
  elseif q:IsA("BasePart") and q.Material==Enum.Material.Neon then expected[q]={material=q.Material,color=q.Color};n+=1 end
 end
 assert(l>0,"missing fixtures "..name)
end
local adjacent={}
for _,name in ipairs({"Warehouse","CommandCentre","QuietCorridor","IndustrialCorridor","RingJunction","CargoHold","Hangar","Cabin_-145_-34"})do
 local m=assert(room.model[name])
 for _,q in ipairs(m:GetDescendants())do
  if q:IsA("PointLight")then adjacent[q]=q.Enabled
  elseif q:IsA("BasePart") and q.Material==Enum.Material.Neon then adjacent[q]=q.Material end
 end
end
local function neighbours()
 for q,v in pairs(adjacent)do
  assert((q:IsA("PointLight") and q.Enabled or q.Material)==v,"adjacent fixture altered")
 end
end
F.setAccess(room,locked)
for q,v in pairs(expected)do
 if v.light then assert(not q.Enabled)
 else assert(q.Material~=Enum.Material.Neon) end
end
neighbours()
local w=writes;F.setAccess(room,locked);assert(writes==w)
F.setAccess(room,unlocked)
for q,v in pairs(expected)do
 if v.light then assert(q.Enabled==v.enabled)
 else assert(q.Material==v.material and q.Color==v.color)end
end
neighbours()
local count=0;local aisle,console=0,0
for _,q in ipairs(room.model:GetDescendants())do
 if q:IsA("PointLight") then count+=1
 elseif q.Name=="RackAisleMarker" then assert(q.Material==Enum.Material.Neon);aisle+=1
 elseif q.Name=="ConsoleIndicator" then assert(q.Material==Enum.Material.Neon);console+=1 end
end
assert(count==lights and aisle==10 and console==24)
return ("PASS closed room lighting restored exactly across 9 locks; no neighbor/corridor change; %d PointLights unchanged, %d subtle rack markers, %d console accents"):format(count,aisle,console)
