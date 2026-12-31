-- Local unpublished playtests never touch production profiles.
local Run=game:GetService("RunService")
local Http=game:GetService("HttpService")
local Profile=require(script.Parent.Profile)
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Chapter=require(game.ReplicatedStorage.Perigee.Chapter)
local Storage={}
local store
assert(Run:IsStudio(),"Workshop is a local Studio test")
-- No store is created in this place. All deliveries live for one play session.
local leases={}
local function update(key,transform)
    for n=1,3 do
        local ok,result=pcall(function() return store:UpdateAsync(key,transform) end)
        if ok then return result,false end
        warn("[Perigee] DataStore attempt",n)
        task.wait(n)
    end
    return nil,true -- transport failure, unlike a successful transform cancellation
end
function Storage.load(player)
    if not store then
        local p=Profile.new()
        p.credits=30000
        p.seen.lab,p.seen.jade,p.seen.echo,p.beacons,p.sail=true,true,true,#A.beacons,true
        p.chapter2.done={C01=true,C03=true}
        p.system=A.settlement.system
        p=Profile.read(p)
        assert(A.settlementAccess(p),"TEST SEED INVALID")
        Profile.port(p,"settlementBuy",1,os.time())
        assert(p.completed["settlement:level:1"]==true)
        p=Profile.read(p)
        assert(p.credits==23200 and not p.stationPilot,"Invalid local purchase")
        assert(p.settlementDistrict=="logistics" and not p.tycoon and p.ship==1 and A.cargo(p)==0,"Invalid workshop seed")
        return p,"session"
    end
    local key="u"..player.UserId
    -- A JobId is shared by all rejoins in this server. Fence each individual
    -- lease with a fresh identifier, including retries of this acquisition.
    local owner=Http:GenerateGUID(false)
    local record=update(key,function(old)
        if old and old.owner~=owner and (old.expires or 0)>os.time() then return nil end
        local p=Profile.read(old and old.data)
        if p.stationPilot and p.stationPilot.owner~=tostring(player.UserId) or p.tycoon and p.tycoon.owner~=tostring(player.UserId) then return nil end
        if A.raid and A.raid.repeatable and (not old or old.owner~=owner) then Profile.raidAcquireLease(p,os.time()) end
        return {owner=owner,expires=os.time()+180,data=p}
    end)
    if not record then
        local ok,latest=pcall(function() return store:GetAsync(key) end)
        if ok then record=latest end
    end
    -- Readback after an ambiguous acknowledgement must prove this exact
    -- acquisition, never another active pilot in the same server.
    if not record or record.owner~=owner or (record.expires or 0)<=os.time() then return nil end
    leases[player]={key=key,owner=owner,id=player.UserId}
    return record.data,"cloud"
end
-- One in-flight write per lease. A retried UpdateAsync reuses the same receipt.
local function write(lease,tx)
    local expected,nextProfile,receipt=tx.expected,tx.profile,tx.receipt
    local release,claim=tx.release,tx.claim
    local proposed,cancelled=false,false
    local record,transportFailed=update(lease.key,function(old)
        cancelled=false
        if not old then return nil end
        if old.receipt==receipt then proposed=true return old end
        if old.owner~=lease.owner or old.data.rev~=expected then return nil end
        if tx.productionTicket and not require(script.Parent.StationProduction).recheck(tx.productionTicket) then cancelled=true;return nil end
        if tx.tycoonTicket and not require(script.Parent.TycoonManual).recheck(tx.tycoonTicket) then cancelled=true;return nil end
        local before=old.data.postal or {step=0}
        local after=nextProfile.postal
        if before.mode and before.mode~=after.mode or before.branch and before.branch~=after.branch then return nil end
        local step=before.step or 0
        if claim and string.sub(claim,1,1)=="D" then
            if not old.data.chapter2.done.C10 or claim~="D"..(step+1) or after.step~=step+1 then return nil end
        elseif after.step~=step then return nil end
        if claim and (old.data.completed[claim] or (claim=="lights" and old.data.sail)) then return nil end
        if claim and string.sub(claim,1,5)=="find:" then
            local key=string.sub(claim,6)
            local current=nextProfile.survey
            local previousSurvey=old.data.survey
            if current.window~=A.window(os.time()) or not current.found[key] then return nil end
            if previousSurvey and previousSurvey.window==current.window and previousSurvey.found[key] then return nil end
        end
        local previous=old.data.chapter2
        if previous then
            if previous.rev>nextProfile.chapter2.rev then return nil end
            if previous.choice and previous.choice~=nextProfile.chapter2.choice then return nil end
            if claim and previous.done[claim] then return nil end
            for id in pairs(previous.done) do if not nextProfile.chapter2.done[id] then return nil end end
        end
        for id in pairs(old.data.completed) do
            if not nextProfile.completed[id] then return nil end
        end
        if old.data.sail and not nextProfile.sail then return nil end
        if old.data.version and nextProfile.version<old.data.version then return nil end
        if old.data.raidLedger and (not nextProfile.raidLedger or old.data.raidLedger.firstReceipt and old.data.raidLedger.firstReceipt~=nextProfile.raidLedger.firstReceipt) then return nil end
        local productionClaim=type(claim)=="string" and string.sub(claim,1,14)=="station:pilot:"
        if productionClaim and not tx.productionTicket then return nil end
        if old.data.stationPilot or nextProfile.stationPilot or tx.productionTicket then
            if not require(script.Parent.StationProduction).permits(old.data,nextProfile,lease.id,claim) then return nil end
        end
        local tycoonClaim=type(claim)=="string" and string.sub(claim,1,7)=="tycoon:"
        if tycoonClaim and not tx.tycoonTicket then return nil end
        if old.data.tycoon or nextProfile.tycoon or tx.tycoonTicket then
            if not require(script.Parent.TycoonManual).permits(old.data,nextProfile,lease.id,claim,tx.tycoonBefore,tx.tycoonTicket) then return nil end
        end
        -- A purchased district is immutable; only the same profile key may own its personal plot.
        if Profile.settlementDistrict(old.data.settlementDistrict) and old.data.settlementDistrict~=nextProfile.settlementDistrict then return nil end
        if claim and string.sub(claim,1,5)=="raid:" and
            (not Profile.raidReceipt(claim) or nextProfile.completed[claim]~=true or Profile.raidCount(nextProfile)>4) then return nil end
        if claim and string.sub(claim,1,11)=="settlement:" and
            (not nextProfile.completed[claim] or not Profile.settlementDistrict(nextProfile.settlementDistrict)) then return nil end
        proposed=true
        return {owner=release and "" or lease.owner,expires=release and 0 or os.time()+180,
            receipt=receipt,data=nextProfile}
    end)
    if not record then
        local ok,latest=pcall(function() return store:GetAsync(lease.key) end)
        if ok then record=latest end
    end
    return record,transportFailed or proposed,cancelled and not transportFailed
end

local function commit(lease,p,release,claim,productionTicket,tycoonTicket,tycoonBefore)
    local tx={expected=p.rev,profile=Profile.read(p),receipt=Http:GenerateGUID(false),release=release,claim=claim,productionTicket=productionTicket,tycoonTicket=tycoonTicket,tycoonBefore=tycoonBefore}
    tx.profile.rev=tx.expected+1
    local record,ambiguous,cancelled=write(lease,tx)
    if record and record.receipt==tx.receipt then
        p.rev=tx.profile.rev
        return true,tx
    end
    -- A routine autosave can have committed even if both responses were
    -- lost. Retain the immutable snapshot and receipt, not just its revision.
    -- A claim uses its own immutable candidate and three-way merge below.
    -- Do not retain a final release.
    if not release and not claim and (not record or
        (record.owner==lease.owner and record.data.rev==tx.expected)) then
        lease.pendingSave=tx
    end
    return false,tx,record,ambiguous,cancelled
end

local function reconcileSave(lease,p)
    local tx=lease.pendingSave
    if not tx then return true end
    if p.rev~=tx.expected then return false end
    -- One bounded replay of exactly the previous receipt. If confirmation
    -- is still unavailable, do not advance the revision or write new state.
    local record=write(lease,tx)
    if not record or record.receipt~=tx.receipt then return false end
    p.rev=tx.profile.rev
    lease.pendingSave=nil
    return true
end
-- A delayed claim is already durable only if its exact receipt is recovered.
-- Merge into a private copy first; overlapping non-additive changes are
-- deliberately refused, never overwritten with a stale candidate.
local function equal(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function mergeClaim(before,after,current,path)
    if equal(before,after) then return true,current end
    if equal(before,current) then return true,after end
    if type(before)=="number" and type(after)=="number" and type(current)=="number" then
        if path=="credits" then
            local value=current+after-before
            return value>=0,value
        end
        if string.sub(path,1,4)=="rep." then return true,math.clamp(current+after-before,-100,100) end
    end
    if type(before)=="table" and type(after)=="table" and type(current)=="table" and path~="lots" then
        local keys={}
        for k in pairs(before) do keys[k]=true end
        for k in pairs(after) do keys[k]=true end
        local merged=table.clone(current)
        for k in pairs(keys) do
            local ok,value=mergeClaim(before[k],after[k],current[k],path=="" and tostring(k) or path.."."..tostring(k))
            if not ok then return false end
            merged[k]=value
        end
        return true,merged
    end
    -- Overlapping changes, including completion flags already set locally,
    -- are not conflated with the committed claim. Fail closed.
    return false
end

local function reconcileClaim(lease,p)
    local pending=lease.pendingClaim
    if not pending then return true end
    local tx=pending.tx
    if p.rev~=tx.expected then return false end
    local record,_,cancelled=write(lease,tx)
    if cancelled and (tx.productionTicket or tx.tycoonTicket) then lease.pendingClaim=nil;return true end
    if not record or record.receipt~=tx.receipt or record.owner~=lease.owner or record.data.rev~=tx.profile.rev then return false end
    local ok,merged=mergeClaim(pending.before,tx.profile,Profile.read(p),"")
    if not ok then return false end
    table.clear(p)
    for k,v in pairs(merged) do p[k]=v end
    lease.pendingClaim=nil
    return true
end

function Storage.claimPending(player)
    local lease=leases[player]
    return lease~=nil and lease.pendingClaim~=nil
end

function Storage.resolveClaim(player,p,departure)
    local lease=leases[player]
    if not lease or not lease.pendingClaim then return true end
    if lease.busy or not departure and os.clock()<(lease.claimRetryAt or 0) then return false end
    lease.claimRetryAt=os.clock()+2
    lease.busy=true
    local ok,saved=pcall(reconcileClaim,lease,p)
    lease.busy=false
    return ok and saved
end

function Storage.save(player,p,release,deadline)
    local lease=leases[player]
    if not lease then return not store end
    if not release and lease.busy then return true end
    while lease.busy do
        if deadline and os.clock()>=deadline then return false end
        task.wait(.1)
    end
    if leases[player]~=lease then return false end
    lease.busy=true
    local ok,saved=pcall(function()
        if not reconcileClaim(lease,p) or not reconcileSave(lease,p) then return false end
        -- Snapshot current state only after the old receipt is confirmed:
        -- damage, credits and progress acquired since that snapshot survive.
        return commit(lease,p,release)
    end)
    lease.busy=false
    if release then leases[player]=nil end
    return ok and saved
end
-- Commissioning is a zero-credit claim, not a reward or generic port grant.
function Storage.stationCommission(player,p,ticket)
    if not A.settlement or not A.settlement.production or type(ticket)~="table" or ticket.id~=player.UserId or ticket.profile~=p then return "rejected" end
    local Production=require(script.Parent.StationProduction)
    if not store then
        local candidate=Profile.read(p)
        local claim=Production.stage(ticket,candidate)
        if not claim then return "rejected" end
        candidate.version=math.max(candidate.version,4)
        if not Production.permits(p,candidate,player.UserId,claim) then return "rejected" end
        p.stationPilot=candidate.stationPilot;p.version=candidate.version;p.rev+=1
        return "committed"
    end
    local lease=leases[player]
    if not lease or lease.id~=player.UserId or lease.busy or lease.pendingClaim then return "retry" end
    lease.busy=true
    if lease.pendingSave then
        local ok,saved=pcall(reconcileSave,lease,p)
        if not ok or not saved then lease.busy=false;return "retry" end
    end
    local ok,before,candidate=pcall(function() return Profile.read(p),Profile.read(p) end)
    local staged,claim=pcall(function() return ok and Production.stage(ticket,candidate) end)
    if not staged or not claim then lease.busy=false;return "rejected" end
    candidate.version=math.max(candidate.version,4)
    if candidate.credits~=before.credits or candidate.ore~=before.ore or candidate.cells~=before.cells or candidate.silk~=before.silk or not Production.permits(before,candidate,player.UserId,claim) then lease.busy=false;return "rejected" end
    local success,saved,tx,record,ambiguous,cancelled=pcall(commit,lease,candidate,false,claim,ticket)
    local status="pending"
    if success and saved then
        local mergeRun,mergedOK,merged=pcall(function()return mergeClaim(before,candidate,Profile.read(p),"")end)
        if mergeRun and mergedOK then table.clear(p);for k,v in pairs(merged) do p[k]=v end;status="committed"
        elseif tx then lease.pendingClaim={tx=tx,before=before} end
    elseif success and tx then
        if cancelled then status="rejected"
        elseif ambiguous and (not record or record.owner==lease.owner and record.data.rev==tx.expected) then lease.pendingClaim={tx=tx,before=before}
        elseif not ambiguous then status="rejected" end
    end
    lease.busy=false
    return status
end

-- Studio session-only paid cabin. Never send this through the live DataStore
-- path, never upgrade a legacy fleet schema or create an active carrier.
function Storage.cabin(player,p,ticket)
    if store or type(ticket)~="table" or ticket.profile~=p or type(ticket.pilot)~="table" or ticket.pilot.id~=player.UserId or ticket.player~=player then return "rejected" end
    local Console=require(script.Parent.StationBulkConsole)
    if not Console.consume(ticket,"hire") then return "rejected" end
    local candidate=Profile.read(p)
    if not Profile.hireCabin(candidate,player.UserId) then return "rejected" end
    candidate.rev=p.rev+1
    local confirmed=Profile.read(candidate)
    if not Profile.cabin(confirmed,player.UserId) or confirmed.credits~=p.credits-Profile.cabinPrice then return "rejected" end
    table.clear(p);for k,v in pairs(confirmed) do p[k]=v end
    return "committed"
end

-- Manual-only tycoon: one profile key, exact opaque ticket, no client receipt.
function Storage.tycoon(player,p,ticket)
    local cfg=A.settlement
    if not cfg or not cfg.tycoon or type(ticket)~="table" or ticket.id~=player.UserId or ticket.profile~=p then return "rejected" end
    local Manual=require(script.Parent.TycoonManual)
    if not store then
        local before,candidate=Profile.read(p),Profile.read(p)
        local claim=Manual.stage(ticket,candidate,before);if not claim then return "rejected" end
        candidate.rev=before.rev+1
        if not Manual.permits(before,candidate,player.UserId,claim,before,ticket) then return "rejected" end
        table.clear(p);for k,v in pairs(candidate) do p[k]=v end;return "committed"
    end
    local lease=leases[player]
    if not lease or lease.id~=player.UserId or lease.busy or lease.pendingClaim then return "retry" end
    lease.busy=true
    if lease.pendingSave then
        local ok,saved=pcall(reconcileSave,lease,p)
        if not ok or not saved then lease.busy=false;return "retry" end
    end
    local ok,before,candidate=pcall(function()return Profile.read(p),Profile.read(p)end)
    local staged,claim=pcall(function()return ok and Manual.stage(ticket,candidate,before)end)
    if not staged or not claim then lease.busy=false;return "rejected" end
    local success,saved,tx,record,ambiguous,cancelled=pcall(commit,lease,candidate,false,claim,nil,ticket,before)
    local status="pending"
    if success and saved then
        local mergeRun,mergedOK,merged=pcall(function()return mergeClaim(before,candidate,Profile.read(p),"")end)
        if mergeRun and mergedOK then table.clear(p);for k,v in pairs(merged) do p[k]=v end;status="committed"
        elseif tx then lease.pendingClaim={tx=tx,before=before} end
    elseif success and tx then
        if cancelled then status="rejected"
        elseif ambiguous and (not record or record.owner==lease.owner and record.data.rev==tx.expected) then lease.pendingClaim={tx=tx,before=before}
        elseif not ambiguous then status="rejected" end
    end
    lease.busy=false;return status
end

-- Repeat raid operations share the existing immutable profile claim/lease path.
-- Only a trusted World callback can invoke this (never a RemoteEvent command).
function Storage.raidTransition(player,p,op,receipt,mode)
    if not (A.raid and A.raid.repeatable) or op=="reserve" and mode~="space" or op=="sell" and mode~="dock" then return "rejected" end
    local expected=op=="reserve" and "reserved" or op=="sell" and "paid" or op=="release" and "released"
    if not expected then return "rejected" end
    if Profile.raidRepeatStatus(p,receipt)==expected then return "committed" end
    if not store then return Profile.raidRepeatTransition(p,op,receipt,os.time()) and "committed" or "rejected" end
    local lease=leases[player]
    if not lease then return "rejected" end
    if lease.busy or lease.pendingClaim then return "retry" end
    lease.busy=true
    if lease.pendingSave then
        local ok,saved=pcall(reconcileSave,lease,p)
        if not ok or not saved then lease.busy=false;return "retry" end
    end
    local ok,before,candidate=pcall(function() return Profile.read(p),Profile.read(p) end)
    if not ok or not Profile.raidRepeatTransition(candidate,op,receipt,os.time()) then lease.busy=false;return "rejected" end
    if Profile.raidRepeatStatus(candidate,receipt)~=expected or candidate.credits-before.credits~=(op=="sell" and 150 or 0) then lease.busy=false;return "rejected" end
    local success,saved,tx,record,ambiguous=pcall(commit,lease,candidate,false,"raid2-op:"..op..":"..receipt)
    local status="pending"
    if success and saved then
        local mergeRun,mergedOK,merged=pcall(function() return mergeClaim(before,candidate,Profile.read(p),"") end)
        if mergeRun and mergedOK then table.clear(p);for k,v in pairs(merged) do p[k]=v end;status="committed" end
    elseif success and tx then
        if ambiguous and (not record or record.owner==lease.owner and record.data.rev==tx.expected) then
            lease.pendingClaim={tx=tx,before=before}
        elseif not ambiguous then status="rejected" end
    end
    lease.busy=false
    return status
end

-- Trusted World reserves one event token before calling this. The immutable receipt and
-- 150 virtual credits are one profile UpdateAsync; a server restart never reissues the event GUID.
function Storage.raidSale(player,p,receipt,mode)
    if A.raid and A.raid.repeatable then return "rejected" end
    if mode~="dock" or not Profile.raidAccess(p) or not Profile.raidReceipt(receipt) then return "rejected" end
    if p.completed[receipt] then return "committed" end
    if not Profile.raidCanCredit(p,receipt) then return "rejected" end
    if not store then return Profile.raidCredit(p,receipt) and "committed" or "rejected" end
    local lease=leases[player]
    if not lease or lease.busy or lease.pendingClaim then return "retry" end
    lease.busy=true
    if lease.pendingSave then
        local ok,saved=pcall(reconcileSave,lease,p)
        if not ok or not saved then lease.busy=false; return "retry" end
    end
    local ok,before,candidate=pcall(function() return Profile.read(p),Profile.read(p) end)
    if not ok or not Profile.raidCredit(candidate,receipt) then lease.busy=false; return "rejected" end
    local credit=require(game.ReplicatedStorage.Perigee.PilotRaidRules).containerPrice
    if candidate.credits-before.credits~=credit or not candidate.completed[receipt] then lease.busy=false; return "rejected" end
    local success,saved,tx,record,ambiguous=pcall(commit,lease,candidate,false,receipt)
    local status="pending" -- unexpected exception after reservation: freeze, never guess a rollback
    if success and saved then
        p.rev=candidate.rev; p.completed[receipt]=true; p.credits+=credit
        status="committed"
    elseif success and tx then
        if ambiguous and (not record or record.owner==lease.owner and record.data.rev==tx.expected) then
            lease.pendingClaim={tx=tx,before=before}
        elseif not ambiguous and record and record.owner==lease.owner and record.data.rev==tx.expected and not record.data.completed[receipt] then
            status="rejected"
        end -- conflicting/newer owner or revision is uncertain; a rejoin may prove the same receipt
    end
    lease.busy=false
    return status
end
function Storage.port(player,p,cmd,index,mode,pos)
    -- Do not execute an action based on a stale pre-claim profile. This
    -- includes ordinary market operations and automatic world interactions.
    if Storage.claimPending(player) then
        if Storage.resolveClaim(player,p) then return "Сохранение восстановлено. Повторите действие." end
        return "Награда не подтверждена. Повторите позднее или войдите заново."
    end
    local stationAction=cmd=="settlementBuy" or cmd=="settlementStage" or cmd=="settlementProject"
    if A.raid and p.system==A.raid.system then return end
    if A.settlement and p.system==A.settlement.system and not stationAction then return end
    if stationAction and (not Profile.settlementAccess(p) or (cmd=="settlementProject" and mode~="space" or cmd~="settlementProject" and mode~="dock")) then return end
    local Rules=stationAction and require(game.ReplicatedStorage.Perigee.SettlementRules)
    local stationTarget=cmd=="settlementBuy" and 1 or index
    local pricedAt=os.time() -- one authoritative market quote for claim and execution
    local function apply(profile)
        if cmd=="settlementProject" then return Profile.settlementProject(profile,index,mode,pos) end
        if cmd=="archive" then return Profile.archiveClaim(profile,index,mode,pos) end
        if cmd=="rare" then return Profile.encounter(profile,index,mode,pos) end
        if cmd=="find" then return Profile.find(profile,index,mode,pos,os.time()) end
        if cmd=="postal" then return Chapter.deliver(profile,mode,pos,index) end
        if cmd=="ward" then return Chapter.perform(profile,mode,pos,index) end
        return Profile.port(profile,cmd,index,pricedAt)
    end
    local claim
    if stationAction then
        local row=cmd=="settlementProject" and Rules.projects[index] or cmd~="settlementProject" and Rules.levels[stationTarget]
        if not row then return end
        claim=row.receipt
    elseif cmd=="archive" then
        local row=A.archiveTrail[index]
        if not row or A.archiveAt(p,mode,pos)~=row then return end
        claim=A.archiveKey(row)
    elseif cmd=="faction" then
        local row=A.factionContracts[index]
        if mode~="dock" or not row then return end
        claim=A.factionKey(row)
    elseif cmd=="rare" then
        local row=A.rareEvents[index]
        if not A.rareDelivery(row,p,mode,pos) then return end
        claim="rare:"..row.id
    elseif cmd=="find" then
        local row=A.signals[index]
        if mode~="space" or not row then return end
        claim="find:"..row.id
    elseif cmd=="postal" then
        local row=Chapter.delivery(p)
        if not row or math.floor(index/10)~=p.postal.step+1 then return end
        claim=row.id
    elseif cmd=="ward" then
        local row=Chapter.list[math.floor(index/10)]
        if not row then return end
        claim=row.id
    elseif cmd=="sellGoods" and A.marketIndex(p,index,pricedAt,true)==3 and p.system=="nacre" and Chapter.active(p,Chapter.byId.C05) then
        claim="C05"
    elseif cmd=="report" then claim="lights"
    elseif cmd=="record" then claim="return_log"
    elseif cmd=="job" and index==p.job and A.jobs[index] and p.progress>=A.jobs[index].goal then
        claim=A.jobs[index].id
    elseif cmd=="mail" and p.mail and p.system=="thalas" then claim="mail" end
    if not store or not claim then return apply(p) end
    local lease=leases[player]
    if not lease or lease.busy then return "Идёт сохранение. Повторите сдачу через секунду." end
    if lease.pendingSave then
        lease.busy=true
        local ok,saved=pcall(reconcileSave,lease,p)
        lease.busy=false
        if not ok or not saved then return "Сохранение не подтверждено. Повторите позднее." end
    end
    local before=Profile.read(p)
    local candidate=Profile.read(p)
    local message=apply(candidate)
    if stationAction then
        -- Paid claims decrease credits; ordinary reward predicates would skip their durable commit.
        if not message or not candidate.completed[claim] or p.completed[claim] then return message end
        local price=cmd=="settlementProject" and 0 or Rules.levels[stationTarget].price
        if p.credits-candidate.credits~=price or not Profile.settlementDistrict(candidate.settlementDistrict) then return "Заявка поселения отклонена" end
    elseif cmd=="find" then
        if not message or not candidate.survey.found[A.signals[index].id] or
            (p.survey.window==candidate.survey.window and p.survey.found[A.signals[index].id]) then return message end
    elseif cmd=="faction" then
        -- A trophy can award reputation without credits. Its new completed
        -- receipt, not a balance increase, is the authoritative transaction.
        if not message or not candidate.completed[claim] or p.completed[claim] then return message end
    elseif candidate.credits<=p.credits and candidate.chapter2.rev==p.chapter2.rev and candidate.postal.step==p.postal.step then return message end
    lease.busy=true
    local ok,saved,tx,record,ambiguous=pcall(commit,lease,candidate,false,claim)
    if ok and saved then
        if cmd=="settlementProject" then
            -- Project may finish in space. Preserve other live progression while the write yielded.
            p.rev=candidate.rev
            p.completed[claim]=true
        elseif cmd=="archive" then
            local row=A.archiveTrail[index]
            p.rev=candidate.rev
            p.completed[A.archiveKey(row)]=true
            p.credits+=row.reward
        elseif cmd=="rare" then
            local row=A.rareEvents[index]
            p.rev=candidate.rev
            p.completed["rare:"..row.id]=true
            p.credits+=row.reward
        elseif cmd=="find" then
            local row=A.signals[index]
            local prior=p.survey.window==candidate.survey.window and p.survey.paid or 0
            p.credits+=candidate.survey.paid-prior
            p.rev,p.survey,p.relic=candidate.rev,candidate.survey,candidate.relic
            p.seen[row.id]=true
        elseif cmd=="postal" then
            p.rev,p.postal=candidate.rev,candidate.postal
            p.credits=mode=="dock" and candidate.credits or p.credits+Chapter.post[p.postal.step].reward
        elseif cmd=="ward" and mode=="space" then
            p.rev,p.chapter2=candidate.rev,candidate.chapter2
            local row=Chapter.list[math.floor(index/10)]
            if candidate.chapter2.done[row.id] then
                p.credits+=row.reward
                if row.id=="C06" then Profile.rep(p,"Дозор",1) end
            end
        else
            table.clear(p)
            for k,v in pairs(candidate) do p[k]=v end
        end
    else
        local uncertain=if stationAction then ambiguous and (not record or record.owner==lease.owner and record.data.rev==tx.expected) else not record
        if ok and tx and uncertain then
            -- A previous-revision read can be stale after a paid commit. Retain the immutable station receipt;
            -- a retry of the same candidate is safe even if no write happened. Never invent another debit.
            lease.pendingClaim={tx=tx,before=before}
        end
        message=stationAction and "Заявка поселения не подтверждена. Не повторяйте до восстановления." or "Выплата не подтверждена. Проверьте журнал после входа."
    end
    lease.busy=false
    return message
end
return Storage
