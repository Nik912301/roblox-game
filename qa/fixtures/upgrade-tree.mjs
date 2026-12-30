import {LuauState} from 'luau-web'
import {readFileSync as read} from 'node:fs'
import {join} from 'node:path'
const [base,draft]=process.argv.slice(2)
const code=p=>read(p,'utf8')
const vm=await LuauState.createAsync()
try {
 const prefix=code(join(base,'qa/fixtures/gui.lua')).split('local UI=(function()')[0]
  .replace('--ATLAS--',code(join(base,'src/Shared/Atlas.lua')))
  .replace('--CHAPTER--',code(join(base,'src/Shared/Chapter.lua')).replace('local A=require(script.Parent.Atlas)','local A=A'))
 const source=prefix+`
 local R=(function() ${code(join(base,'src/Shared/SettlementRules.lua'))} end)()
 local T=(function() ${code(join(draft,'src/Shared/UpgradeTree.lua'))} end)()
 local p={ship=1,owned={["1"]=true},credits=10000,level={gun=0,shield=0,speed=0,hp=0,hold=0},
 ore=0,cells=0,silk=0,system=A.active,completed={},special={},survey={coupon=false},
 seen={lab=false,jade=false},chapter2={done={}},rep={["Артель"]=0,["Дозор"]=0,["Спектр"]=0,["Пепел"]=0}}
 local s={p=p,mode="dock"}
 local function graph()
   local tree=T.build(A,R,s)
   assert(tree.valid,tree.reason)
   local by={}
   for _,branch in ipairs(tree.branches) do
     for _,n in ipairs(branch.nodes) do
       assert(not by[n.id],"duplicate node")
       by[n.id]=n
     end
   end
   for _,n in pairs(by) do for _,id in ipairs(n.requires) do assert(by[id],"missing edge "..id) end end
   return by
 end
 local t=graph()
 for i,ship in ipairs(A.ships) do
  assert(t["hull:"..i].price==A.shipPrice(p,i))
  assert(t["hull:"..i].state==(i==1 and "completed" or "available"))
  assert(#t["hull:"..i].requires==0)
 end
 assert(not t["hull:6"] and not t["special:1:1"] and not t["special:2:1"])
 for id in ipairs(A.ships) do
  p.owned[tostring(id)]=true;p.ship=id
  p.level={gun=0,shield=0,speed=0,hp=0,hold=0}
  t=graph()
  for _,m in ipairs(A.modules) do
   local c=A.maxLevel(m,id)
   local row=t["module:"..m.key..":1"]
   assert(row.state==(c>0 and "available" or "locked"))
   assert(row.price==A.cost(m,0))
   if c>0 then p.level[m.key]=c end
  end
  t=graph()
  for _,m in ipairs(A.modules) do
   local c=A.maxLevel(m,id)
   if c>0 then assert(t["module:"..m.key..":"..c].equipped) end
   local next=t["module:"..m.key..":"..(c+1)]
   if next then assert(next.state=="locked") end
  end
 end
 p.ship=1;p.level.gun=4;t=graph()
 assert(t["module:gun:4"].state=="completed" and not t["module:gun:4"].equipped and not t["module:gun:4"].actionReady)
 p.ship=3;p.survey.coupon=true
 t=graph();assert(t["special:3:1"].price==A.special[3].price-60 and t["special:3:1"].actionReady and t["special:3:2"].state=="locked")
 p.special["3"]=true;p.completed[A.special[3].rare.unlock]=true;p.rep[A.special[3].rare.faction]=A.special[3].rare.rep
 t=graph();assert(t["special:3:1"].state=="completed" and t["special:3:2"].actionReady)
 p.special["3"]=2;t=graph();assert(t["special:3:2"].state=="completed" and not t["special:3:2"].actionReady)
 p.credits=0;p.owned["2"]=nil;t=graph();assert(t["hull:2"].state=="locked")
 p.credits=10000;p.ore=100;t=graph();assert(t["hull:2"].state=="locked" and not t["hull:2"].equippable)
 p.ore=0;p.seen.lab=true;p.seen.jade=true;p.sail=true;p.chapter2.done.C03=true
 t=graph();assert(t["access:station"].state=="completed" and t["access:raid"].state=="locked")
 p.chapter2.done.C10=true;t=graph();assert(t["access:raid"].state=="completed")
 assert(t[R.levels[1].receipt].state=="available" and not t[R.levels[1].receipt].actionReady)
 p.system=A.settlement.system;t=graph();assert(t[R.levels[1].receipt].actionReady and t[R.levels[1].receipt].needsDistrict)
 p.settlementDistrict=A.settlement.districts[1].id;p.completed[R.levels[1].receipt]=true
 t=graph();assert(t[R.levels[1].receipt].state=="completed" and t[R.projects[1].receipt].state=="available" and t[R.levels[2].receipt].state=="locked")
 p.completed[R.projects[1].receipt]=true;t=graph();assert(t[R.levels[2].receipt].actionReady)
 p.completed[R.levels[2].receipt]=true;t=graph();assert(t[R.projects[2].receipt].state=="available" and t[R.levels[3].receipt].state=="locked")
 p.completed[R.projects[2].receipt]=true;t=graph();assert(t[R.levels[3].receipt].price==R.levels[3].price and t[R.levels[3].receipt].actionReady)
 s.stationPending=true;t=graph();assert(not t[R.levels[3].receipt].actionReady)
 s.stationPending=false;p.completed[R.levels[3].receipt]=true;t=graph();assert(t[R.levels[3].receipt].state=="completed")
 p.completed[R.levels[1].receipt]=nil;t=graph();assert(t[R.levels[3].receipt].state=="locked")
 for _,bad in ipairs({{}, {p={}}, {p=p,mode="?"}}) do assert(not T.build(A,R,bad).valid) end
 p.credits=-1;assert(not T.build(A,R,s).valid)
 return "PASS upgrade tree: all five hulls, shared caps, I/II, costs/cargo, station chain/C03/C10, pending, invalid snapshots"
 `
 console.log(...await vm.loadstring(source,'UpgradeTreeFixture',true)())
} finally {vm.destroy()}
