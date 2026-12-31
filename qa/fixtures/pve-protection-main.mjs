// Real Main, World and Storage with deterministic coroutine/DataStore mocks; never an online store.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync,readdirSync,existsSync} from 'node:fs'
import {join,dirname,resolve,isAbsolute} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=resolve(here,'../..')
const args=process.argv.slice(2).filter(a=>!a.startsWith('--combat-override='))
const override=process.argv.slice(2).find(a=>a.startsWith('--combat-override='))?.slice(18)
if(args.includes('--help')||args.includes('-h')){
    console.log('Usage: node qa/fixtures/raid-repeat-main.mjs [candidate-root] [place.rbxlx] [--disabled]\nDefault: enable repeatable raid and arena flags in memory, test transactions including stale-read/lost ACK. --disabled: test feature-off compatibility. All writes are in-memory mock only.\nRequires Node, luau-web, Python (PYTHON override). If place is omitted, candidate root must contain exactly one .rbxlx.')
    process.exit(0)
}
const flags=args.filter(a=>a.startsWith('--'))
assert(flags.every(a=>a==='--disabled'||a==='--raid-off'),'Unknown flag; use --help')
const positional=args.filter(a=>!a.startsWith('--'))
assert(positional.length<=2,'Expected candidate-root and optional place.rbxlx; use --help')
const base=resolve(positional[0]||root)
const disabled=flags.includes('--disabled')
const raidOff=flags.includes('--raid-off')

const require=createRequire(import.meta.url)
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[here,base,join(base,'qa'),join(base,'.local/qa')]})))
const read=file=>{
    let text=readFileSync(file==='src/Server/Combat.lua'&&override?resolve(override):join(base,file),'utf8').replace(/\r\n/g,'\n')
    if(file==='src/Shared/Atlas.lua'){
        // Exercise both feature states regardless of the candidate's default.
        // Never modify the source on disk.
        const enabled=raidOff?'false':'true'
        const repeat=!disabled&&!raidOff?'true':'false'
        const region=/enabled=(?:true|false),id="cinderReach",repeatable=(?:true|false)/g
        const arena=/arena=\{enabled=(?:true|false),id="cinderContest"/g
        assert.equal([...text.matchAll(region)].length,1,'Missing or ambiguous raid feature flag')
        assert.equal([...text.matchAll(arena)].length,1,'Missing or ambiguous arena feature flag')
        text=text.replace(region,'enabled='+enabled+',id="cinderReach",repeatable='+repeat).replace(arena,'arena={enabled='+enabled+',id="cinderContest"')
    }
    return text
}
let place
if(positional[1]){
    place=isAbsolute(positional[1])?positional[1]:resolve(base,positional[1])
}else{
    const places=readdirSync(base,{withFileTypes:true}).filter(x=>x.isFile()&&x.name.toLowerCase().endsWith('.rbxlx'))
    assert.equal(places.length,1,'Provide a place.rbxlx path explicitly (candidate root must otherwise have exactly one)')
    place=join(base,places[0].name)
}
const station=execFileSync(process.env.PYTHON||'python',['-B',join(base,'qa/fixtures/station.py'),place],{encoding:'utf8',windowsHide:true})
const shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--',()=>station)
let mods=String.raw`
local os=table.clone(os)
local clock=3600
os.time=function() return clock end
local schedule,deferred
local function go(thread,...)
    local ok,value=coroutine.resume(thread,...)
    assert(ok,tostring(value))
    return value
end
local task={}
function task.spawn(fn,...)
    local args=table.pack(...)
    local thread=coroutine.create(function() fn(table.unpack(args,1,args.n)) end)
    table.insert(schedule,thread)
    if not schedule.defer then go(thread) end
    return thread
end
function task.wait() return coroutine.yield("wait") end
function task.defer(fn,...)
    local args=table.pack(...)
    local thread=coroutine.create(function() fn(table.unpack(args,1,args.n)) end)
    table.insert(deferred,thread)
    return thread
end
`
const shared=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','UpgradeTree','Atlas','Chapter','DebrisField']
if(existsSync(join(base,'src/Shared/PortHubGeometry.lua'))) shared.push('PortHubGeometry')
if(existsSync(join(base,'src/Shared/TycoonDeliveryRules.lua'))) shared.push('TycoonDeliveryRules')
for(const n of [...shared,'Profile','Obstacles','Collisions','Flight','StationProduction',...(existsSync(join(base,'src/Server/TycoonManual.lua'))?['TycoonManual']:[]),'Raid','Combat','World']){
    const d=shared.includes(n)?'Shared':'Server'
    mods+='modules.'+n+'=(function()\n'+read('src/'+d+'/'+n+'.lua')+'\nend)()\n'
}
const body=String.raw`
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local V=Vector3.new
local originalNetwork=World.network
local S=modules.PilotRaidRules
local P=modules.RaidRepeatPolicy
local Raid,Combat,Collision=modules.Raid,modules.Combat,modules.Collisions
local bootSerial=0
local function boot()
    clock=3600
    schedule={} deferred={}
    local h={records={},blocked=false,reject=false,claimAttempts=0,claimWrites=0,frames={},lastSnap={},warnings={},opAttempts={},opWrites={},heldJobs={},casRetries=0}
    bootSerial+=1
    local Http={n=0}
    function Http:GenerateGUID() self.n+=1 return "raidfixture-"..bootSerial.."-"..self.n end
    local function signal()
        local event={}
        function event:Connect(fn) self.fn=fn end
        return event
    end
    local Players={PlayerAdded=signal(),PlayerRemoving=signal()}
    function Players:GetPlayers() return {} end
    local Run={Heartbeat=signal()}
    function Run:IsStudio() return false end
    local Link={OnServerEvent=signal()}
    function Link:FireClient(player,snap)
        assert(player.Parent==Players,"detached player received a frame")
        h.frames[player]=(h.frames[player] or 0)+1
        h.lastSnap[player]=snap
    end
    modules.Link=Link
    local db={}
    function db:GetAsync(k)
        if h.readBlocked and (not h.failKey or h.failKey==k) then return nil end
        if h.staleRead and h.oldRead and (not h.failKey or h.failKey==k) then return copy(h.oldRead) end
        return copy(h.records[k])
    end
    local function operation(prior,value)
        if not prior or not value.receipt or prior.owner~=value.owner then return nil end
        for _,row in ipairs(value.data.raidLedger and value.data.raidLedger.rows or {}) do
            local before=prior.data.raidLedger and P.status(prior.data.raidLedger,row.receipt)
            local after=P.status(value.data.raidLedger,row.receipt)
            if before~=after then return after=="reserved" and "reserve" or after=="paid" and "sell" or after=="released" and "release" end
        end
    end
    function db:UpdateAsync(k,transform)
        local prior=h.records[k]
        local value=transform(copy(prior))
        if not value then return nil end
        local op=operation(prior,value)
        if prior and prior.receipt and value.receipt==prior.receipt then
            if h.throwReply and h.failKey==k then h.transportFailed=true;return nil end
            return copy(value)
        end
        if op then
            h.oldRead=copy(prior)
            h.opAttempts[op]=(h.opAttempts[op] or 0)+1
            if h.blocked and (not h.holdOp or h.holdOp==op) and (not h.holdKey or h.holdKey==k) then
                coroutine.yield("held "..op)
                -- UpdateAsync retries transform against current record after a
                -- concurrent revision/lease change, not stale proposal.
                if h.records[k]~=prior then
                    h.casRetries+=1
                    prior=h.records[k]
                    value=transform(copy(prior))
                    if not value then return nil end
                    op=operation(prior,value)
                end
            end
            if h.reject then return nil end
            if op then h.opWrites[op]=(h.opWrites[op] or 0)+1 end
        end
        h.records[k]=copy(value)
        if op and h.throwReply and h.failKey==k then h.transportFailed=true;return nil end
        return copy(value)
    end
    local services={Players=Players,RunService=Run,HttpService=Http,DataStoreService={GetDataStore=function() return db end}}
    game.GetService=function(_,k) return services[k] end
    game.GameId=1
    function game:BindToClose(fn) h.close=fn end
    local function warn(message) table.insert(h.warnings,tostring(message)) end
    -- WASM test shim for an engine pcall reporting a transport failure:
    -- the mock sets a marker after its durable side effect; the immediate
    -- wrapped Storage pcall observes false, exactly like a thrown service call.
    local builtinPcall=pcall
    local function pcall(fn,...)
        local result=table.pack(builtinPcall(fn,...))
        if h.transportFailed then h.transportFailed=false;return false,"mock lost ACK transport exception" end
        return table.unpack(result,1,result.n)
    end
    local Storage=(function()
`+read('src/Server/Storage.lua')+String.raw`
    end)()
    modules.Storage=Storage
    local network=originalNetwork()
    World.network=function() return network end
    do
`+read('src/Server/Main.server.lua')+String.raw`
    end
    h.network,h.storage,h.schedule=network,Storage,schedule
    function h.join(id,system,eligible,credits,seed,allowDenied)
        if system and not h.records["u"..id] then
            local p=Profile.new() p.system=system
            p.credits=credits or 30000
            if eligible then
                p.sail=true p.seen.lab=true p.seen.jade=true
                p.chapter2.choice="artel"
                for i=1,10 do p.chapter2.done[string.format("C%02d",i)]=true end
                p.chapter2.rev=10
                p.owned["2"],p.owned["5"],p.ship=true,true,2
                p.level.speed=3
            end
            if seed then seed(p) end
            h.records["u"..id]={owner="",expires=0,data=p}
        end
        local p={UserId=id,DisplayName="QA"..id,Parent=Players}
        function p:Kick() self.kicked=true end
        Players.PlayerAdded.fn(p)
        if p.kicked and allowDenied then return p,nil end
        assert(not p.kicked,"mock join failed")
        for _,w in pairs(network) do if w.players[id] then return p,w.players[id] end end
        error("joined pilot missing")
    end
    function h.command(player,cmd,arg) Link.OnServerEvent.fn(player,cmd,arg) end
    function h.begin(player,cmd,arg)
        local thread=coroutine.create(function() Link.OnServerEvent.fn(player,cmd,arg) end)
        return thread,go(thread)
    end
    function h.refill()
        for i=1,30 do h.heartbeat() end
    end
    function h.flushDeferred()
        local jobs=deferred;deferred={}
        for _,thread in ipairs(jobs) do
            local yielded=go(thread)
            if coroutine.status(thread)~="dead" then table.insert(h.heldJobs,{thread=thread,yielded=yielded}) end
        end
    end
    function h.setClock(t) clock=t end
    function h.getClock() return clock end
    function h.heartbeat()
        local frame=coroutine.create(function() Run.Heartbeat.fn(1/30) end)
        local yielded=go(frame)
        assert(coroutine.status(frame)=="dead","Heartbeat suspended: "..tostring(yielded))
        h.flushDeferred()
    end
    function h.leave(player)
        player.Parent=nil
        local thread=coroutine.create(function() Players.PlayerRemoving.fn(player) end)
        local yielded=go(thread)
        return thread,yielded
    end
    return h
end



local cfg=A.raid
local function seedCommission(p,id)
    p.completed["settlement:level:1"]=true
    p.completed["settlement:project:survey"]=true
    p.completed["settlement:level:2"]=true
    p.completed["settlement:project:terminal"]=true
    p.completed["settlement:level:3"]=true
    p.settlementDistrict="logistics"
    p.stationPilot={schema=1,owner=tostring(id),district=p.settlementDistrict,receipts={modules.StationPilotRules.steps[1].receipt}}
    p.version=4
end
local function there(s,pos)
    s.pos,s.vel,s.mode,s.nav,s.input,s.grace=pos,Vector3.zero,"space",nil,{},0
end
local function enter(h,p,s)
    assert(A.raidAccess(s.p))
    h.command(p,"launch");there(s,cfg.entry.pos);h.command(p,"raidEnter",1)
    assert(s.world.system.id==cfg.system)
end
local function opt(h,p,s)
    there(s,cfg.arena.staging);h.command(p,"raidArena",1);assert(s.raidOptIn)
end
local function convoy(h,p,s)
    opt(h,p,s);h.heartbeat();local w=s.world;local e=w.raid.npc
    assert(w.raid.spawned and e.hp>0)
    there(s,e.pos+V(0,0,-80));s.dir=(e.pos-s.pos).Unit;e.hp,e.shield,e.armor=1,0,0
    h.command(p,"input",{0,0,0,0,false,false,true});h.heartbeat()
    assert(w.raid.state and S.snapshot(w.raid.state).available==4)
    return w
end
local function receipt(w,i) return assert(P.receipt(w.raid.issuedAt,w.raid.id,i)) end
local function assertStatus(s,r,expect)
    assert(Profile.raidRepeatStatus(s.p,r)==expect,"unexpected ledger status "..tostring(Profile.raidRepeatStatus(s.p,r)).." expected "..expect)
end
local function pick(h,p,s,w,i)
    there(s,w.raid.markers[i]);h.command(p,"raidPick",i)
end
local function bank(h,p,s,w,i)
    w:dock(s);h.command(p,"raidSell",i)
end

-- Actual Main mock clients and legitimate full-health ordinary spawn. Only
-- control poses/aim are synthesized, as in existing Main tests; all game
-- timers, enemy movement, damage, contribution and storage remain actual.
local function seed(p) p.ship=5;p.owned["5"]=true;p.level.gun=0 end
local function spawned()
 local h=boot()
 local a,sa=h.join(801,"thalas",true,5000,seed)
 local b,sb=h.join(802,"thalas",true,5000,seed)
 local w=sa.world;local z=A.patrols[8];assert(z.id=="thalasRaid")
 h.command(a,"launch");h.command(b,"launch")
 there(sa,z.pos+V(0,0,180));assert(not A.protected(w.system,sa.pos))
 there(sb,w.system.byId.port.pos+V(0,500,0));assert(A.protected(w.system,sb.pos))
 local e
 for _=1,90 do
  h.heartbeat()
  for _,row in ipairs(w.enemies) do if row.hp>0 and row.spec.zone==8 and not row.spec.reserve then e=row;break end end
  if e then break end
 end
 assert(e and e.inbound,"actual ordinary NPC did not spawn")
 return h,a,sa,b,sb,w,z,e
end
local function aim(h,p,s,e)
 s.dir=(e.pos-s.pos).Unit
 h.command(p,"input",{0,0,0,0,false,false,true});h.heartbeat()
end
local function approach(h,e)
 for _=1,900 do if not e.inbound then break end;h.heartbeat() end
 assert(e.hp>0 and not e.inbound,"ordinary patrol did not arrive")
end
local function near(w,z,s,e,sign)
 for _,axis in ipairs({V(sign,0,0),V(0,0,sign),V(0,sign,0)}) do
  local p=e.pos+axis*180
  if not A.protected(w.system,p) and (p-z.pos).Magnitude<z.r then there(s,p);return end
 end
 error("no legal danger pose")
end
local function retreat(w,s,e)
 local direct=V(4461,0,2107.1)
 if A.protected(w.system,direct) and (direct-e.pos).Magnitude<1850 then there(s,direct);return end
 for radius=800,1800,50 do
  for a=0,31 do
   local p=e.pos+V(math.cos(a*math.pi/16)*radius,0,math.sin(a*math.pi/16)*radius)
   if A.protected(w.system,p) then there(s,p);return end
  end
 end
 error("no legal protected retreat within contribution radius")
end
local function oneHit(h,p,s,e)
 local before=e.hp+e.shield+e.armor
 s.fire=0;s.energy=100
 aim(h,p,s,e)
 assert(e.hp+e.shield+e.armor<before and e.attackers[s] and e.attackers[s].damage>0,"legitimate damage denied")
 h.command(p,"input",{});return e.attackers[s].damage
end
local function defeat(h,p,s,e)
 for _=1,120 do if e.hp<=0 then break end;aim(h,p,s,e) end
 h.command(p,"input",{});assert(e.hp==0,"ordinary NPC not defeated")
end
do
 local h,a,sa,b,sb,w,z,e=spawned()
 local safe=e.pos+V(160,0,0)
 assert(A.protected(w.system,safe) and (safe-e.pos).Magnitude<A.range)
 there(sb,safe);sb.fire=0;sb.energy=100
 local full=e.hp+e.shield+e.armor
 for _=1,60 do
   if e.hp<=0 then break end
   aim(h,b,sb,e)
   assert(A.protected(w.system,sb.pos),"test source left protected area")
 end
 h.command(b,"input",{})
 assert(sb.fire>0,"shot did not execute")
 local after=e.hp+e.shield+e.armor
 assert(after==full,("PROTECTED PLAYER DAMAGED ACTUAL NPC: %.1f points; NPC down %s; credit +%d; kills %d"):format(full-after,tostring(e.hp==0),sb.p.credits-5000,sb.p.kills))
 assert(sb.p.credits==5000 and sb.p.kills==0 and not e.attackers[sb])
 -- The same pilot may earn a legitimate share in danger, then retreat. No
 -- new damage from protection, but the prior paid contribution survives.
 approach(h,e);near(w,z,sb,e,1);local contribution=oneHit(h,b,sb,e)
 retreat(w,sb,e);assert(A.protected(w.system,sb.pos) and (sb.pos-e.pos).Magnitude<1900)
 near(w,z,sa,e,-1);defeat(h,a,sa,e)
 assert(sb.p.credits>5000 and sa.p.credits>5000 and sa.p.credits+sb.p.credits==10000+e.spec.reward)
 assert(sb.p.kills==1 and sa.p.kills==1)
 print("PASS protected source denied actual NPC damage; legitimate prior contribution "..contribution.." earns "..(sb.p.credits-5000).." after retreat, exact team pool")
end
do
 local h,a,sa,b,sb,w,z,e=spawned();approach(h,e)
 near(w,z,sb,e,1);local contribution=oneHit(h,b,sb,e)
 local stale=sb;local old=b;local leave=h.leave(b);assert(coroutine.status(leave)=="dead")
 b,sb=h.join(802,"thalas",true);assert(sb~=stale and sb.p.credits==5000 and sb.p.kills==0)
 -- Same ID/new actor does not acquire the stale actor's contribution.
 near(w,z,sb,e,1);near(w,z,sa,e,-1);defeat(h,a,sa,e)
 assert(sb.p.credits==5000 and sb.p.kills==0 and stale.p.credits==5000 and sa.p.credits>5000 and sa.p.credits<5000+e.spec.reward)
 h.command(old,"input",{0,0,0,0,false,false,true});assert(sb.p.credits==5000)
 local x=h.leave(a);assert(coroutine.status(x)=="dead");local again,reloaded=h.join(801,"thalas",true)
 assert(reloaded.p.credits==sa.p.credits and reloaded.p.kills==1)
 print("PASS actual reconnect drops stale contributor identity, no redistributed pool or duplicate reward, active award persists")
end
-- Preserve beginner PvE hunt on the actual unprotected Nacre rift route.
-- Grace is extended only to let this fixture observe quest accounting, not
-- make a claim about ordinary starter survivability or balance.
do
 local h=boot();local a,sa=h.join(811,"nacre",true,5000,function(p)p.jobId="hunt";p.job=A.jobIndex.hunt end)
 local w=sa.world;local z=A.patrols[1]
 h.command(a,"launch");there(sa,z.pos+V(0,0,290));sa.grace=10000
 assert(not A.protected(w.system,sa.pos) and sa.p.jobId=="hunt")
 h.heartbeat();local e=w.enemies[1];assert(e.hp>0 and e.inbound)
 approach(h,e);near(w,z,sa,e,1);sa.grace=10000
 defeat(h,a,sa,e)
 assert(sa.p.progress==1 and sa.p.distinct["1"] and sa.p.kills==1 and sa.p.credits==5000+e.spec.reward)
 local leave=h.leave(a);assert(coroutine.status(leave)=="dead")
 local fresh,reload=h.join(811,"nacre",true)
 assert(reload.p.progress==1 and reload.p.distinct["1"] and reload.p.credits==sa.p.credits)
 print("PASS beginner Nacre hunt actual spawn/kill, one quest credit and bounty persist on reconnect")
end
print("PASS ordinary PvE protection and Main contribution")
`
const vm=await LuauState.createAsync()
try{const result=await vm.loadstring(shim.replace('--MODULES--',()=>mods+body),'PveProtectionMain',true)();console.log(result.join(' '));assert(result.join(' ').includes('PASS'))}finally{vm.destroy()}
