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
    console.log('Usage: node qa/fixtures/raid-main-multiplayer.mjs [candidate-root] [place.rbxlx] [--disabled]\nDefault: enable first raid and arena flags in memory, test transactions including stale-read/lost ACK. --disabled: test feature-off compatibility. All writes are in-memory mock only.\nRequires Node, luau-web, Python (PYTHON override). If place is omitted, candidate root must contain exactly one .rbxlx.')
    process.exit(0)
}
const flags=args.filter(a=>a.startsWith('--'))
assert(flags.every(a=>a==='--disabled'||a==='--collision-only'),'Unknown flag; use --help')
const positional=args.filter(a=>!a.startsWith('--'))
assert(positional.length<=2,'Expected candidate-root and optional place.rbxlx; use --help')
const base=resolve(positional[0]||root)
const disabled=flags.includes('--disabled')
const collisionOnly=flags.includes('--collision-only')

const require=createRequire(import.meta.url)
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[here,base,join(base,'qa'),join(base,'.local/qa')]})))
const read=file=>{
    let text=readFileSync(join(base,file),'utf8').replace(/\r\n/g,'\n')
    if(file==='src/Shared/Atlas.lua'){
        // Exercise both feature states regardless of the candidate's default.
        // Never modify the source on disk.
        const enabled=disabled?'false':'true'
        const region=/enabled=(?:true|false),id="cinderReach"/g
        const arena=/arena=\{enabled=(?:true|false),id="cinderContest"/g
        assert.equal([...text.matchAll(region)].length,1,'Missing or ambiguous raid feature flag')
        assert.equal([...text.matchAll(arena)].length,1,'Missing or ambiguous arena feature flag')
        text=text.replace(region,'enabled='+enabled+',id="cinderReach"').replace(arena,'arena={enabled='+enabled+',id="cinderContest"')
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
for(const n of ['SettlementRules','PilotRaidRules','Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','Raid','Combat','World']){
    const d=['SettlementRules','PilotRaidRules','Atlas','Chapter','DebrisField'].includes(n)?'Shared':'Server'
    mods+='modules.'+n+'=(function()\n'+read('src/'+d+'/'+n+'.lua')+'\nend)()\n'
}
const body=String.raw`
local A,Profile,World=modules.Atlas,modules.Profile,modules.World
local V=Vector3.new
local originalNetwork=World.network
local S=modules.PilotRaidRules
local Raid,Combat,Collision=modules.Raid,modules.Combat,modules.Collisions
local bootSerial=0
local function boot()
    clock=3600
    schedule={}
    local h={records={},blocked=false,reject=false,claimAttempts=0,claimWrites=0,frames={},lastSnap={},warnings={}}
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
        local firstClaim=false
        if prior then for k,done in pairs(value.data.completed) do
            if done and string.sub(k,1,5)=="raid:" and not prior.data.completed[k] then firstClaim=true end
        end end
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
    function h.join(id,system,eligible,credits,seed)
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


local cfg=A.raid
local function there(s,pos)
    s.pos,s.vel,s.mode,s.nav,s.input,s.grace=pos,Vector3.zero,"space",nil,{},0
end
local function enter(h,p,s)
    assert(A.raidAccess(s.p),"C10 profile not restored")
    h.command(p,"launch")
    there(s,cfg.entry.pos)
    h.command(p,"use")
    assert(s.world.system.id=="nacre","F silently entered raid")
    s.vel=V(0,0,A.surveySpeed+10)
    h.command(p,"raidEnter",1)
    assert(s.world.system.id=="nacre","fast entry allowed")
    s.vel=Vector3.zero
    h.command(p,"raidEnter",1)
    assert(s.world.system.id==cfg.system and not s.raidOptIn and A.protected(s.world.system,s.pos))
end
local function joinArena(h,p,s)
    there(s,cfg.arena.staging)
    h.command(p,"raidArena",1)
    assert(s.raidOptIn and s.raidHolder)
end
local function spawned(h,p,s)
    joinArena(h,p,s)
    h.heartbeat()
    local w=s.world
    assert(w.raid.spawned and w.raid.npc.hp>0)
    return w,w.raid.npc
end
local function collisionRegression()
    local h=boot()
    local a,sa=h.join(101,"nacre",true)
    local b,sb=h.join(102,"nacre",true)
    enter(h,a,sa);enter(h,b,sb)
    local w,e=spawned(h,a,sa)
    assert(not sb.raidOptIn)
    local function collision(s)
        local direction=e.dir
        local maxBoost=s.stats.speed*1.45
        assert(maxBoost+95>=410,"fixture closing speed outside realistic upgraded ship envelope")
        there(s,e.pos-direction*20)
        s.previous=e.pos+direction*20
        s.vel=-direction*maxBoost
        e.previous=e.pos
        e.vel=direction*95
        Collision.ships(w)
        Raid.step(w,0)
    end
    local before=e.hp+e.shield+e.armor
    local pilotBefore=sb.hp+sb.shield+sb.armor
    collision(sb)
    assert(not w.raid.retired and e.hp+e.shield+e.armor==before,
        "non-consenting ship collision damaged sole convoy/retired raid")
    assert(sb.hp+sb.shield+sb.armor==pilotBefore,"nonconsenting player harmed by convoy")
    h.refill()
    local oldPos,oldPrev,oldVel=e.pos,e.previous,e.vel
    e.pos=cfg.arena.staging
    collision(sa)
    assert(e.hp+e.shield+e.armor==before and not w.raid.retired,"consent wrongly authorized NPC collision in safe staging")
    e.pos,e.previous,e.vel=oldPos,oldPrev,oldVel
    collision(sa)
    assert(not w.raid.retired and e.hp>0 and not w.raid.state,
        "consenting fatal collision retired convoy or minted loot")
end
if not A.raid.enabled then
    local h=boot()
    assert(not h.network[cfg.system] and not A.systems.nacre.byId[cfg.entry.id])
    local p,s=h.join(90,cfg.system,true,5000,function(q)
        q.completed["raid:old-event:1"]=true
    end)
    assert(s.world.system.id=="nacre" and Profile.raidCount(s.p)==1)
    h.command(p,"raidEnter",1);h.command(p,"raidArena",1);h.command(p,"raidSell",1)
    assert(s.p.credits==5000 and not s.world:snapshot(s).raid)
    return "PASS disabled raid: prior receipt preserved, no region, no credit or command side effect"
end
if ${collisionOnly?'true':'false'} then
    collisionRegression()
    return "PASS no-convoy-grief collision regression"
end
do
    local h=boot()
    local d,denied=h.join(201,"nacre",true,nil,function(q) q.chapter2.done.C10=nil end)
    h.command(d,"launch");there(denied,cfg.entry.pos);h.command(d,"raidEnter",1)
    assert(denied.world.system.id=="nacre")
    local a,sa=h.join(202,"nacre",true,5000)
    local b,sb=h.join(203,"nacre",true,5000)
    enter(h,a,sa);enter(h,b,sb)
    local w,e=spawned(h,a,sa)
    for _,p in pairs(w.players) do
        if p.mode=="space" then assert((p.pos-e.pos).Magnitude>=cfg.convoy.spawnDistance) end
    end
    there(sb,e.pos+V(0,0,-80));sb.dir=(e.pos-sb.pos).Unit
    h.command(b,"input",{0,0,0,0,false,false,true})
    local hp=e.hp+e.shield+e.armor
    h.heartbeat()
    assert(e.hp+e.shield+e.armor==hp and not w.raid.state)
    there(sa,e.pos+V(0,0,-80));sa.dir=(e.pos-sa.pos).Unit
    e.hp,e.shield,e.armor=1,0,0
    h.command(a,"input",{0,0,0,0,false,false,true})
    h.heartbeat()
    assert(w.raid.state and S.snapshot(w.raid.state).available==4)
    local ids={}
    for i,box in ipairs(w.raid.state.containers) do
        assert(not ids[box.id] and box.id==S.containerId(w.raid.id,i))
        ids[box.id]=true
        assert(A.pvpSector(w.system,w.raid.markers[i])==cfg.arena)
    end
    assert(sa.p.credits==5000 and sa.p.kills==0)
    local revision=w.raid.state.revision
    Raid.finish(w,e)
    assert(w.raid.state.revision==revision)
    h.refill()
    there(sb,w.raid.markers[1]);h.command(b,"raidPick",1)
    assert(w.raid.state.containers[1].state=="available")
    there(sa,w.raid.markers[1]);h.command(a,"raidPick",1)
    local holder=sa.raidHolder
    assert(w.raid.state.containers[1].holder==holder)
    there(sa,w.raid.markers[2]);h.command(a,"raidPick",2)
    assert(w.raid.state.containers[2].state=="available")
    joinArena(h,b,sb);there(sa,cfg.arena.staging)
    assert(not Combat.pvpPair(w,sa,sb),"two consenting pilots vulnerable in protected staging")
    there(sb,w.raid.origin+V(0,0,100));there(sa,w.raid.origin)
    sa.hp,sa.shield,sa.armor=1,0,0
    h.command(b,"pvp");h.command(b,"input",{0,0,0,0,false,false,true})
    h.heartbeat()
    assert(sa.mode=="down" and not sa.raidOptIn and w.raid.state.containers[1].state=="available")
    assert(sa.p.owned["2"] and sa.p.owned["5"] and sa.p.level.speed==3 and sa.p.credits==5000 and sb.p.credits==5000)
    assert(A.pvpSector(w.system,w.raid.markers[1])==cfg.arena)
    h.refill()
    there(sb,w.raid.markers[1]);h.command(b,"raidPick",1)
    assert(w.raid.state.containers[1].holder==sb.raidHolder)
    h.command(b,"raidSell",1)
    assert(sb.p.credits==5000)
    w:dock(sb)
    h.blocked=true
    local sale,held=h.begin(b,"raidSell",1)
    assert(held=="held claim" and w.raid.pending[1] and h.claimAttempts==1)
    h.command(b,"raidSell",1);h.command(b,"launch")
    assert(sb.mode=="dock" and h.claimAttempts==1)
    local priorFrames=h.frames[a] or 0
    for i=1,3 do h.heartbeat() end
    assert((h.frames[a] or 0)>priorFrames and w.raid.pending[1],"held sale blocked another pilot or lost reservation")
    local leave,wait=h.leave(b)
    assert(wait=="wait" and w.players[203]==nil and w.raid.pending[1].releaseAt)
    h.blocked=false;h.throwReply,h.staleRead=true,true
    while coroutine.status(sale)~="dead" do go(sale) end
    assert(h.claimWrites==1 and h.storage.claimPending(b))
    assert(w.raid.state.containers[1].state=="held" and not w.raid.markers[1])
    h.throwReply,h.staleRead=false,false
    go(leave)
    assert(coroutine.status(leave)=="dead")
    h.heartbeat()
    assert(w.raid.state.containers[1].state=="sold" and not w.raid.pending[1])
    local fresh,sf=h.join(203,cfg.system,true)
    assert(sf.p.credits==5150 and sf.p.completed[S.receipt(w.raid.id,1)] and not sf.raidOptIn)
    h.command(fresh,"raidSell",1);h.command(fresh,"raidSale",S.receipt(w.raid.id,2))
    assert(sf.p.credits==5150 and h.claimWrites==1)
    h.refill()
    joinArena(h,fresh,sf)
    for i=2,4 do
        h.refill()
        there(sf,w.raid.markers[i]);h.command(fresh,"raidPick",i)
        assert(w.raid.state.containers[i].holder==sf.raidHolder)
        w:dock(sf);h.command(fresh,"raidSell",i)
        assert(w.raid.state.containers[i].state=="sold" and sf.p.credits==5000+150*i)
    end
    assert(S.snapshot(w.raid.state).sold==4 and Profile.raidCount(sf.p)==4 and h.claimWrites==4)
    local final=h.leave(fresh)
    assert(coroutine.status(final)=="dead")
    local again,sp=h.join(203,cfg.system,true)
    assert(sp.p.credits==5600 and Profile.raidCount(sp.p)==4)
    assert(not Profile.raidCanCredit(sp.p,S.receipt("raidfixture-other",1)))
    assert(sp.p.owned["2"] and sp.p.owned["5"] and sp.p.level.speed==3)
    local previousId=w.raid.id
    local second=boot()
    second.records.u203=copy(h.records.u203)
    second.records.u203.owner="" second.records.u203.expires=0
    assert(second.network[cfg.system].raid.id~=previousId)
    local r,sr=second.join(203,cfg.system,true)
    assert(sr.p.credits==5600 and Profile.raidCount(sr.p)==4)
    assert(not Profile.raidCanCredit(sr.p,S.receipt(second.network[cfg.system].raid.id,1)))
end
collisionRegression()
print("PASS raid Main: C10, explicit consent, convoy + four unique tokens, death release, dock sale, held/disconnect/stale ACK/rejoin exactly once, lifetime cap, no non-consent collision grief")
`
const vm=await LuauState.createAsync()
try{
 const result=await vm.loadstring(shim.replace('--MODULES--',()=>mods+body),'RaidMainMultiplayer',true)()
 const out=result.join(' ');console.log(out);assert(out.includes('PASS')&&!out.includes('FAIL'))
}finally{vm.destroy()}
