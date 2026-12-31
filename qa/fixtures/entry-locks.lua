local center=V(36000,12000,0)
local prof={owned={["1"]=true},completed={},settlementDistrict="logistics",ship=1,rev=1}
local room=assert(adapter.createRoom({center=center,slot=1,ship=1,profile=prof,id=21}))
local f=room.factory
assert(f.model.LockedDoor_factory and f.model.LockedDoor_crew1 and f.model.LockedDoor_reserveS4)
assert(f.access.factory.label.Text=="25 кр." and f.access.crew1.label.Text=="600 кр.")
assert(f.model.Hangar.ParkedOwnedHull_1)
local s={p=prof,id=21,world={}}
local player={}
local e={s=s,phase="active",ticket={center=center},avatar={},room=room}
local mock={entries={[player]=e},adapter={position=function()return center+V(187,3,104)end}}
local function validate(views,n)
 assert(#views==n)
 for _,view in ipairs(views)do
   local delta=view.target-view.eye
   for _,q in ipairs(f.model:GetDescendants())do
      if not q:IsA("BasePart") or q.Transparency>=.85 then continue end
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
      assert(lo>hi,view.id.." blocked by "..q.Name)
   end
 end
 for _,step in ipairs({V(187,3,104),V(187,3,60),V(187,3,0),V(187,3,112)})do
   for _,q in ipairs(f.model:GetDescendants())do
      if q:IsA("BasePart") and q.CanCollide then
         local localPos=q.CFrame:PointToObjectSpace(center+step):Abs();local h=q.Size*.5+V(1.35,1.35,1.35)
         assert(localPos.X>=h.X or localPos.Y>=h.Y or localPos.Z>=h.Z,"start/return blocked by "..q.Name)
      end
   end
 end
end
local v=Controller.snapshot(mock,player,s);validate(v.views,5)
assert(not v.entitlements.crew1 and not v.entitlements.factory)
prof.stationCrew={receipt=Profile.cabinReceipt};prof.completed[Profile.cabinReceipt]=true
v=Controller.snapshot(mock,player,s);validate(v.views,6)
assert(not f.model.LockedDoor_crew1 and f.model.LockedDoor_factory)
prof.tycoon={factory=1,stock={},fixtureCommitted=true}
v=Controller.snapshot(mock,player,s);validate(v.views,7)
assert(not f.model.LockedDoor_crew1 and not f.model.LockedDoor_factory)
assert(f.model.LockedDoor_crew2 and f.model.LockedDoor_crew3)
adapter.destroyRoom(room)
return "PASS real Controller adapter.createRoom + snapshot with fixture entitlement receipts: default locks/25+600, 5→6→7 eligible unobstructed views, begin/return clear, unpurchased locks remain, no Studio";
