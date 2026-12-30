// Focused deterministic coroutine test of Main.server.lua. Offline mocks only.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync} from 'node:fs'
import {join,dirname} from 'node:path'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=join(here,'../..')
const require=createRequire(import.meta.url)
const luau=require.resolve('luau-web',{paths:[here,join(root,'.local/qa')]})
const {LuauState}=await import(pathToFileURL(luau))
const vm=await LuauState.createAsync()
const main=readFileSync(join(root,'src/Server/Main.server.lua'),'utf8')
const source=String.raw`
local function boot()
    local h={clock=0,loads=0,releases=0,adds=0,kicks=0,warnings={},owner="",releaseFail=false,loadFail=false}
    local function signal()
        local event={}
        function event:Connect(fn) self.fn=fn end
        return event
    end
    local Players={PlayerAdded=signal(),PlayerRemoving=signal()}
    function Players:GetPlayers() return {} end
    local Run={Heartbeat=signal()}
    local root={Link={OnServerEvent=signal()},Atlas={active="nacre"}}
    local game={ReplicatedStorage={Perigee=root}}
    function game:GetService(name)
        return name=="Players" and Players or Run
    end
    function game:BindToClose(fn) h.close=fn end
    local player={UserId=111,DisplayName="QA",Parent=Players}
    function player:Kick() h.kicks+=1 end
    local world={players={},time=0}
    function world:add(id,name,p,storage)
        h.adds+=1
        local s={id=id,world=self,p=p,mode="dock"}
        self.players[id]=s
        return s
    end
    local World={network=function() return {nacre=world} end}
    local Storage={}
    function Storage.load(p)
        h.loads+=1
        coroutine.yield("load")
        if h.loadFail then return nil end
        assert(h.owner=="","stale lease was reacquired")
        h.owner="own"
        return {system="nacre"},"cloud"
    end
    function Storage.save(p,profile,release)
        assert(release and h.owner=="own")
        h.releases+=1
        coroutine.yield("release")
        if h.releaseFail then return false end
        h.owner=""
        return true
    end
    local Profile={remember=function() end}
    local script={Parent={Storage=Storage,Profile=Profile,World=World}}
    local function require(v) return v end
    local os={clock=function() return h.clock end}
    local function warn(message) table.insert(h.warnings,tostring(message)) end
    local function print() end
    local function resume(thread)
        local ok,value=coroutine.resume(thread)
        assert(ok,tostring(value))
        return value
    end
    local task={}
    function task.wait(seconds)
        h.clock+=seconds
        coroutine.yield("wait")
    end
    function task.spawn(fn,...)
        local thread=coroutine.create(fn)
        local ok,value=coroutine.resume(thread,...)
        assert(ok,tostring(value))
        return thread
    end
    do
`+main+String.raw`
    end
    function h.startJoin()
        return coroutine.create(function() Players.PlayerAdded.fn(player) end)
    end
    function h.disconnect()
        player.Parent=nil
        Players.PlayerRemoving.fn(player)
    end
    function h.reconnect() player.Parent=Players end
    function h.startClose() return coroutine.create(h.close) end
    h.resume=resume
    return h
end

-- Shutdown begins during initial load: pending must cover the lease release
-- as well, because both operations yield.
do
    local h=boot()
    local join=h.startJoin()
    assert(h.resume(join)=="load")
    local close=h.startClose()
    assert(h.resume(close)=="wait")
    assert(h.resume(join)=="release" and h.owner=="own")
    assert(h.resume(close)=="wait","shutdown returned while initial lease release was in flight")
    assert(coroutine.status(close)=="suspended")
    h.resume(join)
    assert(h.owner=="" and coroutine.status(join)=="dead")
    h.resume(close)
    assert(coroutine.status(close)=="dead" and #h.warnings==0 and h.adds==0 and h.releases==1)
end

-- A disconnect during load does not create a pilot. Keep the pending marker
-- through release so even a duplicate PlayerAdded cannot reacquire the lease.
do
    local h=boot()
    local joining=h.startJoin()
    assert(h.resume(joining)=="load")
    h.disconnect()
    assert(h.resume(joining)=="release" and h.owner=="own")
    h.reconnect()
    local duplicate=h.startJoin()
    h.resume(duplicate)
    assert(coroutine.status(duplicate)=="dead" and h.loads==1,"duplicate join entered during final release")
    h.resume(joining)
    assert(h.owner=="" and h.adds==0)
    local newJoin=h.startJoin()
    assert(h.resume(newJoin)=="load")
    h.resume(newJoin)
    assert(h.adds==1 and h.loads==2)
end

-- Failed release is logged, but shutdown doesn't wait forever after the
-- operation returned; datastore's lease expiry remains the recovery path.
do
    local h=boot()
    h.releaseFail=true
    local joining=h.startJoin()
    h.resume(joining)
    local close=h.startClose()
    h.resume(close)
    assert(h.resume(joining)=="release")
    assert(h.resume(close)=="wait")
    h.resume(joining)
    h.resume(close)
    assert(coroutine.status(close)=="dead" and h.owner=="own" and #h.warnings==1)
end

-- Failed load must clear the marker, and a still-pending load must respect
-- the existing bounded close deadline (no claim of successful release).
do
    local h=boot()
    h.loadFail=true
    local failed=h.startJoin()
    h.resume(failed) h.resume(failed)
    assert(h.kicks==1 and coroutine.status(failed)=="dead")
    h.loadFail=false
    local joining=h.startJoin()
    assert(h.resume(joining)=="load" and h.loads==2)
    local close=h.startClose()
    h.resume(close)
    for i=1,260 do
        if coroutine.status(close)=="dead" then break end
        h.resume(close)
    end
    assert(coroutine.status(close)=="dead" and h.clock>=25 and h.clock<25.2 and #h.warnings==1)
end
return "PASS initial load/shutdown release, duplicate rejoin fence, failed release log, failed load cleanup and bounded close"
`
try {
    const result=await vm.loadstring(source,'JoinShutdown',true)()
    const out=result.join(' ')
    console.log(out)
    assert(out.includes('PASS'))
} finally { vm.destroy() }
