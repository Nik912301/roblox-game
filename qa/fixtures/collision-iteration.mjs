import { LuauState } from 'luau-web'
import { readFileSync as read } from 'node:fs'
import { resolve } from 'node:path'
const [basePath,draftPath]=process.argv.slice(2)
if(!basePath||!draftPath) throw Error('usage: node fixture baseCollisions.lua draftCollisions.lua')
const vm=await LuauState.createAsync()
try {
 const sources=[basePath,draftPath].map(p=>read(resolve(p),'utf8'))
 for(const [i,s] of sources.entries()) vm.loadstring(s,'Collisions '+i,true)
 const modules=sources.map(s=>{
  if(!s.includes('            local b=list[j]')||!s.includes('                pair(w,a,b)')) throw Error('unexpected source')
  return s.replace('            local b=list[j]','            w.iterations+=1\n            local b=list[j]')
  .replace('                pair(w,a,b)','                table.insert(w.accepted,a.id..":"..b.id)\n                if w.mutate and #w.accepted==1 then a.hp=0 end')
 })
 const code=`
 local game={ReplicatedStorage={Perigee={Atlas={}}}}
 local script={Parent={Obstacles={},Raid={}}}
 local function require(m)
  if m==game.ReplicatedStorage.Perigee.Atlas then return {raid={enabled=true}} end
  if m==script.Parent.Raid then return {canFight=function(w,s,e) return s.consent==true end} end
  return {}
 end
 local old=(function() ${modules[0]} end)()
 local new=(function() ${modules[1]} end)()
 local scenarioCount=0
 local totalBefore,totalAfter=0,0
 local results={}
 local function make(n,mixed,mutate)
  local w={players={},enemies={},haulers={},iterations=0,accepted={},mutate=mutate}
  local function ship(id,mode,hp,p,cargo,raid,consent)
   return {id=id,mode=mode,hp=hp,p=p,cargo=cargo,spec=raid and {raid=true} or nil,consent=consent}
  end
  for i=1,n do
   local mode=mixed and ({'space','surface','dock','down'})[i%4+1] or 'space'
   w.players[i]=ship('p'..i,mode,mode=='down' and 0 or 100,{},false,false,i%2==0)
  end
  w.enemies[1]=ship('raid',nil,100,nil,false,true,false)
  if mixed then w.enemies[2]=ship('npc',nil,100,nil,false,false,false);w.enemies[3]=ship('dead',nil,0,nil,false,false,false) end
  w.haulers[1]=ship('h1','space',nil,nil,true,false,false)
  w.haulers[2]=ship('h2','space',nil,nil,true,false,false)
  return w
 end
 for _,n in ipairs({0,1,2,8,16,32,50,100}) do
  for _,mixed in ipairs({false,true}) do
   for _,mutate in ipairs({false,true}) do
    local a,b=make(n,mixed,mutate),make(n,mixed,mutate)
    old.ships(a);new.ships(b)
    assert(table.concat(a.accepted,',')==table.concat(b.accepted,','),'pair order/eligibility drift')
    local p=0;for _,s in pairs(a.players) do if s.mode=='space' or s.mode=='surface' then p+=1 end end
    assert(a.iterations-b.iterations==p*(p-1)/2,'unexpected iteration delta')
    scenarioCount+=1;totalBefore+=a.iterations;totalAfter+=b.iterations
    if not mixed and not mutate then table.insert(results,n..':'..a.iterations..'->'..b.iterations) end
   end
  end
 end
 return 'PASS pair order/eligibility',scenarioCount,totalBefore,totalAfter,table.concat(results,', ')
 `
 console.log(...await vm.loadstring(code,'Collision iteration fixture',true)())
} finally {vm.destroy()}
