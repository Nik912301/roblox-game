local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local Raid=A.raid and A.raid.enabled and require(script.Parent.Raid) or nil
local Combat={}
local V=Vector3.new
local function unit(d)
    if d.Magnitude<.01 then return Vector3.zAxis end
    return d.Unit
end

function Combat.spawn(id,t)
    local spec=A.enemies[id]
    return {id=id,spec=spec,pos=spec.home,dir=Vector3.zAxis,vel=Vector3.zero,
        ready=t+A.warningTime,shield=spec.shield,hp=spec.hp,armor=spec.armor,fire=t+2,hit=t-5,attackers={},specialAt=t+9,state="Патруль",bossPhase=spec.boss and "shield" or nil}
end

local function hurt(o,amount,t)
    o.hit=t
    local initial=amount
    for _,field in ipairs({"shield","armor","hp"}) do
        local n=math.min(o[field],amount)
        o[field]-=n
        amount-=n
        if amount<=0 then break end
    end
    return initial-amount
end

local function damage(w,s,e,amount)
    if e.hp<=0 then return end
    if e.spec.raid then
        if Raid and Raid.canFight(w,s,e) then
            hurt(e,amount,w.time)
            if e.hp<=0 then Raid.finish(w,e) end
        end
        return -- no ordinary bounty, reputation, kill counter or quest progress
    end
    if e.spec.boss then
        local rules=A.bossChallenge
        local zone=A.patrols[rules.zone]
        if w.bossOwner~=s or w.players[s.id]~=s or s.mode~="space" or s.hp<=0
            or A.protected(w.system,s.pos) or (s.pos-zone.pos).Magnitude>zone.r or not A.bossEligible(s.p) then return end
        if e.bossPhase~="weak" or Combat.elitePhase(e,w.time)~="weak" or (s.pos-e.pos).Magnitude>rules.weakRadius then
            if w.time>=(s.bossHintAt or 0) then
                s.bossHintAt=w.time+2
                w:note(s,e.bossPhase~="weak" and "Защитный контур замкнут  /  ждите уязвимости" or "Уязвимость только до 380 м")
            end
            return
        end
        hurt(e,amount,w.time)
        if e.hp>0 then return end
        e.cleared,e.defeatedAt,e.respawn=true,w.time,w.time+45
        w:effect("boom",e.pos,e.pos)
        s.p.completed[rules.receipt]=true
        w.bossOwner=nil
        for _,pilot in pairs(w.players) do
            if pilot.target==e.id then pilot.target,pilot.track,pilot.lock=nil,false,0 end
        end
        w:note(s,"АРБИТР ПОВЕРЖЕН  /  знак Дозора в Ковчеге")
        return
    end
    -- Protected pilots cannot safely farm ordinary patrols. An already-earned
    -- contribution remains eligible if its pilot later retreats to safety.
    if A.protected(w.system,s.pos) then return end
    local applied=hurt(e,amount,w.time)
    local defense=e.spec.hp+e.spec.shield+e.spec.armor
    local entry=e.attackers[s]
    if not entry or w.time-entry.last>12 then entry={damage=0} end
    entry.last=w.time
    entry.damage=math.min(defense,entry.damage+applied)
    e.attackers[s]=entry
    if e.hp>0 then return end
    e.respawn=w.time+32
    e.cleared,e.defeatedAt=true,w.time
    w:effect("boom",e.pos,e.pos)
    -- Actual game HP removed, not last-hit credit or a token tag. Never
    -- redistribute an inactive, stale or cooldown-locked participant's share.
    local contributors,total,eligible={},0,0
    local threshold=math.max(8,math.ceil(defense*.1))
    for pilot,entry in pairs(e.attackers) do
        total+=entry.damage
        if entry.damage>=threshold and w.time-entry.last<=12 and w.players[pilot.id]==pilot
            and pilot.world==w and pilot.mode=="space" and pilot.hp>0 and (pilot.pos-e.pos).Magnitude<=1900 then
            eligible+=entry.damage
            table.insert(contributors,{pilot=pilot,damage=entry.damage})
        end
    end
    total=math.max(defense,total)
    local pool=math.floor(e.spec.reward*eligible/total)
    local allocated=0
    for _,row in ipairs(contributors) do
        local exact=e.spec.reward*row.damage/total
        row.reward=math.floor(exact)
        row.remainder=exact-row.reward
        allocated+=row.reward
    end
    table.sort(contributors,function(a,b)
        if a.remainder==b.remainder then return a.pilot.id<b.pilot.id end
        return a.remainder>b.remainder
    end)
    local now=os.time()
    for rank,row in ipairs(contributors) do
        local pilot,p=row.pilot,row.pilot.p
        local key=tostring(e.spec.bountyKey or e.id)
        local reward=row.reward+(rank<=pool-allocated and 1 or 0)
        if (p.bounties[key] or 0)>now then reward=0 end
        if reward>0 then
            p.bounties[key]=now+(e.spec.cooldown or A.payCooldown)
            p.credits+=reward
            p.kills+=1
            Profile.rep(p,"Дозор",1)
            Profile.rep(p,"Пепел",-2)
        end
        -- Personal quest progress remains subject to its existing one-time event receipt.
        if e.id<=2 then Profile.progress(p,"hunt",1,e.id) end
        w:note(pilot,e.spec.name.."  /  "..(reward>0 and "+"..reward.." кр." or "награда уже получена"))
    end
    for _,pilot in pairs(w.players) do
        if pilot.target==e.id then pilot.target,pilot.track,pilot.lock=nil,false,0 end
    end
    e.attackers={}
end

function Combat.select(w,s)
    s.pvpTarget=nil
    local options={}
    for id,e in ipairs(w.enemies) do
        if e.hp>0 and (not e.spec.raid or Raid and Raid.canFight(w,s,e)) and (e.pos-s.pos).Magnitude<=1900 then table.insert(options,id) end
    end
    table.sort(options,function(a,b)
        return (w.enemies[a].pos-s.pos).Magnitude<(w.enemies[b].pos-s.pos).Magnitude
    end)
    if #options==0 then w:note(s,"В радиусе 1900 нет целей") return end
    local i=(s.target and table.find(options,s.target)) or 0
    s.target,s.track,s.nav,s.lock=options[i%#options+1],true,nil,0
end

function Combat.fire(w,s)
    if s.pvpTarget then Combat.pvpFire(w,s) return end
    local cost=A.power[s.power or 1].cost
    if not s.input.fire or w.time-s.input.time>.55 or w.time<s.fire or s.energy<cost then return end
    s.fire=w.time+.19
    s.energy-=cost
    local origin=s.pos+s.dir*7
    local best,dist=nil,A.range
    for _,e in ipairs(w.enemies) do
        local d=e.pos-origin
        local z=d:Dot(s.dir)
        local radius=if s.track and s.target==e.id then 18+z*.035 else 15
        if e.hp>0 and (not e.spec.raid or Raid and Raid.canFight(w,s,e)) and z>0 and z<dist and (d-z*s.dir).Magnitude<=radius then
            best,dist=e,z
        end
    end
    w:effect("laser",origin,best and best.pos or origin+s.dir*dist)
    if best then damage(w,s,best,s.stats.gun) end
end

function Combat.missile(w,s)
    local e=w.enemies[s.target]
    if e and e.spec.raid and (not Raid or not Raid.canFight(w,s,e)) then return end
    if A.ships[s.p.ship].rockets==0 then
        s.ammo=0
        w:note(s,"На этом корпусе нет ракетных слотов")
        return
    end
    if s.ammo<=0 then w:note(s,"Ракеты закончились  /  пополнение в порту") return end
    if w.time<s.rocket then return end
    if not e or e.hp<=0 or s.lock<1 or (e.pos-s.pos).Magnitude>A.rocketRange then
        w:note(s,"Нужен полный захват цели  /  TAB  •  до 1000 м")
        return
    end
    s.rocket=w.time+2.6
    s.ammo-=1
    table.insert(w.missiles,{pos=s.pos+s.dir*10,target=e,owner=s,expires=w.time+4})
end

function Combat.ordnance(w,dt)
    for i=#w.missiles,1,-1 do
        local m=w.missiles[i]
        local d=m.target.pos-m.pos
        if m.target.hp<=0 or w.time>m.expires or w.players[m.owner.id]~=m.owner then
            table.remove(w.missiles,i)
        elseif d.Magnitude<dt*530+9 then
            damage(w,m.owner,m.target,76)
            w:effect("impact",m.target.pos,m.target.pos)
            table.remove(w.missiles,i)
        else
            local old=m.pos
            m.pos+=unit(d)*dt*530
            if (m.pos-(m.last or old)).Magnitude>30 or not m.last then
                w:effect("rocket",m.last or old,m.pos)
                m.last=m.pos
            end
        end
    end
end

local function damagePilot(w,target,amount)
    if target.mode~="space" or target.hp<=0 then return end
    hurt(target,amount,w.time)
    if target.hp<=0 then
        target.mode,target.recover="down",w.time+4
        target.p.ore=math.floor(target.p.ore/2)
        target.vel=Vector3.zero
        w:effect("boom",target.pos,target.pos)
        w:note(target,"Катапультирование  /  потеряно 50% груза")
    end
end

-- Fictional convoy defense: one announced game effect, never a projectile.
-- The chosen pilot is a live object, not an ID that can be reused after reconnect.
local raidAlert={reach=530,windup=2.2,cooldown=3.0,damage=24}
function Combat.raidDefense(w)
    if not Raid or not Raid.isWorld(w) then return end
    local r=w.raid
    local e=r and r.npc
    if not e then return end
    if e.hp<=0 or r.retired or r.state then e.raidAlert=nil;return end
    local t=w.time
    local function valid(pilot)
        return Raid.canFight(w,pilot,e) and t>=(pilot.grace or 0) and A.pvpSector(w.system,e.pos)==A.raid.arena
            and (pilot.pos-e.pos).Magnitude<=raidAlert.reach
    end
    if e.raidAlert then
        local pending=e.raidAlert
        if not valid(pending.pilot) then
            e.raidAlert=nil; e.raidReady=t+raidAlert.cooldown; e.state="Маршрут  /  Кильватер"
        elseif t>=pending.untilAt then
            e.raidAlert=nil; e.raidReady=t+raidAlert.cooldown; e.state="Маршрут  /  Кильватер"
            local pilot=pending.pilot
            w:effect("enemy",e.pos,pilot.pos)
            hurt(pilot,raidAlert.damage,t)
            if pilot.hp<=0 then
                pilot.mode,pilot.recover="down",t+4
                pilot.rescuedOre=pilot.p.ore
                pilot.nav,pilot.target,pilot.track,pilot.pvpTarget,pilot.input=nil,nil,false,nil,{}
                pilot.vel=Vector3.zero
                w:effect("boom",pilot.pos,pilot.pos)
                w:note(pilot,"Защита конвоя  /  эвакуация")
                Raid.down(w,pilot)
            end
        end
        return
    end
    if t<(e.raidReady or 0) then return end
    local chosen,dist=nil,math.huge
    for _,pilot in pairs(w.players) do
        if valid(pilot) then
            local d=(pilot.pos-e.pos).Magnitude
            if d<dist or d==dist and chosen and pilot.id<chosen.id then chosen,dist=pilot,d end
        end
    end
    if chosen then
        e.raidAlert={pilot=chosen,untilAt=t+raidAlert.windup}
        e.state="Защита конвоя  /  импульс"
        w:note(chosen,"Кильватер: заряд защиты  /  покиньте зону")
        w:effect("impact",e.pos,e.pos)
    end
end

-- Explicitly selected, abstract PvP interaction. Both pilots must be active
-- in the same announced pocket, outside protected corridors and boss trials.
function Combat.pvpPair(w,a,b)
    if not b or a==b or w.players[a.id]~=a or w.players[b.id]~=b or a.world~=w or b.world~=w
        or a.mode~="space" or b.mode~="space" or a.hp<=0 or b.hp<=0
        or w.bossOwner==a or w.bossOwner==b or w.time<(a.grace or 0) or w.time<(b.grace or 0) then return false end
    local cfg=A.settlement
    if cfg and w.system.id==cfg.system and (not cfg.enabled or not cfg.arena.enabled or not a.stationArenaOptIn or not b.stationArenaOptIn) then return false end
    if Raid and Raid.isWorld(w) and (not Raid.canContest(w,a) or not Raid.canContest(w,b)) then return false end
    local zone=A.pvpSector(w.system,a.pos)
    return zone~=nil and A.pvpSector(w.system,b.pos)==zone
end
function Combat.pvpSelect(w,s)
    local candidates={}
    for id,pilot in pairs(w.players) do
        if Combat.pvpPair(w,s,pilot) and (pilot.pos-s.pos).Magnitude<=A.pvpReach then table.insert(candidates,id) end
    end
    table.sort(candidates)
    if #candidates==0 then
        s.pvpTarget=nil
        w:note(s,"PvP: в этой зоне нет доступных игроков")
        return
    end
    local index=(s.pvpTarget and table.find(candidates,s.pvpTarget.id)) or 0
    s.pvpTarget=w.players[candidates[index%#candidates+1]]
    s.target,s.track,s.nav,s.lock=nil,false,nil,0
    s.input={}
    w:note(s,"PvP: "..s.pvpTarget.name.."  •  B / ЛКМ  •  Z отмена")
end
function Combat.pvpFire(w,s)
    local other=s.pvpTarget
    if not Combat.pvpPair(w,s,other) or (other.pos-s.pos).Magnitude>A.pvpReach then
        s.pvpTarget=nil
        return
    end
    local cost=A.power[s.power or 1].cost
    if not s.input.fire or w.time-(s.input.time or -10)>.55 or w.time<s.fire or s.energy<cost then return end
    s.fire=w.time+.65
    s.energy-=cost
    -- Fixed, capped game damage, no projectile or physical targeting.
    hurt(other,math.min(s.stats.gun,25),w.time)
    w:effect("impact",other.pos,other.pos)
    if other.hp<=0 then
        other.mode,other.recover="down",w.time+4
        if Raid and Raid.isWorld(w) then Raid.pvpDefeat(w,other) end
        other.nav,other.target,other.track,other.pvpTarget,other.input=nil,nil,false,nil,{}
        other.vel=Vector3.zero
        w:effect("boom",other.pos,other.pos)
        w:note(other,"PvP: корабль эвакуирован в порт")
        s.pvpTarget=nil
        w:note(s,"PvP: победа  •  без награды")
    end
end

-- A transparent game-rule effect, not a physical projectile: the pilot
-- sees a 2.4-second alert, and may break it by leaving the optional sector.
local function specialAttack(w,e,target,zone,dist)
    local spec,t=e.spec,w.time
    if not spec.specialDamage then return false end
    if e.specialUntil then
        local original=w.players[e.specialTarget]
        if not original or original.mode~="space" or original.hp<=0 or A.protected(w.system,original.pos)
            or (original.pos-zone.pos).Magnitude>zone.r or (original.pos-e.pos).Magnitude>spec.detect then
            e.specialTarget,e.specialUntil=nil,nil
            e.specialAt=t+spec.specialCooldown
            return false
        end
        e.state="Ракетная тревога"
        if t>=e.specialUntil then
            e.specialTarget,e.specialUntil=nil,nil
            e.specialAt=t+spec.specialCooldown
            e.fire=t+spec.rate
            w:effect("impact",original.pos,original.pos)
            damagePilot(w,original,spec.specialDamage)
        end
        return true
    end
    if target and dist<=spec.reach and t>=(e.specialAt or 0) then
        e.specialTarget,e.specialUntil=target.id,t+spec.specialWindup
        e.state="Ракетная тревога"
        w:note(target,"РАКЕТНАЯ ТРЕВОГА  /  покиньте сектор")
        return true
    end
    return false
end

function Combat.elitePhase(e,t)
    if not e.bossCycleAt then return "shield",0,0 end
    local rules=A.bossChallenge
    local period=rules.shieldTime+rules.recoverTime+rules.weakTime
    local elapsed=math.max(0,t-e.bossCycleAt)
    local cycle=math.floor(elapsed/period)
    local phase=elapsed%period
    if phase<rules.shieldTime then return "shield",rules.shieldTime-phase,cycle end
    if phase<rules.shieldTime+rules.recoverTime then return "recover",rules.shieldTime+rules.recoverTime-phase,cycle end
    return "weak",period-phase,cycle
end
local function elitePatrol(w,e,dt)
    local rules,t=A.bossChallenge,w.time
    local owner=w.bossOwner
    local zone=A.patrols[rules.zone]
    if not owner or w.players[owner.id]~=owner or owner.mode~="space" or owner.hp<=0
        or A.protected(w.system,owner.pos) or (owner.pos-zone.pos).Magnitude>zone.r then return end
    local delta=e.spec.home-e.pos
    if e.inbound and delta.Magnitude>90 then
        e.state,e.bossPhase="Подход Арбитра","shield"
        e.vel=e.vel:Lerp(unit(delta)*math.min(490,delta.Magnitude*1.6),dt*3)
        e.pos+=e.vel*dt
        e.dir=unit(e.vel)
        return
    end
    e.inbound=false
    if not e.bossCycleAt then e.bossCycleAt=t end
    local phase,left,cycle=Combat.elitePhase(e,t)
    if phase~=e.bossPhase and phase=="recover" then
        w:note(owner,"РАЗРЯД ЧЕРЕЗ 3 С  /  отойдите дальше 520 м")
    elseif phase~=e.bossPhase and phase=="weak" then
        w:note(owner,"КОНТУР ОТКРЫТ  /  сблизьтесь до 380 м")
    end
    e.bossPhase=phase
    e.state=phase=="shield" and "Защитный контур" or phase=="recover" and "Разряд  •  отход" or "Уязвимость  •  сближение"
    if phase=="weak" and e.bossPulseCycle~=cycle then
        e.bossPulseCycle=cycle
        if (owner.pos-e.pos).Magnitude<=rules.pulseRadius then
            w:effect("impact",owner.pos,owner.pos)
            damagePilot(w,owner,rules.pulseDamage)
        end
    end
    -- Keep the fictional core near its arena anchor. The player reads the
    -- state and changes distance between two clearly marked game radii.
    e.vel=e.vel:Lerp(unit(delta)*math.min(e.spec.speed,delta.Magnitude*1.6),dt*3)
    e.pos+=e.vel*dt
    e.dir=unit(e.vel)
end

function Combat.patrol(w,e,dt)
    local t=w.time
    if e.hp<=0 then return end
    if e.spec.boss then elitePatrol(w,e,dt) return end
    local spec=e.spec
    local zone=A.patrols[spec.zone]
    local target,dist=nil,spec.detect or 920
    for _,s in pairs(w.players) do
        local range=(s.pos-e.pos).Magnitude
        if s.mode=="space" and range<dist and (s.pos-zone.pos).Magnitude<=zone.r and t>=e.ready and t>=(s.grace or 0) and not A.protected(w.system,s.pos) then
            target,dist=s,range
        end
    end
    local phase=t*.42+e.id*1.95
    local dest=spec.home+V(math.cos(phase)*100,math.sin(phase*1.6)*33,math.sin(phase)*80)
    e.state="Патруль"
    if e.inbound and (e.pos-spec.home).Magnitude>360 then
        target=nil
        dest=spec.home
        e.state="Подход"
    else
        e.inbound=false
    end
    if target then
        local away=unit(e.pos-target.pos)
        local side=unit(away:Cross(Vector3.yAxis))
        local dodge=side*(math.sin(phase*2)*145)+V(0,math.cos(phase*3)*50,0)
        local orbit=spec.orbit or 260
        if spec.role=="warden" and (target.pos-spec.home).Magnitude>(spec.tier and spec.tier>=3 and zone.r*.85 or 540) then
            e.state="Охрана"
            dest=spec.home
        elseif e.hp<spec.hp*(spec.tier and spec.tier>=3 and .12 or .3) and dist<400 then
            e.state="Отход"
            dest=e.pos+away*300+dodge
        elseif spec.role=="ambusher" and dist>orbit+150 then
            e.state="Обход"
            dest=target.pos+away*orbit+side*(math.sin(phase)>0 and 280 or -280)
        elseif dist>orbit+120 then
            e.state="Погоня"
            dest=target.pos+away*(orbit*.8)+dodge*.4
        else
            e.state=spec.role=="raider" and "Дальний огонь" or "Манёвр"
            dest=target.pos+away*orbit+dodge*(spec.role=="interceptor" and 1.35 or 1)
        end
        local charging=specialAttack(w,e,target,zone,dist)
        if not charging and dist<(spec.reach or 540) and t>=e.fire then
            e.fire=t+(spec.rate or 1.12+e.id*.06)
            local miss
            if spec.hitChance then
                -- Discrete fictional hit roll. High-risk enemies apply more
                -- pressure even when a player is simply circling in place.
                e.shots=(e.shots or 0)+1
                local dodge=target.vel.Magnitude>spec.speed*1.35 and .12 or 0
                miss=((e.id*29+e.shots*73)%100)/100>=spec.hitChance-dodge
            else
                local lateral=(target.vel-away*target.vel:Dot(away)).Magnitude
                miss=math.sin(t*7.7+e.id)>math.clamp(.84-lateral*.009,-.55,.84)
            end
            local point=target.pos+(miss and side*32 or Vector3.zero)
            w:effect("enemy",e.pos,point)
            if not miss then damagePilot(w,target,spec.dmg) end
        end
    elseif e.specialUntil then
        specialAttack(w,e,nil,zone,math.huge)
    end
    if zone.optional and not e.inbound then
        local d=dest-zone.pos
        if d.Magnitude>zone.r-45 then dest=zone.pos+unit(d)*(zone.r-45) end
        if A.safeLane(w.system,dest) then dest=spec.home end
    end
    local delta=dest-e.pos
    e.vel=e.vel:Lerp(unit(delta)*math.min(e.inbound and 490 or spec.speed,delta.Magnitude*1.6),dt*3)
    e.pos+=e.vel*dt
    local safe=zone.optional and A.portSafe(w.system) or w.system.safe
    if e.pos.Magnitude<safe+25 then e.pos=unit(e.pos)*(safe+25) end
    e.dir=unit(target and (target.pos-e.pos) or e.vel)
    if t-e.hit>7 then e.shield=math.min(spec.shield,e.shield+dt*6) end
end
return Combat
