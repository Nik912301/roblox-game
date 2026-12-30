// Local deterministic Main heartbeat/autosave actor-identity regression.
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
function game:GetService(name) return name=="Players" and Players or Run end
function game:BindToClose(fn) end
local warnings={}
local function warn(message) table.insert(warnings,tostring(message)) end
local function print() end
local queued,delay={},false
local function resume(thread)
    local ok,message=coroutine.resume(thread)
    assert(ok,tostring(message))
    assert(coroutine.status(thread)=="dead")
end
local task={spawn=function(fn,...)
    local args=table.pack(...)
    local thread=coroutine.create(function() fn(table.unpack(args,1,args.n)) end)
    if delay then table.insert(queued,thread) else resume(thread) end
    return thread
end}
local function flush()
    for _,thread in ipairs(queued) do resume(thread) end
    table.clear(queued)
end
local world={players={},time=0}
function world:add(id,name,p)
    local s={id=id,name=name,world=self,p=p,mode="dock"}
    self.players[id]=s
    return s
end
function world:note(s,message) end
local World={network=function() return {nacre=world} end}
local Storage={}
local activeOwner,expired=nil,false
local saves,remembers={},{}
function Storage.load(player)
    if activeOwner and not expired then return nil end
    activeOwner=player
    expired=false
    return {system="nacre",owner=player},"cloud"
end
function Storage.save(player,p,release)
    table.insert(saves,{player=player,release=release})
    if player~=activeOwner then return false end
    if release then activeOwner=nil end
    return true
end
function Storage.claimPending() return false end
local Profile={remember=function(s) table.insert(remembers,s) end}
local script={Parent={Storage=Storage,Profile=Profile,World=World}}
local function require(v) return v end
local function player(name)
    local p={UserId=111,DisplayName=name,Parent=Players,kicked=false}
    function p:Kick() self.kicked=true end
    return p
end
do
`+main+String.raw`
end
local old=player("old")
Players.PlayerAdded.fn(old)
local oldPilot=world.players[111]
local denied=player("active lease duplicate")
Players.PlayerAdded.fn(denied)
assert(denied.kicked and world.players[111]==oldPilot)
-- Conditional same-ID replacement after simulated expiry, not a claim that
-- production Roblox accepts simultaneous same-account logins.
expired=true
local fresh=player("current")
Players.PlayerAdded.fn(fresh)
local newPilot=world.players[111]
assert(newPilot~=oldPilot and activeOwner==fresh)
world.time=56
Run.Heartbeat.fn(0)
assert(#saves==1 and saves[1].player==fresh and not saves[1].release,
    "stale client attempted periodic autosave")
assert(#remembers==1 and remembers[1]==newPilot and #warnings==0)
old.Parent=nil
Players.PlayerRemoving.fn(old)
assert(world.players[111]==newPilot and activeOwner==fresh and #saves==2 and saves[2].player==old and saves[2].release)
-- Queue one valid current autosave, then replace the exact pilot before the
-- spawned coroutine starts. clients[fresh] still exists, so inner world
-- identity must independently fence the queued operation.
delay=true
world.time=112
Run.Heartbeat.fn(0)
assert(#queued==1)
expired=true
local replacement=player("replacement")
Players.PlayerAdded.fn(replacement)
local replacementPilot=world.players[111]
assert(replacementPilot~=newPilot and activeOwner==replacement)
flush()
assert(#saves==2,"delayed task attempted save after world identity changed")
fresh.Parent=nil
Players.PlayerRemoving.fn(fresh)
assert(world.players[111]==replacementPilot and #saves==3 and saves[3].player==fresh and saves[3].release)
-- Another queued task loses its clients row through a normal final release.
world.time=168
Run.Heartbeat.fn(0)
assert(#queued==1)
replacement.Parent=nil
Players.PlayerRemoving.fn(replacement)
assert(world.players[111]==nil and activeOwner==nil and #saves==4 and saves[4].player==replacement and saves[4].release)
local prior=#remembers
flush()
assert(#saves==4 and #remembers==prior and #warnings==2,"delayed detached task performed extra work")
return "PASS stale periodic attempts skipped, active autosave succeeds, delayed task fences identity and disconnect, final releases preserve replacement"
`
try {
    const result=await vm.loadstring(source,'AutosaveIdentity',true)()
    const out=result.join(' ')
    console.log(out)
    assert(out.includes('PASS'))
} finally { vm.destroy() }
