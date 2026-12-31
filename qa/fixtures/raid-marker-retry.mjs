// Real Main, World and Storage with deterministic coroutine/DataStore mocks; never an online store.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync,readdirSync,existsSync} from 'node:fs'
import {join,dirname,resolve,isAbsolute} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=resolve(here,'../..')
const args=process.argv.slice(2).filter(a=>!a.startsWith('--raid-override=')&&!a.startsWith('--case='))
const selected=process.argv.slice(2).find(a=>a.startsWith('--case='))?.slice(7)||'both';assert(['both','former','busy'].includes(selected))
const override=process.argv.slice(2).find(a=>a.startsWith('--raid-override='))?.slice(16)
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
    let text=readFileSync(file==='src/Server/Raid.lua'&&override?resolve(override):join(base,file),'utf8').replace(/\r\n/g,'\n')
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
        if not op and h.holdOrdinary and h.holdKey==k and prior and value.owner==prior.owner then coroutine.yield("held ordinary save") end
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

assert(A.raid.repeatable,"targeted repeat-raid fixture")
local selected="`+selected+String.raw`"
-- A definitively displaced former holder is not allowed to re-reserve the
-- same durable token. Rejected requests must not move any physical marker.
if selected~="busy" then
    local h=boot()
    local a,sa=h.join(701,"nacre",true,5000)
    local b,sb=h.join(702,"nacre",true,5000)
    enter(h,a,sa);enter(h,b,sb)
    local w=convoy(h,a,sa);opt(h,b,sb);h.refill()
    local r=receipt(w,1);pick(h,a,sa,w,1);assertStatus(sa,r,"reserved")
    -- Actual PvP death: this is a genuine held token and should move to
    -- the authoritative victim position plus its ordinal drop offset.
    there(sa,cfg.arena.pos+V(0,0,300));there(sb,sa.pos+V(0,0,100))
    sa.hp,sa.shield,sa.armor=1,0,0;h.refill()
    h.command(b,"pvp");h.command(b,"input",{0,0,0,0,false,false,true});h.heartbeat()
    assert(sa.mode=="down" and not sa.raidOptIn)
    assertStatus(sa,r,"released");assert(w.raid.state.containers[1].state=="available")
    local genuine=assert(w.raid.markers[1]);assert((genuine-(sa.pos+V(-24,0,0))).Magnitude<.001,"genuine death offset changed")
    local stale=a;local leave=h.leave(a);assert(coroutine.status(leave)=="dead")
    a,sa=h.join(701,cfg.system,true);assertStatus(sa,r,"released");assert(not sa.raidOptIn)
    opt(h,a,sa);h.refill()
    h.command(stale,"raidPick",1);assert(w.raid.markers[1]==genuine,"stale remote moved marker")
    local original=assert(w.raid.markers[1]);local attempts=h.opAttempts.reserve or 0
    there(sa,original);h.command(a,"raidPick",1)
    local delta=(w.raid.markers[1]-original).Magnitude
    assert(delta<.001,"REJECTED FORMER HOLDER MOVED MARKER by "..delta.."m")
    assertStatus(sa,r,"released");assert((h.opAttempts.reserve or 0)==attempts)
    assert(not w.raid.pending[1] and sa.p.credits==5000)
    h.refill();there(sb,cfg.arena.staging);h.command(b,"raidPick",1)
    assert(w.raid.markers[1]==original and not w.raid.pending[1] and Profile.raidRepeatStatus(sb.p,r)==nil,"protected staging pickup")
    there(sb,original);h.command(b,"raidPick",1)
    assertStatus(sb,r,"reserved");assert(w.raid.state.containers[1].holder==sb.raidHolder and sb.p.credits==5000)
    bank(h,b,sb,w,1);assertStatus(sb,r,"paid");assert(sb.p.credits==5150 and sa.p.credits==5000)
end
-- Normal lease autosave may yield while a pickup arrives. Storage returns
-- retry, proving the token never became held. Restore exact marker, not a
-- fresh offset. Other account can reserve as soon as retry resolves.
if selected~="former" then
    local h=boot()
    local a,sa=h.join(711,"nacre",true,5000)
    local b,sb=h.join(712,"nacre",true,5000)
    enter(h,a,sa);enter(h,b,sb)
    local w=convoy(h,a,sa);opt(h,b,sb);h.refill()
    local r=receipt(w,2);local original=assert(w.raid.markers[2]);local writes=h.opWrites.reserve or 0
    h.holdOrdinary=true;h.holdKey="u711"
    local save=coroutine.create(function() assert(h.storage.save(a,sa.p,false)) end)
    assert(go(save)=="held ordinary save")
    there(sa,original);h.command(a,"raidPick",2)
    local delta=(w.raid.markers[2]-original).Magnitude
    assert(delta<.001,"BUSY LEASE RETRY MOVED MARKER by "..delta.."m")
    assert(not w.raid.pending[2] and Profile.raidRepeatStatus(sa.p,r)==nil and (h.opWrites.reserve or 0)==writes)
    h.refill();there(sb,original);h.command(b,"raidPick",2)
    assertStatus(sb,r,"reserved")
    h.holdOrdinary=false;go(save);assert(coroutine.status(save)=="dead")
    assert(Profile.raidRepeatStatus(sa.p,r)==nil and w.raid.state.containers[2].holder==sb.raidHolder)
    assert(sa.p.credits==5000 and sb.p.credits==5000)
end
print("PASS exact marker restoration, genuine PvP-death drop, rejoin tombstone, protected staging and peer pickup/bank: "..selected)
` 
const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(shim.replace('--MODULES--',()=>mods+body),'RaidMarkerRetry',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
} finally {vm.destroy()}
