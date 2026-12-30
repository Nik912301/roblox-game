// Independent pure-policy audit. External lease and token authority below are
// deliberately a reference model, NOT tests of a real DataStore or Main.
import {createRequire} from 'node:module'
import {readFileSync} from 'node:fs'
import {dirname,resolve,join} from 'node:path'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const args=process.argv.slice(2)
const root=resolve(args.find(x=>!x.startsWith('--'))||join(here,'../..'))
const schema=args.includes('--schema')
const require=createRequire(import.meta.url)
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[here,root,join(root,'qa')]})))
const source=readFileSync(join(root,'src/Shared/RaidRepeatPolicy.lua'),'utf8')
const checks=String.raw`
local function rc(t,ev,n) return assert(Policy.receipt(t,ev,n or 1)) end
local function no(reason,next,why) assert(next==nil and why==reason,tostring(why).." expected "..reason) end
local function blank(t) return assert(Policy.migrate({},t)) end
local function row(p,r)
    for _,v in ipairs(p.rows) do if v.receipt==r then return v end end
end
-- Held claims count across time windows: no forced banking deadline or quota
-- reset by time/other event. Release consumes no credit.
do
    local p=blank(1000)
    local firstEvent={}
    for i=1,4 do firstEvent[i]=rc(1000,"first",i);p=assert(Policy.reserve(p,firstEvent[i],1000)) end
    p=assert(Policy.prune(p,2000))
    assert(Policy.snapshot(p,2000).held==4 and #p.rows==4)
    no("quota",Policy.reserve(p,rc(2000,"second"),2000))
    p=assert(Policy.release(p,firstEvent[1],2000))
    p=assert(Policy.reserve(p,rc(2000,"second"),2000))
    local next,why,amount=Policy.sell(p,firstEvent[2],2000)
    assert(next and amount==150 and why=="paid")
    p=next
    no("quota",Policy.reserve(p,rc(2149,"third"),2149))
    local old=p
    no("clock_backwards",Policy.reserve(p,rc(1001,"backwards"),1999))
    no("clock_backwards",Policy.sell(p,firstEvent[3],1999))
    no("clock_backwards",Policy.release(p,firstEvent[3],1999))
    no("clock_backwards",Policy.prune(p,1999))
    assert(old==p and Policy.snapshot(p,1999).clockBlocked)
    p=assert(Policy.reserve(p,rc(2149,"third"),2150))
    assert(Policy.snapshot(p,2150).held==4 and Policy.snapshot(p,2150).recent==0)
end
-- Old paid token cannot re-enter after bounded tombstone pruning. A pending
-- proof is retained even beyond admission; no duplicate amount on exact retry.
do
    local p=blank(1000); local r=rc(1000,"live")
    p=assert(Policy.reserve(p,r,1599))
    local q,why,award=Policy.sell(p,r,1900)
    assert(why=="paid" and award==150);p=q
    p=assert(Policy.prune(p,4000,{[r]=true}))
    assert(row(p,r).paidAt==1900)
    q,why,award=Policy.sell(p,r,4000,{[r]=true})
    assert(why=="already_paid" and award==0)
    no("pending",Policy.release(p,r,4000,{[r]=true}))
    p=assert(Policy.prune(p,4000))
    assert(not row(p,r) and p.firstReceipt==r)
    no("missing_reservation",Policy.sell(p,r,4000))
    no("admission_closed",Policy.reserve(p,r,4000))
    no("not_reserved",Policy.release(p,r,4000))
end
-- Demonstrate impossibility boundary, not a purported cross-key guarantee:
-- pure independent wallets CAN accept the same receipt. Production MUST
-- reserve one exact token in a unique live event before either wallet write.
do
    local a,b=blank(1000),blank(1000);local r=rc(1000,"shared")
    a=assert(Policy.reserve(a,r,1000));b=assert(Policy.reserve(b,r,1000))
    local aa,_,ca=Policy.sell(a,r,1000)
    local bb,_,cb=Policy.sell(b,r,1000)
    assert(aa and bb and ca+cb==300,"independent keys are not a shared token authority")
end
-- Reference comparison-and-swap lease and token authority: simulate an old
-- process whose commit/ACK is delayed, new exclusive lease, orphan release.
-- A stale actor is fenced; a missing receipt is not a license to reassign.
do
    local now=1000; local r=rc(now,"old-world")
    local db={owner="A",rev=1,ledger=blank(now),cash=0}
    local event={state="pending",holder="A",receipt=r}
    local function commit(owner,rev,next,credit)
        if db.owner~=owner or db.rev~=rev then return false end
        db.ledger,db.rev,db.cash=next,rev+1,db.cash+(credit or 0)
        return true
    end
    local hold=assert(Policy.reserve(db.ledger,r,now))
    assert(commit("A",1,hold,0))
    local sale,why,credit=Policy.sell(db.ledger,r,now)
    assert(why=="paid" and credit==150)
    db.owner="B" -- new lease fencing before orphan handling
    assert(not commit("A",2,sale,credit),"stale writer credited after lease acquisition")
    local release=assert(Policy.orphans and Policy.orphans(db.ledger,now) or Policy.release(db.ledger,r,now))
    assert(commit("B",2,release,0))
    assert(db.cash==0)
    if Policy.orphans then
        assert(Policy.status(db.ledger,r)=="released")
        no("already_released",Policy.reserve(db.ledger,r,now))
        no("already_released",Policy.sell(db.ledger,r,now))
    else
        assert(not row(db.ledger,r))
        assert(Policy.reserve(db.ledger,r,now))
    end
    -- Exact token authority still must not let another process restore/reassign this event.
    assert(event.state=="pending" and event.holder=="A") -- intentionally frozen
    local fresh=rc(now,"new-process")
    assert(fresh~=r)
    db.ledger=assert(Policy.reserve(db.ledger,fresh,now))
    local next,_,cash=Policy.sell(db.ledger,fresh,now)
    assert(cash==150 and commit("B",3,next,cash) and db.cash==150)
    assert(event.state=="pending")
end
-- Inverse race: old sale actually committed before takeover. New owner sees
-- paid row: never release it, exact replay is zero, later tombstone may prune.
do
    local r=rc(1000,"sale-before-new-lease")
    local p=blank(1000);p=assert(Policy.reserve(p,r,1000))
    local q,why,cash=Policy.sell(p,r,1000)
    assert(q and why=="paid" and cash==150)
    no("not_reserved",Policy.release(q,r,1001))
    local next,_,again=Policy.sell(q,r,1001)
    assert(next and again==0)
    q=assert(Policy.prune(next,1600));assert(not row(q,r))
    no("missing_reservation",Policy.sell(q,r,1600))
    no("admission_closed",Policy.reserve(q,r,1600))
end
-- Prior receipt migration neither changes legacy completion nor credits. A
-- profile with previous raid credit waits exactly one rolling window.
do
    local old={["raid:old-z:4"]=true,["raid:old-a:2"]=true,quest=true}
    local p=assert(Policy.migrate(old,1000))
    assert(old.quest and old["raid:old-z:4"] and old["raid:old-a:2"] and p.firstReceipt=="raid:old-a:2")
    no("legacy_window",Policy.reserve(p,rc(1000,"new"),1149))
    assert(Policy.reserve(p,rc(1000,"new"),1150))
    assert(not Policy.canIssue(1000,true,3000) and not Policy.canIssue(1500,false,1499) and Policy.canIssue(1000,false,1150))
end
-- New released tombstones consume storage rows (not payout quota); repeated
-- release churn cannot grow unbounded and can temporarily exhaust ledger.
if Policy.orphans then
    local p=blank(1000)
    for i=1,Policy.maxRows do
        local r=rc(1000,"released-"..i)
        p=assert(Policy.reserve(p,r,1000));p=assert(Policy.release(p,r,1000))
        assert(Policy.status(p,r)=="released")
    end
    assert(#p.rows==Policy.maxRows and Policy.snapshot(p,1000).held==0)
    no("ledger_full",Policy.reserve(p,rc(1000,"overflow"),1000))
    p=assert(Policy.prune(p,1600));assert(#p.rows==0)
    no("admission_closed",Policy.reserve(p,rc(1000,"released-1"),1600))
end
if ${schema?'true':'false'} then
    -- Malformed freshly fabricated first-sale marker must not grant blueprint.
    local fake={version=2,clock=1000,firstReceipt=rc(9999,"future"),rows={}}
    assert(not Policy.valid(fake),"future firstReceipt accepted")
    fake.firstReceipt=rc(1000,"unpaid")
    assert(not Policy.valid(fake),"fresh absent firstReceipt accepted")
    fake.rows={{receipt=fake.firstReceipt,reservedAt=1000}}
    assert(not Policy.valid(fake),"held firstReceipt accepted as paid")
    local legacy={version=2,clock=1000,firstReceipt="raid:old:1",rows={}}
    assert(not Policy.valid(legacy),"legacy marker absent migration clock accepted")
end
return "PASS repeat pure boundaries: rolling hold, clock rollback, exact tombstone, migration, lease ownership model, cross-key limitation explicitly demonstrated"
`
const vm=await LuauState.createAsync()
try {
    const result=await vm.loadstring('local Policy=(function()\n'+source+'\nend)()\n'+checks,'repeat-policy-audit',true)()
    console.log(result.join(' '));assert(result.join(' ').includes('PASS'))
} finally {vm.destroy()}
