// Real Main, World and Storage with deterministic coroutine/DataStore mocks; never an online store.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync,readdirSync} from 'node:fs'
import {join,dirname,resolve,isAbsolute} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=resolve(here,'../..')
const args=process.argv.slice(2)
if(args.includes('--help')||args.includes('-h')){
    console.log('Usage: node qa/fixtures/raid-pending-evac-main.mjs [candidate-root] [place.rbxlx] [--disabled]\nDefault: enable repeatable raid and arena flags in memory, test transactions including stale-read/lost ACK. --disabled: test feature-off compatibility. All writes are in-memory mock only.\nRequires Node, luau-web, Python (PYTHON override). If place is omitted, candidate root must contain exactly one .rbxlx.')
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
    let text=readFileSync(join(base,file),'utf8').replace(/\r\n/g,'\n')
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
for(const n of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','StationProduction','Raid','Combat','World']){
    const d=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','Atlas','Chapter','DebrisField'].includes(n)?'Shared':'Server'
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

local function health(s) return s.hp+s.armor+s.shield end
local function noOutgoing(s)
    assert(not s.pvpTarget and not s.target and not s.track and s.lock==0 and not s.input.fire,"pending actor retained outgoing attack state")
end
local function deniedCommands(h,p,s,w)
    local opts,holder=s.raidOptIn,s.raidHolder
    local energy,ammo,ship,credits=s.energy,s.ammo,s.p.ship,s.p.credits
    local attempts=h.opAttempts.reserve or 0
    local pos=s.pos
    -- Rate budget is per actual Main remote; replenish between batches.
    for _,cmd in ipairs({"pvp","rocket","target","track","use","raidPick"}) do h.command(p,cmd,2) end
    h.refill()
    for _,cmd in ipairs({"raidSell","raidArena","nav","ship","upgrade","repair"}) do h.command(p,cmd,2) end
    h.refill()
    noOutgoing(s)
    assert(s.raidOptIn==opts and s.raidHolder==holder and s.p.ship==ship and s.p.credits==credits)
    assert(s.ammo==ammo and (h.opAttempts.reserve or 0)==attempts)
    assert(s.nav==nil or s.nav=="port","pending arbitrary navigation accepted")
end
if not A.raid.repeatable then
    -- No repeat evacuation feature for first-raid/disabled state. Existing
    -- first raid can still bank ordinary credits and held dock sale blocks launch.
    local h=boot()
    local a,sa=h.join(90,"nacre",true,5000)
    if not A.raid.enabled then
        assert(not h.network[cfg.system])
        return "PASS raid-off: no new region, normal old pilot"
    end
    enter(h,a,sa);local w=convoy(h,a,sa);h.refill()
    pick(h,a,sa,w,1);w:dock(sa)
    -- Detect old legacy paid claim via fixture's normal update; it is not
    -- classified as repeat op, so explicitly prove no new V3 mutation.
    h.command(a,"raidSell",1)
    assert(sa.p.credits==5150 and sa.p.version~=3)
    return "PASS repeat-off: ordinary first-raid credit intact"
end
do
    local h=boot()
    local a,sa=h.join(501,"nacre",true,5000)
    local b,sb=h.join(502,"nacre",true,5000)
    enter(h,a,sa);enter(h,b,sb)
    local w=convoy(h,a,sa);opt(h,b,sb);h.refill()
    local marker=w.raid.markers[1];there(sa,marker);there(sb,marker+V(0,0,100))
    local r=receipt(w,1)
    -- Pre-existing combat state must be cleared without waiting for another
    -- remote packet; a frame should not fire while the save yielded.
    sa.pvpTarget=sb;sa.target=w.raid.npc.id;sa.track=true;sa.lock=1
    sa.input={fire=true,time=w.time};sa.fire=0
    local peerHealth=health(sb)
    h.blocked=true;h.holdOp="reserve";h.holdKey="u501"
    local reserve,held=h.begin(a,"raidPick",1)
    assert(held=="held reserve" and sa.saving)
    h.heartbeat()
    noOutgoing(sa);assert(health(sb)==peerHealth,"preexisting fire hit peer while save held")
    deniedCommands(h,a,sa,w)
    -- Opt-in is preserved; waiting for wallet does not grant invulnerability.
    there(sa,marker);there(sb,marker+V(0,0,100))
    local hp=health(sa)
    h.command(b,"pvp");h.command(b,"input",{0,0,0,0,false,false,true})
    h.heartbeat()
    assert(health(sa)<hp and sa.raidOptIn and sa.raidHolder,"pending player immune to otherwise valid incoming hit")
    h.command(b,"input",{0,0,0,0,false,false,false})
    -- Malformed input cannot bypass axis sanitization or fire suppression.
    h.command(a,"input",{9,-8,0/0,0,false,true,true})
    assert(sa.input.thrust==1 and sa.input.yaw==-1 and sa.input.pitch==0 and sa.input.boost==true)
    noOutgoing(sa)
    local before=sa.pos
    h.heartbeat()
    assert((sa.pos-before).Magnitude>0,"pending movement did not progress")
    h.command(a,"home")
    assert(sa.nav=="port" and sa.mode=="space","pending home did not use existing docking route")
    noOutgoing(sa)
    -- Durable write succeeds but ACK/readback are lost; movement remains
    -- available while exact receipt reconciliation is outstanding.
    h.blocked=false;h.failKey="u501";h.throwReply,h.staleRead=true,true
    while coroutine.status(reserve)~="dead" do go(reserve) end
    assert(h.storage.claimPending(a) and not sa.saving and (h.opWrites.reserve or 0)==1)
    h.command(a,"input",{.7,0,0,0,false,false,true})
    assert(sa.input.thrust==.7 and not sa.input.fire)
    h.command(a,"home");assert(sa.nav=="port")
    h.throwReply,h.staleRead=false,false
    h.command(a,"raidPick",2) -- may reconcile old receipt, may not replay new
    assert(not h.storage.claimPending(a) and (h.opAttempts.reserve or 0)==1)
    h.heartbeat();assert(sa.p.credits==5000 and w.raid.state.containers[2].state=="available")
end
-- A separate process acquires the profile after a lost durable reserve
-- ACK. The old World retains frozen exact token but Storage no longer has
-- a local pending claim. The world-level lock must still scrub outgoing fire.
do
    local h=boot()
    local a,sa=h.join(551,"nacre",true,5000)
    local b,sb=h.join(552,"nacre",true,5000)
    enter(h,a,sa);enter(h,b,sb)
    local w=convoy(h,a,sa);opt(h,b,sb);h.refill()
    local marker=w.raid.markers[1];there(sa,marker);there(sb,marker+V(0,0,100))
    h.blocked=true;h.holdOp="reserve";h.holdKey="u551";h.failKey="u551"
    local reserve,held=h.begin(a,"raidPick",1)
    assert(held=="held reserve")
    h.blocked=false;h.throwReply=true
    assert(go(reserve)=="wait","lost ACK did not yield retry")
    local newRecord=copy(h.records.u551)
    assert(P.status(newRecord.data.raidLedger,receipt(w,1))=="reserved")
    -- Synthetic other server lease acquisition: durable owner changes,
    -- previous writer fenced and orphan reservation is marked released.
    h.setClock(h.getClock()+181)
    newRecord.owner="other-server-authority";newRecord.receipt=nil;newRecord.expires=h.getClock()+180
    newRecord.data.raidLedger=assert(P.orphans(newRecord.data.raidLedger,h.getClock()))
    h.records.u551=newRecord
    h.throwReply=false
    while coroutine.status(reserve)~="dead" do go(reserve) end
    assert(not h.storage.claimPending(a) and not sa.saving and w.raid.pending[1] and w.raid.pending[1].frozen)
    assert(not w.raid.markers[1])
    sa.pvpTarget=sb;sa.target=w.raid.npc.id;sa.track=true;sa.lock=1;sa.input={fire=true,time=w.time}
    local before=health(sb)
    h.heartbeat()
    noOutgoing(sa);assert(health(sb)==before,"world frozen token allowed outgoing attack without local claim")
    h.command(a,"input",{1,0,0,0,false,false,true})
    assert(sa.input.thrust==1 and not sa.input.fire)
    h.command(a,"home")
    assert(sa.nav=="port" and sa.raidOptIn and sa.p.credits==5000)
end
-- Actual held sale in dock cannot launch, upgrade, repair or issue fire/home
-- into movement. A detached old client's commands cannot affect replacement.
do
    local h=boot()
    local a,sa=h.join(601,"nacre",true,5000)
    enter(h,a,sa);local w=convoy(h,a,sa);h.refill()
    pick(h,a,sa,w,1);w:dock(sa)
    local r=receipt(w,1)
    h.blocked=true;h.holdOp="sell";h.holdKey="u601"
    local sale,held=h.begin(a,"raidSell",1);assert(held=="held sell")
    for _,cmd in ipairs({"launch","home","repair","upgrade","raidArena","raidSell"}) do h.command(a,cmd,1) end
    h.command(a,"input",{1,1,1,0,false,true,true})
    assert(sa.mode=="dock" and sa.p.credits==5000 and (h.opAttempts.sell or 0)==1)
    local leave,wait=h.leave(a);assert(wait=="wait" and not w.players[601])
    h.blocked=false;go(sale)
    while coroutine.status(leave)~="dead" do go(leave) end
    local fresh,sf=h.join(601,cfg.system,true)
    assert(sf.p.credits==5150 and Profile.raidRepeatStatus(sf.p,r)=="paid" and not sf.raidOptIn)
    h.command(a,"input",{1,1,1,0,false,true,true});h.command(a,"home")
    assert(sf.mode=="dock" and sf.nav==nil and not sf.input.fire)
end
print("PASS V2 pending evacuation: sanitized movement/home while held and lost ACK, outgoing attack scrub, incoming damage, denied nonflight actions, no replay, dock and stale actor preserved")
`
const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(shim.replace('--MODULES--',()=>mods+body),'RaidPendingEvacMain',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}finally{vm.destroy()}
