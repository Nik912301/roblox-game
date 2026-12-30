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
if not A.raid.repeatable then
    -- V3 ledger must be preserved through off branch, even when world
    -- is unavailable; no legacy max-count reset or hidden payout.
    local h=boot()
    local p,s=h.join(90,cfg.system,true,5000,function(q)
        local l=assert(P.migrate({},1000));local r=P.receipt(1000,"previous-event",1)
        l=assert(P.reserve(l,r,1000));l=assert(P.sell(l,r,1000));q.version=3;q.raidLedger=l
    end)
    assert(s.p.version==3 and s.p.credits==5000 and s.p.raidLedger.firstReceipt)
    local r=s.p.raidLedger.firstReceipt
    h.command(p,"raidSale",r);h.command(p,"raidSell",1)
    assert(s.p.credits==5000)
    local leave=h.leave(p);assert(coroutine.status(leave)=="dead")
    local fresh,restored=h.join(90,s.p.system,true)
    assert(restored.p.version==3 and restored.p.raidLedger.firstReceipt==r and restored.p.credits==5000)
    local v4,station=h.join(93,cfg.system,true,5000,function(q)
        local l=assert(P.migrate({},1000));local receipt=P.receipt(1000,"previous-v4-event",1)
        l=assert(P.reserve(l,receipt,1000));l=assert(P.sell(l,receipt,1000));q.raidLedger=l
        seedCommission(q,93)
    end)
    assert(station.p.version==4 and station.p.stationPilot.owner=="93" and station.p.raidLedger.firstReceipt and station.p.credits==5000)
    if A.raid.enabled then
        local old,ordinary=h.join(92,"nacre",true,5000)
        enter(h,old,ordinary);local w=convoy(h,old,ordinary)
        there(restored,cfg.arena.staging);h.command(fresh,"raidArena",1)
        there(restored,w.raid.markers[1]);h.command(fresh,"raidPick",1)
        assert(w.raid.state.containers[1].state=="available","V3 rollback allowed legacy pickup")
        w:dock(restored);h.command(fresh,"raidSell",1)
        assert(restored.p.credits==5000 and restored.p.raidLedger.firstReceipt==r)
        there(station,cfg.arena.staging);h.command(v4,"raidArena",1)
        there(station,w.raid.markers[1]);h.command(v4,"raidPick",1)
        assert(w.raid.state.containers[1].state=="available","V4 rollback allowed legacy pickup")
        w:dock(station);h.command(v4,"raidSell",1)
        assert(station.p.credits==5000 and station.p.version==4 and station.p.stationPilot.owner=="93")
        h.refill();pick(h,old,ordinary,w,1);bank(h,old,ordinary,w,1)
        assert(ordinary.p.credits==5150 and w.raid.state.containers[1].state=="sold","V2 first raid compatibility lost")
    end
    return A.raid.enabled and "PASS repeat-off preserves V3 ledger and credit, no rollback legacy payout; ordinary first raid works" or "PASS raid-off preserves V3 ledger and credit, region unavailable"
end
-- Legacy paid receipts survive automatic V3 migration during actual Main
-- join, restart/rejoin and subsequent successful reserve/sell.
do
    local h=boot()
    local p,s=h.join(91,"nacre",true,5000,function(q) q.completed["raid:legacy:1"]=true end)
    assert(s.p.version==3 and s.p.completed["raid:legacy:1"] and s.p.raidLedger.firstReceipt=="raid:legacy:1")
    assert(Profile.read(s.p).raidLedger.firstReceipt=="raid:legacy:1")
    assert(Profile.raidRepeatSnapshot(s.p,h.getClock()).remaining==0)
    local leave=h.leave(p);assert(coroutine.status(leave)=="dead")
    h.setClock(3750)
    local fresh,new=h.join(91,"nacre",true)
    assert(new.p.completed["raid:legacy:1"] and new.p.credits==5000 and Profile.raidRepeatSnapshot(new.p,3750).remaining==4)
end
-- Pending claim locks token before yielding; second player can't race it.
-- Drop from death invokes release synchronously-marked/deferred and no frame
-- stalls; another pilot can only claim after durable release.
do
    local h=boot()
    local a,sa=h.join(201,"nacre",true,5000)
    local b,sb=h.join(202,"nacre",true,5000)
    enter(h,a,sa);enter(h,b,sb)
    local w=convoy(h,a,sa);opt(h,b,sb)
    h.refill()
    local r=receipt(w,1);local marker=w.raid.markers[1]
    h.blocked=true;h.holdOp="reserve";h.holdKey="u201"
    there(sa,marker)
    local reserve,held=h.begin(a,"raidPick",1)
    assert(held=="held reserve" and w.raid.pending[1] and not w.raid.markers[1])
    assert(w.raid.state.containers[1].state=="available","cargo exposed before durable reserve")
    there(sb,marker);h.command(b,"raidPick",1)
    assert((h.opAttempts.reserve or 0)==1)
    local f=h.frames[b] or 0
    for i=1,3 do h.heartbeat() end
    assert((h.frames[b] or 0)>f)
    h.blocked=false;go(reserve)
    assertStatus(sa,r,"reserved")
    assert(w.raid.state.containers[1].holder==sa.raidHolder and sa.p.credits==5000)
    -- Real defeat, deferred release held; another actor cannot take until proof.
    h.refill()
    there(sa,w.raid.origin);there(sb,w.raid.origin+V(0,0,100))
    sa.hp,sa.shield,sa.armor=1,0,0
    h.blocked=true;h.holdOp="release";h.holdKey="u201"
    h.command(b,"pvp");h.command(b,"input",{0,0,0,0,false,false,true})
    h.heartbeat()
    assert(sa.mode=="down" and not sa.raidOptIn and w.raid.pending[1] and not w.raid.markers[1])
    assert(#h.heldJobs==1 and h.heldJobs[1].yielded=="held release")
    assertStatus(sa,r,"reserved")
    h.command(b,"raidPick",1)
    assert(w.raid.pending[1] and (h.opAttempts.reserve or 0)==1)
    h.blocked=false;go(h.heldJobs[1].thread)
    assertStatus(sa,r,"released")
    assert(w.raid.state.containers[1].state=="available" and w.raid.markers[1])
    assert(sa.p.owned["2"] and sa.p.owned["5"] and sa.p.credits==5000)
    h.refill();pick(h,b,sb,w,1);assertStatus(sb,r,"reserved")
    assert(w.raid.state.containers[1].holder==sb.raidHolder)
    -- Bank after admission deadline: no forced banking countdown for held.
    local originalEvent=w.raid.id
    h.setClock(w.raid.issuedAt+601)
    h.heartbeat()
    assert(not w:snapshot(sb).raid.admissionOpen and w.raid.id==originalEvent and w.raid.markers[2]==nil)
    bank(h,b,sb,w,1)
    assertStatus(sb,r,"paid")
    assert(sb.p.credits==5150 and w.raid.state.containers[1].state=="sold")
    h.heartbeat()
    assert(w.raid.id~=originalEvent,"settled expired event did not rotate")
    assert(w.raid.state==nil and not w.raid.spawned)
    -- Same account banks a second event before rolling window passes.
    h.refill();w=convoy(h,b,sb)
    local secondId=w.raid.id
    assert(secondId~=originalEvent)
    for i=1,3 do
        h.refill();local second=receipt(w,i)
        pick(h,b,sb,w,i);assertStatus(sb,second,"reserved")
        bank(h,b,sb,w,i);assertStatus(sb,second,"paid")
    end
    assert(sb.p.credits==5600 and Profile.raidRepeatSnapshot(sb.p,h.getClock()).remaining==0)
    h.refill()
    opt(h,b,sb);pick(h,b,sb,w,4)
    assert(w.raid.state.containers[4].state=="available","rolling quota bypassed after event rotation")
    h.setClock(h.getClock()+150)
    pick(h,b,sb,w,4);assertStatus(sb,receipt(w,4),"reserved")
    bank(h,b,sb,w,4);assert(sb.p.credits==5750)
end
-- True committed sale acknowledgement lost, then PlayerRemoving waits,
-- exact final release reconciles, no second credit/replay or asset loss.
do
    local h=boot()
    local a,sa=h.join(301,"nacre",true,5000,function(p)seedCommission(p,301)end)
    local peer,sp=h.join(302,"nacre",true,5000)
    enter(h,a,sa);enter(h,peer,sp)
    local w=convoy(h,a,sa);h.refill()
    local r=receipt(w,1);pick(h,a,sa,w,1);assertStatus(sa,r,"reserved")
    w:dock(sa);h.blocked=true;h.holdOp="sell";h.holdKey="u301";h.failKey="u301"
    local sale,held=h.begin(a,"raidSell",1)
    assert(held=="held sell" and w.raid.pending[1])
    h.command(a,"raidSell",1)
    assert((h.opAttempts.sell or 0)==1)
    local leave,wait=h.leave(a)
    assert(wait=="wait" and not w.players[301])
    local stillPending,denied=h.join(301,cfg.system,true,nil,nil,true)
    assert(stillPending.kicked and denied==nil)
    local frames=h.frames[peer] or 0
    for i=1,3 do h.heartbeat() end
    assert((h.frames[peer] or 0)>frames)
    h.blocked=false;h.throwReply,h.staleRead=true,true
    while coroutine.status(sale)~="dead" do go(sale) end
    assert((h.opWrites.sell or 0)==1 and h.storage.claimPending(a))
    h.throwReply,h.staleRead=false,false
    while coroutine.status(leave)~="dead" do go(leave) end
    h.heartbeat()
    local again,restored=h.join(301,cfg.system,true)
    assert(restored.p.credits==5150 and Profile.raidRepeatStatus(restored.p,r)=="paid" and not restored.raidOptIn)
    assert(restored.p.version==4 and restored.p.stationPilot.owner=="301" and restored.p.stationPilot.receipts[1]==modules.StationPilotRules.steps[1].receipt)

    assert(w.raid.state.containers[1].state=="sold" and not w.raid.pending[1])
    h.command(again,"raidSell",1);assert(restored.p.credits==5150 and (h.opWrites.sell or 0)==1)
end
-- Acknowledged reserve finishes after the last holder disconnects. The
-- old lease must release its now-known reservation before final release;
-- otherwise a normal disconnect unnecessarily freezes cargo until timeout.
for _,lost in ipairs({false,true}) do
    local h=boot()
    local a,sa=h.join(351,"nacre",true,5000)
    local b,sb=h.join(352,"nacre",true,5000)
    enter(h,a,sa);enter(h,b,sb)
    local w=convoy(h,a,sa);opt(h,b,sb);h.refill()
    local r=receipt(w,1);there(sa,w.raid.markers[1])
    h.blocked=true;h.holdOp="reserve";h.holdKey="u351"
    local reserve,held=h.begin(a,"raidPick",1);assert(held=="held reserve")
    local leave,wait=h.leave(a);assert(wait=="wait" and not w.players[351])
    h.blocked=false
    h.failKey="u351";h.throwReply,h.staleRead=lost,lost
    while coroutine.status(reserve)~="dead" do go(reserve) end
    assert((h.opWrites.reserve or 0)==1)
    if lost then assert(h.storage.claimPending(a)) end
    h.throwReply,h.staleRead=false,false
    -- Deliberately resume leave before any deferred/Heartbeat queue.
    while coroutine.status(leave)~="dead" do go(leave) end
    assert(P.status(h.records.u351.data.raidLedger,r)=="released","detached reserve not released before lease release, lost ACK="..tostring(lost))
    h.heartbeat()
    assert(w.raid.state.containers[1].state=="available" and not w.raid.pending[1] and w.raid.markers[1])
    pick(h,b,sb,w,1);assertStatus(sb,r,"reserved")
end
-- Lease takeover while actual reserve held; CAS rechecks owner. No paid
-- credit, no token to replacement, no stale actor deleting fresh pilot.
do
    local h=boot()
    local a,sa=h.join(401,"nacre",true,5000)
    enter(h,a,sa);local w=convoy(h,a,sa);h.refill()
    local r=receipt(w,1);there(sa,w.raid.markers[1])
    h.blocked=true;h.holdOp="reserve";h.holdKey="u401"
    local reserve,held=h.begin(a,"raidPick",1);assert(held=="held reserve")
    local leave,wait=h.leave(a);assert(wait=="wait" and not w.players[401])
    h.setClock(h.getClock()+181)
    local fresh,sf=h.join(401,"nacre",true)
    assert(sf~=sa and sf.p.credits==5000)
    h.blocked=false;go(reserve)
    assert(h.casRetries>=1 and (h.opWrites.reserve or 0)==0 and sf.p.credits==5000)
    while coroutine.status(leave)~="dead" do go(leave) end
    assert(sf.world.players[401]==sf and h.records.u401.data.credits==5000)
end
print("PASS repeat raid Main: migrated legacy, locked reserve, concurrent actor, PvP durable release, sale after admission, event rotates, lost ACK/leave/rejoin, CAS lease takeover")
`
const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(shim.replace('--MODULES--',()=>mods+body),'RaidRepeatMain',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}finally{vm.destroy()}
