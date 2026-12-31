-- Protected-route visual escorts. No physics registration, combat, economy,
-- ownership, remote actions or autonomous route. The authoritative rental
-- manager supplies consecutive public freight contacts at its fixed step.
local A=require(game.ReplicatedStorage.Perigee.Atlas)
local Obstacles=require(script.Parent.Obstacles)
local Escort={}
local RADIUS,MAX_STEP,MAX_ACTIVE=10,100,8
local REAR,SIDE=46,34
local EMPTY=table.freeze({})
local function valid(c)
    return type(c)=="table" and c.freight==true and c.rental==true and c.mode=="space"
        and type(c.id)=="string" and #c.id<=64 and c.id:match("^freight:[%w_:%-]+$")~=nil
        and c.dir.Magnitude>.01 and c.dir.Magnitude<math.huge and c.pos.Magnitude<math.huge
end
local function formation(c,sign)
    local dir=c.dir.Unit
    local side=dir:Cross(Vector3.yAxis)
    if side.Magnitude<.01 then side=dir:Cross(Vector3.xAxis) end
    return c.pos-dir*REAR+side.Unit*(sign*SIDE)
end
local function protected(sys,p)
    if p.Magnitude+RADIUS>=sys.edge or not A.protected(sys,p) then return false end
    for _,axis in ipairs({Vector3.xAxis,Vector3.yAxis,Vector3.zAxis}) do
        if not A.protected(sys,p+axis*RADIUS) or not A.protected(sys,p-axis*RADIUS) then return false end
    end
    return true
end
local function clear(sys,zones,a,b)
    local distance=(b-a).Magnitude
    if not (distance<=MAX_STEP) then return false end
    local n=math.max(1,math.ceil(distance/(RADIUS*.5)))
    for i=0,n do if not protected(sys,a:Lerp(b,i/n)) then return false end end
    -- Use the real swept narrow geometry; including zero speed and no dock
    -- target means any port/gate panel contact is rejected, not a shortcut.
    local touched=false
    local body={pos=b,vel=b-a,mode="space"}
    local w={zones=zones}
    local result=Obstacles.resolve(w,body,a,RADIUS,function() touched=true end)
    return not touched and result==nil and (body.pos-b).Magnitude<.001
end
-- Exact fixed-step caller; one call globally after the authoritative route
-- update, never per client. Missing or paused freight immediately removes
-- escorts. Gate changes are permitted only via the caller's actual route.
function Escort.new()
    local prior,visible={},{}
    local manager={}
    function manager.update(bySystem,dt)
        local nextPrior,nextVisible={},{}
        if type(dt)~="number" or dt~=dt or dt<=0 or dt>.2 then prior,visible={},{};return end
        local total=0
        for system,list in pairs(bySystem) do
            local sys=A.systems[system]
            if sys and type(list)=="table" then
                local zones=Obstacles.forSystem(sys)
                local contacts={}
                for _,c in ipairs(list) do
                    if total>=MAX_ACTIVE then break end
                    if not valid(c) or nextPrior[c.id] then continue end
                    total+=1
                    local left,right=formation(c,-1),formation(c,1)
                    nextPrior[c.id]={system=system,left=left,right=right,pos=c.pos}
                    local old=prior[c.id]
                    local a,b=left,right
                    if old and old.system==system then
                        if (c.pos-old.pos).Magnitude>MAX_STEP then continue end
                        a,b=old.left,old.right
                    end
                    if clear(sys,zones,a,left) and clear(sys,zones,b,right) then
                        for index,p in ipairs({left,right}) do
                            local from=index==1 and a or b
                            contacts[#contacts+1]=table.freeze({id=c.id..":escort:"..index,
                                parentId=c.id,ship=2,hull=2,name="Эскорт "..index,
                                pos=p,dir=c.dir.Unit,vel=(p-from)/dt,mode="space",
                                escort=true,freight=true,rental=true,visualOnly=true})
                        end
                    end
                end
                nextVisible[system]=table.freeze(contacts)
            end
        end
        prior,visible=nextPrior,nextVisible
    end
    function manager.contacts(system) return visible[system] or EMPTY end
    return table.freeze(manager)
end
return table.freeze(Escort)
