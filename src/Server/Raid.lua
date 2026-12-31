-- Server-owned first-raid prototype. One ephemeral GUID event per server world;
-- only its four virtual containers can change hands. No purchased asset or PvP kill payout.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Rules=require(game.ReplicatedStorage.Perigee.PilotRaidRules)
local Profile=require(script.Parent.Profile)
local Raid={}
local V=Vector3.new
local cfg=A.raid
local Repeat=cfg and cfg.repeatable and require(game.ReplicatedStorage.Perigee.RaidRepeatPolicy) or nil
local spec={raid=true,name="Кильватер",hull=5,variant=1,hp=240,shield=90,armor=60,speed=95}
local function live(w,s)
    return s and s.world==w and w.players[s.id]==s and s.hp>0 and s.p.system==w.system.id
end
function Raid.isWorld(w) return cfg and cfg.enabled and w.system.id==cfg.system end
function Raid.entryNear(w,s)
    return cfg and cfg.enabled and w.system.id=="nacre" and live(w,s) and s.mode=="space" and (s.pos-cfg.entry.pos).Magnitude<=cfg.entry.radius
end
function Raid.entryReady(w,s)
    return Raid.entryNear(w,s) and A.raidAccess(s.p) and not s.nav and s.vel.Magnitude<=A.surveySpeed and w.time>=s.nextJump
end
local function active(w,s)
    return Raid.isWorld(w) and cfg.arena.enabled and w.raid and w.raid.id and live(w,s) and A.raidAccess(s.p)
end
local function staging(w,s)
    return active(w,s) and s.mode=="space" and not s.nav and s.vel.Magnitude<=A.surveySpeed
        and (s.pos-cfg.arena.staging).Magnitude<=cfg.arena.stagingR and A.protected(w.system,s.pos)
end
local function inDock(w,s) return active(w,s) and s.mode=="dock" and A.protected(w.system,s.pos) end
function Raid.canJoin(w,s) return staging(w,s) and not s.raidOptIn end
function Raid.canLeave(w,s) return (staging(w,s) or inDock(w,s)) and s.raidOptIn end
function Raid.canContest(w,s)
    return active(w,s) and s.mode=="space" and s.raidOptIn==true and s.raidHolder~=nil and A.pvpSector(w.system,s.pos)==cfg.arena
end
function Raid.canFight(w,s,e)
    return Raid.canContest(w,s) and w.raid.npc==e and e.hp>0 and (not Repeat or not w.raid.issuedAt or os.time()>=w.raid.issuedAt)
end
local function newEvent(w,previous)
    if not Raid.isWorld(w) then return end
    local ok,id=pcall(function() return game:GetService("HttpService"):GenerateGUID(false) end)
    -- A new process never recreates this GUID. If identity cannot be made, close the event.
    if not ok or not Rules.containerId(id,1) then w.raid={failed=true}; return end
    local e={id=previous and previous.npc.id or #w.enemies+1,spec=spec,hp=0,shield=0,armor=0,pos=cfg.convoy.route[1],dir=Vector3.zAxis,vel=Vector3.zero}
    w.enemies[e.id]=e
    w.raid={id=id,npc=e,sequence=previous and previous.sequence or 0,markers={},pending={},expired={},spawned=false,retired=false,lastIssue=previous and previous.issuedAt}
    if previous then for _,pilot in pairs(w.players) do if pilot.target==e.id then pilot.target,pilot.track,pilot.lock=nil,false,0 end end end
end
function Raid.init(w) newEvent(w,nil) end
local function countHeld(r,holder)
    local n=0
    if r.state and holder then for _,box in ipairs(r.state.containers) do if box.state=="held" and box.holder==holder then n+=1 end end end
    return n
end
local function ordinal(r,token)
    for i,box in ipairs(r.state.containers) do if box.id==token then return i end end
end
local function dropPoint(w,pos,index)
    local center=cfg.arena.pos
    local offset=({V(-24,0,0),V(24,0,0),V(0,0,-24),V(0,0,24)})[index]
    local delta=pos+offset-center
    local radius=cfg.arena.r-cfg.loot.clampMargin
    local p=delta.Magnitude>radius and center+delta.Unit*radius or pos+offset
    if A.pvpSector(w.system,p)~=cfg.arena then p=w.raid.origin end
    return p
end
local function releaseOne(w,index,holder,pos)
    local r=w.raid
    local box=r.state.containers[index]
    local next=Rules.release(r.state,box.id,holder)
    if next then r.state=next; r.markers[index]=dropPoint(w,pos,index) end
end
local function admission(r)
    local now=os.time()
    return Repeat and r.issuedAt~=nil and now>=r.issuedAt and now-r.issuedAt<Repeat.admission
end
local function receiptV2(r,i) return Repeat.receipt(r.issuedAt,r.id,i) end
local function markRelease(r,i,s,position)
    local pending=r.pending[i]
    if pending then if not pending.releaseAt then pending.releaseAt=position end;return end
    r.pending[i]={op="release",holder=s.raidHolder,account=s.id,actor=s,receipt=receiptV2(r,i),releaseAt=position,queued=true}
end
local function releaseRepeat(w,s,drop)
    local r=w.raid
    if not r or not r.state or not s.raidHolder then return end
    local position=drop and s.pos or r.origin
    if not position then return end
    for i,box in ipairs(r.state.containers) do
        local pending=r.pending[i]
        if pending and pending.holder==s.raidHolder or box.state=="held" and box.holder==s.raidHolder then markRelease(r,i,s,position) end
    end
end
local function tokenRelease(w,i,pending)
    local r=w.raid;local box=r.state.containers[i]
    if box.state~="held" and box.state~="available" then return end
    -- A failed reserve never possessed the marker. It retains its exact
    -- already-offset location; only a genuinely held token gets a new drop.
    local marker=pending.markerPos
    if box.state=="held" then
        local next=Rules.release(r.state,box.id,pending.holder)
        if not next then return end
        r.state=next
        marker=dropPoint(w,pending.releaseAt or r.origin,i)
    end
    r.pending[i]=nil
    if admission(r) then r.markers[i]=marker or dropPoint(w,r.origin,i) else r.expired[i]=true;r.markers[i]=nil end
end
local function tokenPaid(w,i,pending)
    local r=w.raid;local box=r.state.containers[i]
    if box.state~="held" then return end -- never sell an unclaimed token
    local next=Rules.sell(r.state,box.id,pending.holder)
    if next then r.state=next;r.pending[i]=nil;r.markers[i]=nil end
end
local function repeatStatus(w,pending)
    local current=w.players[pending.account]
    -- A replacement lease may have paid or released this receipt. Never use
    -- an old local reserved row instead of a current authoritative tombstone.
    if current and current~=pending.actor then return Profile.raidRepeatStatus(current.p,pending.receipt) end
    return Profile.raidRepeatStatus(pending.actor.p,pending.receipt)
end
local function settleRepeat(w,i,pending)
    local r=w.raid
    if r.pending[i]~=pending or pending.running then return end
    local status=repeatStatus(w,pending)
    if status=="paid" then tokenPaid(w,i,pending);return end
    if status=="released" then tokenRelease(w,i,pending);return end
    if pending.op=="reserve" and status=="reserved" then
        local actor=pending.actor
        local box=r.state.containers[i]
        local next=Rules.claim(r.state,box.id,pending.holder)
        if not next then return end
        r.state=next;r.markers[i]=nil
        if pending.releaseAt or not Raid.canContest(w,actor) or actor.raidHolder~=pending.holder then
            pending.op="release";pending.releaseAt=pending.releaseAt or r.origin;pending.queued=true
        else r.pending[i]=nil;w:note(actor,"Контейнер принят  /  H к станции") end
    end
end
local function invokeRepeat(w,i,pending)
    local r=w.raid
    if r.pending[i]~=pending or pending.running then return end
    local actor=pending.actor
    if actor.saving then pending.queued=true;pending.retryAt=os.time()+1;return end
    local op=pending.op
    pending.queued=nil;pending.running=true;actor.saving=true
    local ok,status=pcall(function()
        if actor.raidTxn then return actor.raidTxn(op,pending.receipt) end
        if actor.storage=="session" then return Profile.raidRepeatTransition(actor.p,op,pending.receipt,os.time()) and "committed" or "rejected" end
        return "rejected"
    end)
    actor.saving=nil;pending.running=nil
    if w.raid~=r or r.pending[i]~=pending then return end
    settleRepeat(w,i,pending)
    if r.pending[i]~=pending or pending.op~=op then return end
    if ok and (status=="retry" or status=="rejected") then
        if op=="reserve" then tokenRelease(w,i,pending)
        elseif op=="sell" then
            r.pending[i]=nil
            if pending.releaseAt then r.pending[i]={op="release",holder=pending.holder,account=pending.account,actor=actor,receipt=pending.receipt,releaseAt=pending.releaseAt,queued=true} end
        elseif status=="retry" then pending.queued=true;pending.retryAt=os.time()+2
        else pending.frozen=true end
    else pending.frozen=true end -- unknown ACK: retain exact token, never restore it
end
function Raid.flushDeparture(w,s)
    if not Repeat or not w.raid then return end
    for i,pending in pairs(w.raid.pending) do
        if pending.actor==s then
            settleRepeat(w,i,pending)
            if w.raid.pending[i]==pending and pending.op=="release" and pending.queued and not pending.running then invokeRepeat(w,i,pending) end
        end
    end
end
local function releaseHeld(w,s,drop)
    if Repeat then releaseRepeat(w,s,drop);return end
    local r=w.raid
    if not r or not r.state or not s.raidHolder then return end
    local holder=s.raidHolder
    for i,box in ipairs(r.state.containers) do
        if box.state=="held" and box.holder==holder and not r.pending[i] and s.p.completed[Rules.receipt(r.id,i)] then
            local next=Rules.sell(r.state,box.id,holder)
            if next then r.state=next; r.markers[i]=nil end
        end
    end
    local position=drop and s.pos or r.origin
    if not position then return end
    local reserved=false
    for i,pending in pairs(r.pending) do
        if pending.holder==holder then
            reserved=true
            -- Preserve the first authoritative release request; a duplicate death/rejoin cannot move it.
            if not pending.releaseAt then pending.releaseAt=position end
        end
    end
    if reserved then
        -- Other held tokens can release in this synchronous section; reserved ones stay frozen.
        for i,box in ipairs(r.state.containers) do
            if box.state=="held" and box.holder==holder and not r.pending[i] then releaseOne(w,i,holder,position) end
        end
    else
        local next,result=Rules.releaseAll(r.state,holder)
        if next then
            r.state=next
            for _,token in ipairs(result.releasedIds) do local i=ordinal(r,token);r.markers[i]=dropPoint(w,position,i) end
        end
    end
end
function Raid.leave(w,s)
    if Raid.isWorld(w) then releaseHeld(w,s,false) end
    s.raidOptIn,s.raidHolder=nil,nil
end
function Raid.pvpDefeat(w,s)
    if Raid.isWorld(w) and s.raidOptIn and A.pvpSector(w.system,s.pos)==cfg.arena then releaseHeld(w,s,true) end
    s.raidOptIn,s.raidHolder=nil,nil
end
function Raid.down(w,s) Raid.leave(w,s) end
function Raid.changeConsent(w,s,arg)
    if arg==1 and Raid.canJoin(w,s) then
        w.raid.sequence+=1
        s.raidHolder=tostring(s.id)..":"..w.raid.sequence
        s.raidOptIn=true
        s.pvpTarget=nil
        w:note(s,"Первый рейд  /  участие подтверждено")
    elseif arg==2 and Raid.canLeave(w,s) then
        Raid.leave(w,s); s.pvpTarget=nil
        w:note(s,"Участие прекращено  /  несданные контейнеры возвращены")
    end
end
local function confirmed(w,i,pending)
    local r=w.raid
    if r.pending[i]~=pending then return end
    local actor=pending.actor
    local current=w.players[pending.account]
    if not ((actor.p.completed and actor.p.completed[pending.receipt]) or (current and current.p.completed[pending.receipt])) then return end
    -- Other token transitions may have advanced the revision while the wallet yielded.
    -- Recompute only this still-reserved held row, never assign a stale whole-event proposal.
    local next,receipt=Rules.sell(r.state,r.state.containers[i].id,pending.holder)
    if not next or receipt.receipt~=pending.receipt then return end -- freeze inconsistent reservation
    r.state=next; r.pending[i]=nil; r.markers[i]=nil
end
function Raid.sell(w,s,index)
    local r=w.raid
    if not inDock(w,s) or not r.state or not s.raidHolder or r.pending[index] then return end
    local box=r.state.containers[index]
    if not box or box.state~="held" or box.holder~=s.raidHolder then return end
    if Repeat then
        local receipt=receiptV2(r,index)
        for _,pending in pairs(r.pending) do if pending.account==s.id then return end end
        if Profile.raidRepeatStatus(s.p,receipt)~="reserved" then return end
        local pending={op="sell",holder=s.raidHolder,account=s.id,actor=s,receipt=receipt}
        r.pending[index]=pending;invokeRepeat(w,index,pending);return
    end
    local proposed,outcome=Rules.sell(r.state,box.id,s.raidHolder)
    if not proposed then return end
    if s.p.completed[outcome.receipt] then r.state=proposed; r.markers[index]=nil; return end
    if not Profile.raidCanCredit(s.p,outcome.receipt) then return end
    local pending={holder=s.raidHolder,account=s.id,actor=s,receipt=outcome.receipt}
    r.pending[index]=pending -- reserve before any yield
    s.saving=true
    local ok,status=pcall(function()
        if s.raidPort then return s.raidPort(pending.receipt) end
        if s.storage=="session" then return Profile.raidCredit(s.p,pending.receipt) and "committed" or "rejected" end
        return "rejected"
    end)
    s.saving=nil
    if ok and status=="committed" then
        confirmed(w,index,pending)
    elseif ok and (status=="rejected" or status=="retry") then
        r.pending[index]=nil
        if pending.releaseAt then releaseOne(w,index,pending.holder,pending.releaseAt) end
    end -- transport ambiguity and unknown responses leave this exact token frozen
    if w.players[s.id]==s and s.world==w then
        if not r.pending[index] and r.state.containers[index].state=="sold" then w:note(s,"Контейнер сдан  /  +"..Rules.containerPrice.." кр.")
        elseif r.pending[index] then w:note(s,"Сдача не подтверждена  /  контейнер заморожен")
        else w:note(s,"Сдача пока недоступна  /  повторите позднее") end
    end
end
function Raid.pick(w,s,index)
    local r=w.raid
    if not Raid.canContest(w,s) or not r.state or r.pending[index] or (not Repeat and (s.p.raidLedger~=nil or Profile.raidCount(s.p)>=Rules.containerCount))
        or countHeld(r,s.raidHolder)>=1 or s.nav or s.vel.Magnitude>cfg.loot.speed then return false end
    local box,pos=r.state.containers[index],r.markers[index]
    if not box or not pos or (s.pos-pos).Magnitude>cfg.loot.pickupRadius then return false end
    if Repeat then
        local quota=Profile.raidRepeatSnapshot(s.p,os.time())
        if not admission(r) or not quota or quota.remaining<=0 or quota.clockBlocked or quota.rows>=Repeat.maxRows or s.saving or s.claimPending and s.claimPending() then return false end
        for _,pending in pairs(r.pending) do if pending.account==s.id then return false end end
        local receipt=receiptV2(r,index)
        if Profile.raidRepeatStatus(s.p,receipt)~=nil then return false end
        local pending={op="reserve",holder=s.raidHolder,account=s.id,actor=s,receipt=receipt,releaseAt=nil,markerPos=pos}
        r.pending[index]=pending;r.markers[index]=nil
        invokeRepeat(w,index,pending)
        return true
    end
    local next=Rules.claim(r.state,box.id,s.raidHolder)
    if not next then return false end
    r.state=next; r.markers[index]=nil
    w:note(s,"Контейнер принят  /  H к Шкале")
    return true
end
function Raid.pickNearest(w,s)
    local r=w.raid
    if not r or not r.state then return false end
    local index,best
    for i,pos in pairs(r.markers) do
        local distance=(s.pos-pos).Magnitude
        if (not best or distance<best or distance==best and i<index) and distance<=cfg.loot.pickupRadius then index,best=i,distance end
    end
    if index then
          if not Raid.pick(w,s,index) then w:note(s,Repeat and "Подбор недоступен  /  проверьте согласие, слот и лимит" or "Подбор недоступен  /  согласие, остановка, свободный слот и лимит первого рейда") end
        return true
    end
    return false
end
function Raid.finish(w,e)
    local r=w.raid
    if not r or r.npc~=e or r.state or r.retired or not r.spawned or e.hp>0 then return end
    if Repeat and not admission(r) then r.retired=true;return end
    local state=Rules.spawn(r.id,r.state)
    if not state then r.retired=true; return end
    local origin=A.pvpSector(w.system,e.pos)==cfg.arena and e.pos or cfg.convoy.route[1]
    if A.pvpSector(w.system,origin)~=cfg.arena then r.retired=true; return end
    r.state=state; r.origin=origin
    for i=1,Rules.containerCount do r.markers[i]=dropPoint(w,r.origin,i) end
    w:effect("boom",e.pos,e.pos)
    for _,s in pairs(w.players) do
        if s.target==e.id then s.target,s.track,s.lock=nil,false,0 end
        if Raid.canContest(w,s) then w:note(s,"Кильватер остановлен  /  четыре контейнера, без выплаты за уничтожение") end
    end
end
local function spawn(w,r)
    local demand=false
    for _,s in pairs(w.players) do if s.raidOptIn and (staging(w,s) or Raid.canContest(w,s)) then demand=true;break end end
    if not demand then return end
    if Repeat and not Repeat.canIssue(r.lastIssue,false,os.time()) then return end
    for i,pos in ipairs(cfg.convoy.route) do
        local clear=true
        for _,s in pairs(w.players) do if s.mode=="space" and (s.pos-pos).Magnitude<cfg.convoy.spawnDistance then clear=false;break end end
        if not clear then continue end
        local e=r.npc
        e.pos,e.previous,e.vel=pos,pos,Vector3.zero
        e.hp,e.shield,e.armor=spec.hp,spec.shield,spec.armor
        r.waypoint=i%#cfg.convoy.route+1
        e.dir=(cfg.convoy.route[r.waypoint]-pos).Unit
        e.state="Рейд  /  Кильватер"
        r.spawned=true
        if Repeat then r.issuedAt=os.time() end
        return
    end
end
function Raid.step(w,dt)
    local r=w.raid
    if not r or not r.id then return end
    if Repeat then
        for i,pending in pairs(r.pending) do
            settleRepeat(w,i,pending)
            if r.pending[i]==pending and pending.queued and not pending.running and not pending.scheduled and os.time()>=(pending.retryAt or 0) then
                pending.scheduled=true
                task.defer(function()
                    pending.scheduled=nil
                    if w.raid==r and r.pending[i]==pending and pending.queued then invokeRepeat(w,i,pending) end
                end)
            end
            -- After admission closes an offline unresolved token may be
            -- permanently retired, NEVER re-exposed. Wallet receipt still
            -- survives in its profile/lease; no later event reuses this GUID.
            if r.pending[i]==pending and (pending.frozen or pending.queued or pending.scheduled) and not pending.running and r.issuedAt and os.time()>=r.issuedAt+Repeat.admission then
                local actor=pending.actor
                if not w.players[pending.account] and actor.world.players[actor.id]~=actor then
                    r.expired[i]=true;r.markers[i]=nil;r.pending[i]=nil
                end
            end
        end
        if r.spawned and r.issuedAt and os.time()>=r.issuedAt+Repeat.admission then
            if not r.state then r.npc.hp=0;r.retired=true
            else for i,box in ipairs(r.state.containers) do if box.state=="available" and not r.pending[i] then r.expired[i]=true;r.markers[i]=nil end end end
        end
        if r.state then
            local terminal=true
            for i,box in ipairs(r.state.containers) do
                if r.pending[i] or (box.state~="sold" and not r.expired[i]) then terminal=false;break end
            end
            if terminal then r.retired=true end
        end
        if r.retired and not next(r.pending) and Repeat.canIssue(r.issuedAt,false,os.time()) then newEvent(w,r);return end
    else for i,pending in pairs(r.pending) do confirmed(w,i,pending) end end
    if not cfg.arena.enabled then return end
    local e=r.npc
    if not r.spawned then spawn(w,r);return end
    if e.hp<=0 then if not r.state then r.retired=true end;return end -- a collision does not mint cargo
    local target=cfg.convoy.route[r.waypoint]
    local delta=target-e.pos
    e.previous=e.pos
    if delta.Magnitude<=spec.speed*dt then
        e.pos=target; r.waypoint=r.waypoint%#cfg.convoy.route+1; e.dir=(cfg.convoy.route[r.waypoint]-e.pos).Unit
    elseif delta.Magnitude>0 then e.dir=delta.Unit; e.pos+=e.dir*spec.speed*dt end
    e.vel=e.dir*spec.speed
end
function Raid.snapshot(w,s)
    local r=w.raid
    if not Raid.isWorld(w) then return end
    local sold=Profile.raidCount(s.p)
    local result={sold=sold,cap=Rules.containerCount,purse=Rules.purse,optIn=s.raidOptIn==true,
        arenaCanJoin=Raid.canJoin(w,s)==true,arenaCanLeave=Raid.canLeave(w,s)==true,markers={},held={},pending=false,
        status="disabled",blueprint=sold>0}
    if not Repeat and s.p.raidLedger~=nil then result.rollbackLocked=true;result.blueprint=s.p.raidLedger and s.p.raidLedger.firstReceipt~=nil or false end
    if Repeat then
        local quota=Profile.raidRepeatSnapshot(s.p,os.time())
        result.repeatable=true;result.sold=quota and quota.recent or 0;result.recent=result.sold;result.reserved=quota and quota.held or 0
        result.remaining=quota and quota.remaining or 0;result.ledgerFull=not quota or quota.rows>=Repeat.maxRows;result.blueprint=quota and quota.blueprint or false;result.clockBlocked=not quota or quota.clockBlocked
        result.admissionOpen=r and admission(r)==true or false;result.nextEventIn=0;result.canPick=false;result.canSell=false
        result.pending=s.saving==true or s.claimPending and s.claimPending()==true or false
    end
    if not r or not r.id or not cfg.arena.enabled then return result end
    result.eventId=r.id; result.revision=r.state and r.state.revision or 0
    result.status=r.retired and "closed" or r.state and "cargo" or r.spawned and "convoy" or "waiting"
    if r.npc.hp>0 then local e=r.npc; result.npc={id=e.id,active=true,pos=e.pos,dir=e.dir,hp=e.hp,maxHp=spec.hp} end
    for _,pending in pairs(r.pending) do if pending.account==s.id then result.pending=true;if Repeat then result.pendingReason=pending.frozen and "frozen" or pending.op end end end
    if r.state then
        result.availableCount=Rules.snapshot(r.state).available
        if Repeat then result.availableCount=0;for _ in pairs(r.markers) do result.availableCount+=1 end end
        for i,box in ipairs(r.state.containers) do
            if box.state=="held" and box.holder==s.raidHolder then table.insert(result.held,i)
            elseif s.raidOptIn and box.state=="available" and r.markers[i] and (s.pos-r.markers[i]).Magnitude<=cfg.loot.markerNear then
                table.insert(result.markers,{id=box.id,index=i,pos=r.markers[i]})
            end
        end
        if Rules.snapshot(r.state).sold==Rules.containerCount then result.status="closed" end
    end
    if Repeat then
        if next(r.pending) then for _,pending in pairs(r.pending) do if pending.frozen then result.status="frozen";break end end end
        if r.retired and not next(r.pending) then result.status="cooldown";result.nextEventIn=math.max(0,(r.issuedAt or os.time())+Repeat.minIssueGap-os.time()) end
        result.canPick=r.state~=nil and next(r.markers)~=nil and result.admissionOpen and result.remaining>0 and not result.ledgerFull and not result.clockBlocked and not result.pending and Raid.canContest(w,s) and #result.held==0
        result.canSell=inDock(w,s) and #result.held>0 and not result.pending
    end
    return result
end
return Raid
