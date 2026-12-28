local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Profile=require(script.Parent.Profile)
local Combat={}
local V=Vector3.new
local function unit(d)
    if d.Magnitude<.01 then return Vector3.zAxis end
    return d.Unit
end

function Combat.spawn(id,t)
    local spec=A.enemies[id]
    return {id=id,spec=spec,pos=spec.home,dir=Vector3.zAxis,vel=Vector3.zero,
        shield=spec.shield,hp=spec.hp,armor=spec.armor,fire=t+2,hit=t-5,attackers={},state="Патруль"}
end

local function hurt(o,amount,t)
    o.hit=t
    for _,field in ipairs({"shield","armor","hp"}) do
        local n=math.min(o[field],amount)
        o[field]-=n
        amount-=n
        if amount<=0 then break end
    end
end

local function damage(w,s,e,amount)
    if e.hp<=0 then return end
    hurt(e,amount,w.time)
    e.attackers[s]=w.time
    if e.hp>0 then return end
    e.respawn=w.time+32
    w:effect("boom",e.pos,e.pos)
    for pilot,t in pairs(e.attackers) do
        if w.time-t<=12 and w.players[pilot.id]==pilot then
            local p=pilot.p
            local reward=if pilot==s then e.spec.reward else math.floor(e.spec.reward*.5)
            p.credits+=reward
            p.kills+=1
            Profile.rep(p,"Дозор",1)
            Profile.rep(p,"Пепел",-2)
            if e.id~=3 then Profile.progress(p,"hunt",1) end
            w:note(pilot,e.spec.name.." уничтожен  /  +"..reward.." кр.")
        end
    end
    for _,pilot in pairs(w.players) do
        if pilot.target==e.id then pilot.target,pilot.track,pilot.lock=nil,false,0 end
    end
    e.attackers={}
end

function Combat.select(w,s)
    local options={}
    for id,e in ipairs(w.enemies) do
        if e.hp>0 and (e.pos-s.pos).Magnitude<=1900 then table.insert(options,id) end
    end
    table.sort(options,function(a,b)
        return (w.enemies[a].pos-s.pos).Magnitude<(w.enemies[b].pos-s.pos).Magnitude
    end)
    if #options==0 then w:note(s,"В радиусе 1900 нет целей") return end
    local i=(s.target and table.find(options,s.target)) or 0
    s.target,s.track,s.nav,s.lock=options[i%#options+1],true,nil,0
end

function Combat.fire(w,s)
    if not s.input.fire or w.time-s.input.time>.55 or w.time<s.fire or s.energy<4 then return end
    s.fire=w.time+.19
    s.energy-=4
    local origin=s.pos+s.dir*7
    local best,dist=nil,A.range
    for _,e in ipairs(w.enemies) do
        local d=e.pos-origin
        local z=d:Dot(s.dir)
        local radius=if s.track and s.target==e.id then 18+z*.035 else 15
        if e.hp>0 and z>0 and z<dist and (d-z*s.dir).Magnitude<=radius then
            best,dist=e,z
        end
    end
    w:effect("laser",origin,best and best.pos or origin+s.dir*dist)
    if best then damage(w,s,best,s.stats.gun) end
end

function Combat.missile(w,s)
    local e=w.enemies[s.target]
    if s.ammo==0 then w:note(s,"Ракеты закончились  /  пополнение в порту") return end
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

function Combat.patrol(w,e,dt)
    local t=w.time
    if e.hp<=0 then
        if t>=e.respawn then w.enemies[e.id]=Combat.spawn(e.id,t) end
        return
    end
    local spec=e.spec
    local target,dist=nil,920
    for _,s in pairs(w.players) do
        local range=(s.pos-e.pos).Magnitude
        if s.mode=="space" and s.pos.Magnitude>A.system.safe and range<dist and (s.pos-spec.home).Magnitude<1160 then
            target,dist=s,range
        end
    end
    local phase=t*.42+e.id*1.95
    local dest=spec.home+V(math.cos(phase)*100,math.sin(phase*1.6)*33,math.sin(phase)*80)
    e.state="Патруль"
    if target then
        local away=unit(e.pos-target.pos)
        local side=unit(away:Cross(Vector3.yAxis))
        local dodge=side*(math.sin(phase*2)*145)+V(0,math.cos(phase*3)*50,0)
        if e.hp<spec.hp*.3 and dist<400 then
            e.state="Отход"
            dest=e.pos+away*300+dodge
        elseif dist>380 then
            e.state="Погоня"
            dest=target.pos+away*210+dodge*.4
        else
            e.state="Манёвр"
            dest=target.pos+away*260+dodge
        end
        if dist<540 and t>=e.fire then
            e.fire=t+1.12+e.id*.06
            local lateral=(target.vel-away*target.vel:Dot(away)).Magnitude
            local miss=math.sin(t*7.7+e.id)>math.clamp(.84-lateral*.009,-.55,.84)
            local point=target.pos+(miss and side*32 or Vector3.zero)
            w:effect("enemy",e.pos,point)
            if not miss then
                hurt(target,spec.dmg,t)
                if target.hp<=0 then
                    target.mode,target.recover="down",t+4
                    target.p.ore=math.floor(target.p.ore/2)
                    target.vel=Vector3.zero
                    w:effect("boom",target.pos,target.pos)
                    w:note(target,"Катапультирование  /  потеряно 50% груза")
                end
            end
        end
    end
    local delta=dest-e.pos
    e.vel=e.vel:Lerp(unit(delta)*math.min(spec.speed,delta.Magnitude*1.6),dt*3)
    e.pos+=e.vel*dt
    if e.pos.Magnitude<A.system.safe+25 then e.pos=unit(e.pos)*(A.system.safe+25) end
    e.dir=unit(target and (target.pos-e.pos) or e.vel)
    if t-e.hit>7 then e.shield=math.min(spec.shield,e.shield+dt*6) end
end
return Combat
