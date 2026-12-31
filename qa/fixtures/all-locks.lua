local center=V(36000,12000,0)
local model=Instance.new("Model")
local room=F.create(model,center,1,"Strizh")
local locked,unlocked={},{};local count=0
for id,state in pairs(room.access)do locked[id]=false;unlocked[id]=true;count+=1 end
assert(count==13)
F.setPrices(room,{factory=4800,crew1=250,crew2="Requires crew rank 2",crew3="Requires crew rank 3"})
F.setAccess(room,locked)
for id,state in pairs(room.access)do
 local leaf=assert(room.model["LockedDoor_"..id])
 local p=assert(leaf.LockBulkhead)
 assert(p.Anchored and p.CanCollide and p.CanQuery and not p.CanTouch)
 assert(math.abs(p.Position.X-center.X-state.q[1])<.001 and math.abs(p.Position.Z-center.Z-state.q[2])<.001)
 assert(math.abs(p.Size.X-(state.q[3] or 12)+.025)<.001)
 if state.pad then
  assert(state.panel.Transparency==0 and state.label.Parent.Enabled and state.backLabel.Parent.Enabled)
  assert(state.pad.Transparency==((id=="factory" or id=="crew1") and 0 or 1))
  assert(state.label.Text==state.backLabel.Text)
 end
end
assert(room.access.factory.label.Text=="4800 кр." and room.access.crew1.label.Text=="250 кр.")
assert(room.access.crew2.label.Text=="Requires crew rank 2" and room.access.crew3.label.Text=="Requires crew rank 3")
local before=writes
F.setAccess(room,locked);F.setPrices(room,{factory=4800,crew1=250,crew2="Requires crew rank 2",crew3="Requires crew rank 3"})
assert(before==writes)
F.setAccess(room,unlocked)
for id,state in pairs(room.access)do
 assert(not room.model["LockedDoor_"..id] and not state.door and not state.hidden)
 if state.pad then assert(state.pad.Transparency==1 and not state.label.Parent.Enabled and not state.backLabel.Parent.Enabled)end
end
return "PASS 13 physical locks and 4 price placards, exact access coordinates, back/front texts, only 2 buy pads visible, unchanged-state idempotence; clean unlock"
