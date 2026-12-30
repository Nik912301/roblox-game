// Local Main.server.lua actor-identity regression; no network or production data.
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
local function taskspawn(fn,...) fn(...) end
local task={spawn=taskspawn}
local calls={}
local world={players={},time=0}
function world:add(id,name,p)
    local s={id=id,name=name,world=self,p=p,mode="dock"}
    self.players[id]=s
    return s
end
function world:command(s,cmd,arg) table.insert(calls,{s,cmd,arg}) end
function world:input(s,arg) table.insert(calls,{s,"input",arg}) end
function world:note(s,message) end
local World={network=function() return {nacre=world} end}
local Storage={}
local activeOwner,expired=nil,false
local saved={}
function Storage.load(player)
    if activeOwner and not expired then return nil end
    activeOwner=player
    expired=false
    return {system="nacre"},"cloud"
end
function Storage.save(player,p,release)
    table.insert(saved,{player=player,release=release})
    if player~=activeOwner then return false end
    if release then activeOwner=nil end
    return true
end
function Storage.claimPending() return false end
local Profile={remember=function() end}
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
assert(oldPilot and oldPilot.name=="old" and activeOwner==old)
local denied=player("active lease duplicate")
Players.PlayerAdded.fn(denied)
assert(denied.kicked and world.players[111]==oldPilot and activeOwner==old)
-- Conditional same-ID scheduling fault after lease expiry, not a claim that
-- Roblox admits simultaneous same-account logins in normal production.
expired=true
local fresh=player("expired lease takeover")
Players.PlayerAdded.fn(fresh)
local newPilot=world.players[111]
assert(newPilot and newPilot~=oldPilot and activeOwner==fresh)
root.Link.OnServerEvent.fn(old,"launch",1)
root.Link.OnServerEvent.fn(old,"input",{1})
assert(#calls==0,"stale client dispatched an action after replacement")
root.Link.OnServerEvent.fn(fresh,"launch",1)
assert(#calls==1 and calls[1][1]==newPilot)
old.Parent=nil
Players.PlayerRemoving.fn(old)
assert(world.players[111]==newPilot,"stale PlayerRemoving deleted the new pilot")
assert(activeOwner==fresh and #saved==1 and saved[1].player==old and #warnings==1)
root.Link.OnServerEvent.fn(fresh,"input",{1})
assert(#calls==2 and calls[2][1]==newPilot)
fresh.Parent=nil
Players.PlayerRemoving.fn(fresh)
assert(world.players[111]==nil and activeOwner==nil and #saved==2 and saved[2].player==fresh)
return "PASS active lease rejects duplicate, expired takeover fences old commands and old leave, replacement remains active and releases normally"
`
try {
    const result=await vm.loadstring(source,'PlayerIdentity',true)()
    const out=result.join(' ')
    console.log(out)
    assert(out.includes('PASS'))
} finally { vm.destroy() }
