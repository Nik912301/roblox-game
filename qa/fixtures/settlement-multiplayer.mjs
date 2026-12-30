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
    console.log('Usage: node qa/fixtures/settlement-multiplayer.mjs [candidate-root] [place.rbxlx] [--disabled]\nDefault: enable settlement and arena flags in memory, test transactions including stale-read/lost ACK. --disabled: test feature-off compatibility. All writes are in-memory mock only.\nRequires Node, luau-web, Python (PYTHON override). If place is omitted, candidate root must contain exactly one .rbxlx.')
    process.exit(0)
}
const flags=args.filter(a=>a.startsWith('--'))
assert(flags.every(a=>a==='--disabled'||a==='--stale-read'),'Unknown flag; use --help')
const positional=args.filter(a=>!a.startsWith('--'))
assert(positional.length<=2,'Expected candidate-root and optional place.rbxlx; use --help')
const base=resolve(positional[0]||root)
const disabled=flags.includes('--disabled')
const stale=!disabled
const require=createRequire(import.meta.url)
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[here,base,join(base,'qa'),join(base,'.local/qa')]})))
const read=file=>{
    let text=readFileSync(join(base,file),'utf8').replace(/\r\n/g,'\n')
    if(file==='src/Shared/Atlas.lua'){
        // Exercise both feature states regardless of the candidate's default.
        // Never modify the source on disk.
        const enabled=disabled?'false':'true'
        const region=/enabled=(?:true|false),id="outlands"/g
        const arena=/arena=\{enabled=(?:true|false),id="outlandsArena"/g
        assert.equal([...text.matchAll(region)].length,1,'Missing or ambiguous settlement feature flag')
        assert.equal([...text.matchAll(arena)].length,1,'Missing or ambiguous arena feature flag')
        text=text.replace(region,'enabled='+enabled+',id="outlands"').replace(arena,'arena={enabled='+enabled+',id="outlandsArena"')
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
local schedule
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
`
for(const n of ['SettlementRules','Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','Combat','World']){
    const d=['SettlementRules','Atlas','Chapter','DebrisField'].includes(n)?'Shared':'Server'
    mods+='modules.'+n+'=(function()\n'+read('src/'+d+'/'+n+'.lua')+'\nend)()\n'
}
const body=String.raw`
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local V=Vector3.new
local originalNetwork=World.network
local key="settlement:level:1"
local S=modules.SettlementRules
local function boot()
    clock=3600
    schedule={}
    local h={records={},blocked=true,reject=false,claimAttempts=0,claimWrites=0,frames={},lastSnap={},warnings={}}
    local Http={n=0}
    function Http:GenerateGUID() self.n+=1 return tostring(self.n) end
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
    function db:GetAsync(k) if h.readBlocked then return nil end if h.staleRead and h.oldRead then return copy(h.oldRead) end return copy(h.records[k]) end
    function db:UpdateAsync(k,transform)
        local prior=h.records[k]
        if h.definitiveReject and prior then
            local conflicting=copy(prior)
            conflicting.data.rev+=1
            -- UpdateAsync callback sees a newer persisted revision, but
            -- GetAsync returns the pre-existing snapshot. No proposal ran.
            assert(transform(conflicting)==nil,"wrong-revision write proposed")
            return nil
        end
        local value=transform(copy(prior))
        if not value then return nil end
        local firstClaim=prior and not prior.data.completed[key] and value.data.completed[key]
        if prior and prior.receipt and value.receipt==prior.receipt then if h.throwReply then h.transportFailed=true; return nil end if h.readBlocked then return nil else return copy(value) end end
        if firstClaim then
            h.oldRead=copy(prior)
            h.claimAttempts+=1
            if h.blocked then coroutine.yield("held claim") end
            if h.reject then return nil end
            h.claimWrites+=1
        end
        h.records[k]=copy(value)
        if firstClaim and h.throwReply then h.transportFailed=true; return nil end
        if firstClaim and h.loseReply then return nil end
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
    function h.join(id,system,eligible,credits)
        if system and not h.records["u"..id] then
            local p=Profile.new() p.system=system
            p.credits=credits or 30000
            if eligible then
                p.sail=true p.seen.lab=true p.seen.jade=true
                p.chapter2.done.C01=true p.chapter2.done.C02=true p.chapter2.done.C03=true
                p.chapter2.rev=3
            end
            h.records["u"..id]={owner="",expires=0,data=p}
        end
        local p={UserId=id,DisplayName="QA"..id,Parent=Players}
        function p:Kick() self.kicked=true end
        Players.PlayerAdded.fn(p)
        assert(not p.kicked,"mock join failed")
        local w=network[system or "nacre"]
        return p,w.players[id]
    end
    function h.command(player,cmd,arg) Link.OnServerEvent.fn(player,cmd,arg) end
    function h.begin(player,cmd,arg)
        local thread=coroutine.create(function() Link.OnServerEvent.fn(player,cmd,arg) end)
        return thread,go(thread)
    end
    function h.refill()
        for i=1,30 do h.heartbeat() end
    end
    function h.heartbeat()
        local frame=coroutine.create(function() Run.Heartbeat.fn(1/30) end)
        local yielded=go(frame)
        assert(coroutine.status(frame)=="dead","Heartbeat suspended: "..tostring(yielded))
    end
    function h.leave(player)
        player.Parent=nil
        local thread=coroutine.create(function() Players.PlayerRemoving.fn(player) end)
        local yielded=go(thread)
        return thread,yielded
    end
    return h
end

local function eligible(s)
    assert(S.eligible(s.p),"mock profile did not survive load")
end
local function arrival(h,player,s)
    eligible(s)
    h.command(player,"launch")
    s.pos,s.vel=A.settlement.entry.pos,Vector3.zero
    h.command(player,"settlementEnter",1)
    assert(s.world.system.id==A.settlement.system,"eligible confirmation failed to cross")
    s.world:dock(s)
end
local function place(h,player,s,pos)
    if s.mode=="dock" then h.command(player,"launch") end
    s.pos,s.vel,s.input=pos,Vector3.zero,{}
end
local function count(h,id)
    local p=h.records["u"..id].data
    return p.credits,p.completed[key],p.settlementDistrict
end
local function legacyRune()
    local h=boot()
    local a,sa=h.join(201,"rune",true)
    local b,sb=h.join(202,"rune",true)
    h.command(a,"launch") h.command(b,"launch")
    local zone
    for _,row in ipairs(A.patrols) do if row.id=="runeWatch" then zone=row end end
    sa.pos,sb.pos=zone.pos,zone.pos+V(0,0,50)
    sa.world.time+=8
    assert(not sa.stationArenaOptIn and not sb.stationArenaOptIn and modules.Combat.pvpPair(sa.world,sa,sb),"legacy Rune rules unexpectedly changed")
    sb.world:dock(sb)
    assert(not modules.Combat.pvpPair(sa.world,sa,sb),"docked Rune pilot vulnerable")
end
legacyRune()
do
    local forged=Profile.new()
    forged.system=A.settlement.system forged.sail=true
    assert(Profile.read(forged).system=="nacre","saved outlands without C03 bypasses gate")
    local earned=Profile.new()
    earned.system=A.settlement.system earned.sail=true
    earned.chapter2.done.C01=true earned.chapter2.done.C03=true
    earned.completed[key]=true earned.settlementDistrict=A.settlement.districts[1].id
    local restored=Profile.read(earned)
    assert(restored.system==(A.settlement.enabled and A.settlement.system or "nacre"))
    assert(restored.completed[key] and restored.settlementDistrict==earned.settlementDistrict)
end
if not A.settlement.enabled then
    local h=boot()
    assert(not h.network[A.settlement.system] and not A.systems.nacre.byId[A.settlement.entry.id])
    local a,sa=h.join(203,"nacre",true)
    h.command(a,"settlementBuy",1)
    assert(sa.p.credits==30000 and not sa.p.completed[key] and not sa.world:snapshot(sa).station)
    return "PASS disabled settlement: old world stays, legacy Rune and safely restored saved receipt"
end
-- Explicit actor, stage and location validation on real Main→World command path.
do
    local h=boot()
    local denied,d=h.join(301,"nacre",false)
    h.command(denied,"launch")
    d.pos,d.vel=A.settlement.entry.pos,Vector3.zero
    h.command(denied,"settlementEnter",1)
    assert(d.world.system.id=="nacre")
    local pilot,s=h.join(302,"nacre",true)
    h.command(pilot,"settlementBuy",1)
    assert(not s.p.completed[key] and s.p.credits==30000)
    arrival(h,pilot,s)
    h.blocked=false
    h.command(pilot,"settlementBuy",99)
    h.command(pilot,"settlementStage",3)
    h.command(pilot,"settlementProject",1)
    assert(not s.p.completed[key] and s.p.credits==30000)
    h.command(pilot,"settlementBuy",1)
    local credits,completed,district=count(h,302)
    assert(credits==23200 and completed and district==A.settlement.districts[1].id)
    assert(s.p.credits==23200 and S.level(s.p)==1)
    h.command(pilot,"settlementBuy",2)
    h.command(pilot,"settlementStage",2)
    assert(s.p.credits==23200 and s.p.settlementDistrict==district and S.level(s.p)==1)
    assert(h.claimWrites==1)
    h.refill()
    place(h,pilot,s,A.settlement.projects.survey.pos)
    h.command(pilot,"use")
    assert(s.p.completed["settlement:project:survey"],"survey did not complete at configured point")
    local balanceAfterSurvey=s.p.credits
    h.command(pilot,"use")
    assert(s.p.credits==balanceAfterSurvey)
    s.world:dock(s)
    h.command(pilot,"settlementStage",2)
    assert(S.level(s.p)==2 and s.p.credits==18400)
    h.refill()
    place(h,pilot,s,A.settlement.projects.terminal.pos)
    h.command(pilot,"use")
    assert(not s.p.completed["settlement:project:terminal"],"terminal skipped required timer")
    s.pos=A.settlement.projects.terminal.pos+V(0,0,500)
    h.heartbeat()
    s.pos=A.settlement.projects.terminal.pos
    s.world.time+=8.1
    h.command(pilot,"use")
    assert(not s.p.completed["settlement:project:terminal"],"terminal retained timer after leaving point")
    s.world.time+=8.1
    h.command(pilot,"use")
    assert(s.p.completed["settlement:project:terminal"],"terminal did not complete after timer")
    s.world:dock(s)
    h.command(pilot,"settlementStage",3)
    assert(S.level(s.p)==3 and s.p.credits==11200)
    h.command(pilot,"settlementStage",3)
    assert(s.p.credits==11200)
end
-- Concurrent duplicate, another pilot's framebuffer, ACK loss and reconnect.
for _,lost in ipairs({false,true}) do
    local h=boot()
    local pilot,s=h.join(401,"nacre",true)
    local peer,q=h.join(402,"nacre",true)
    arrival(h,pilot,s);arrival(h,peer,q)
    local txn,value=h.begin(pilot,"settlementBuy",1)
    assert(value=="held claim" and coroutine.status(txn)=="suspended" and h.claimAttempts==1)
    h.command(pilot,"settlementBuy",2)
    h.command(pilot,"launch")
    assert(s.p.credits==30000 and h.claimAttempts==1 and s.mode=="dock")
    for i=1,3 do h.heartbeat() end
    assert((h.frames[peer] or 0)>0 and q.p.credits==30000)
    assert(h.lastSnap[pilot].stationPending==true and not h.lastSnap[peer].stationPending,"pending UX snapshot not isolated per player")
    h.blocked=false;h.loseReply,h.readBlocked=lost,lost
    go(txn)
    assert(coroutine.status(txn)=="dead" and h.claimWrites==1)
    if lost then
        assert(h.storage.claimPending(pilot),"lost ACK did not retain receipt")
        assert(s.world:snapshot(s).stationPending==true,"pending UX cleared before receipt known")
        h.loseReply,h.readBlocked=false,false
        h.command(pilot,"settlementBuy",2)
        assert(not h.storage.claimPending(pilot) and h.claimAttempts==1)
    end
    assert(s.p.credits==23200 and S.level(s.p)==1 and q.p.credits==30000)
    assert(not s.world:snapshot(s).stationPending,"pending UX did not clear on recovery")
    local leave=h.leave(pilot)
    assert(coroutine.status(leave)=="dead")
    local again,r=h.join(401,A.settlement.system,true)
    assert(r.p.credits==23200 and S.level(r.p)==1 and r.p.settlementDistrict==A.settlement.districts[1].id)
    h.command(again,"settlementBuy",2)
    assert(r.p.credits==23200 and h.claimWrites==1)
end
-- Optional stale read after durable lost response. Exactly the same receipt
-- must remain available, even when GetAsync returns the pre-write revision.
if ${stale?'true':'false'} then
    local h=boot()
    local p,s=h.join(440,"nacre",true)
    arrival(h,p,s)
    h.blocked,h.throwReply,h.staleRead=false,true,true
    local thread=h.begin(p,"settlementBuy",1)
    while coroutine.status(thread)~="dead" do go(thread) end
    assert(h.claimWrites==1 and h.records.u440.data.credits==23200)
    assert(h.storage.claimPending(p),"durable purchase lost ACK + stale GetAsync not retained")
    h.staleRead,h.throwReply=false,false
    h.command(p,"settlementBuy",1)
    assert(s.p.credits==23200 and h.claimWrites==1)
end
-- Departure while the purchase is held: final save waits for the lease,
-- release does not permit a second debit or stale actor in the same sector.
do
    local h=boot()
    local pilot,s=h.join(451,"nacre",true)
    local peer,q=h.join(452,"nacre",true)
    arrival(h,pilot,s);arrival(h,peer,q)
    local purchase,value=h.begin(pilot,"settlementBuy",1)
    assert(value=="held claim")
    local leave,held=h.leave(pilot)
    assert(held=="wait" and coroutine.status(leave)=="suspended")
    assert(s.world.players[451]==nil)
    for i=1,3 do h.heartbeat() end
    assert((h.frames[peer] or 0)>0)
    h.blocked=false;h.loseReply,h.readBlocked=true,true
    go(purchase)
    assert(h.storage.claimPending(pilot))
    h.loseReply,h.readBlocked=false,false
    go(leave)
    assert(coroutine.status(leave)=="dead" and h.claimWrites==1)
    local again,r=h.join(451,A.settlement.system,true)
    assert(r.p.credits==23200 and S.level(r.p)==1)
    h.command(again,"settlementBuy",1)
    assert(h.claimWrites==1 and r.p.credits==23200)
end
-- Durable rejection must not change balance/ownership. Separate pilot remains unaffected.
do
    local h=boot()
    local pilot,s=h.join(501,"nacre",true)
    arrival(h,pilot,s)
    h.blocked=false h.reject=true
    h.command(pilot,"settlementBuy",1)
    assert(s.p.credits==30000 and S.level(s.p)==0 and h.claimWrites==0)
    local credits,completed=count(h,501)
    assert(credits==30000 and not completed)
    h.reject=false
    h.command(pilot,"settlementBuy",1)
    assert(s.p.credits==23200 and S.level(s.p)==1 and h.claimWrites==1)
end
-- Definitive transform rejection (no candidate admitted) must not fence
-- future operations just because GetAsync returns the old revision.
do
    local h=boot()
    local pilot,s=h.join(502,"nacre",true)
    arrival(h,pilot,s)
    h.blocked,h.definitiveReject=false,true
    h.command(pilot,"settlementBuy",1)
    assert(not h.storage.claimPending(pilot),"definitive rejection incorrectly locked lease")
    assert(s.p.credits==30000 and S.level(s.p)==0)
end
-- Arena and pilot-to-pilot damage gate. Explicit opt-in via server commands;
-- fixture sets positions only, as needed to stand at staging and enter arena.
do
    local h=boot()
    local a,sa=h.join(601,"nacre",true)
    local b,sb=h.join(602,"nacre",true)
    arrival(h,a,sa);arrival(h,b,sb)
    local w=sa.world
    local arena=A.settlement.arena
    h.command(a,"settlementArena",1)
    for _,pair in ipairs({{a,sa},{b,sb}}) do place(h,pair[1],pair[2],arena.staging) end
    w.time+=8
    sa.pos,sb.pos=arena.pos,arena.pos+V(0,0,50)
    assert(not modules.Combat.pvpPair(w,sa,sb),"one opted player can fight non-consenting player")
    sb.pos=arena.staging
    h.command(b,"settlementArena",1)
    sb.pos=arena.pos+V(0,0,50)
    assert(modules.Combat.pvpPair(w,sa,sb),"two consenting players could not fight in arena")
    local hp,shield,armor=sb.hp,sb.shield,sb.armor
    h.command(a,"pvp")
    h.command(a,"input",{0,0,0,0,false,false,true})
    modules.Combat.pvpFire(w,sa)
    assert(sb.hp+sb.shield+sb.armor<hp+shield+armor,"consenting arena attack caused no game damage")
    sb.pos=arena.staging
    assert(not modules.Combat.pvpPair(w,sa,sb),"staging sanctuary vulnerable")
    h.command(b,"settlementArena",2)
    sb.pos=arena.pos+V(0,0,50)
    assert(not modules.Combat.pvpPair(w,sa,sb),"revoked consent remains valid")
    local before=sb.hp+sb.shield+sb.armor
    sa.pvpTarget=sb
    h.command(a,"input",{0,0,0,0,false,false,true})
    modules.Combat.pvpFire(w,sa)
    assert(sb.hp+sb.shield+sb.armor==before,"stale target can damage revoked participant")
    local leave=h.leave(b)
    assert(coroutine.status(leave)=="dead")
    local again,r=h.join(602,A.settlement.system,true)
    place(h,again,r,arena.pos+V(0,0,50))
    w.time+=8
    assert(not modules.Combat.pvpPair(w,sa,r),"consent survived reconnect")
end
print("PASS settlement multiplayer: gate, exact debit, immutable district, duplicate/concurrency, other pilot frames, lost ACK and retry/rejoin, reject, opt-in and safe/revoked arena")

`
const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(shim.replace('--MODULES--',()=>mods+body),'SettlementMultiplayer',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}finally{vm.destroy()}
