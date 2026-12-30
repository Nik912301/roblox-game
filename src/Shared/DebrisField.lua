-- Generate the same sparse pockets once per VM, outside the travel lanes.
local A=require(script.Parent.Atlas)
local V=Vector3.new
-- Integer products remain below 2^53 on both the Luau VM and the QA VM.
local seed=2707
local function rand(a,b)
    seed=seed*48271%2147483647
    return a+(b-a)*seed/2147483647
end
local field={nacre={},rune={},thalas={}}
if A.settlement.enabled then field[A.settlement.system]={} end
if A.raid.enabled then field[A.raid.system]={} end
local function pocket(id,center,count,span,kind,cluster)
    local system=A.systems[id]
    local row={}
    -- The remote portal has its own verified clear corridor; do not reseed old fields.
    for _,site in ipairs(system.sites) do if not site.settlement and not site.raid then table.insert(row,site) end end
    if id=="nacre" then
        table.insert(row,A.byId.beltOuter)
        table.insert(row,A.byId.gasOuter)
    end
    local function clear(p,size)
        for i,site in ipairs(row) do
            if (p-site.pos).Magnitude<site.stop+80+size then return false end
            for j=1,i-1 do
                local axis=site.pos-row[j].pos
                local d=p-row[j].pos
                local t=math.clamp(d:Dot(axis)/axis:Dot(axis),0,1)
                if (d-axis*t).Magnitude<390+size then return false end
            end
        end
        if cluster then
            -- Neutral exploration pockets are static, outside pirate envelopes and
            -- charted site approaches (including the broad port safety radius).
            if p.Magnitude<700+size or p.Magnitude+size>system.edge-700 then return false end
            for _,site in pairs(system.courses) do
                if (p-site.pos).Magnitude<math.max(700,site.radius or 0)+size then return false end
            end
            for _,zone in ipairs(A.patrols) do
                if zone.system==id and (p-zone.pos).Magnitude<zone.r+1700+size then return false end
            end
        end
        for _,rock in ipairs(field[id]) do
            if (rock.pos-p).Magnitude<rock.size+size+14 then return false end
        end
        return true
    end
    local made=0
    for _=1,120 do
        local x=rand(-1,1)
        local pos=center+V(x*span,rand(-115,115)+x*90,rand(-160,160)+x*x*135)
        local size=rand(16,54)
        if clear(pos,size) then
            table.insert(field[id],{pos=pos,size=size,kind=kind,cluster=cluster})
            made+=1
            if made==count then break end
        end
    end
end
local belt=A.byId.belt.pos
pocket("nacre",belt+V(-1060,640,50),11,285)
pocket("nacre",belt+V(0,-590,260),12,245)
pocket("nacre",belt+V(1080,710,-60),10,260,"scrap")
for i=-1,1,2 do pocket("nacre",A.byId.gas.pos+V(160*i,630*i,1470*i),10,640) end
pocket("nacre",A.byId.wreck.pos+V(210,580,-240),9,310,"scrap")
pocket("rune",A.systems.rune.byId.echo.pos+V(110,-580,380),11,350,"scrap")
pocket("thalas",A.systems.thalas.byId.garden.pos+V(480,615,80),9,260)
-- Two remote, distinct neutral formations. Append after all old pockets so
-- the existing deterministic positions and collision radii never change.
pocket("thalas",V(4200,900,-1950),10,460,nil,"thalasRidge")
pocket("rune",V(-3700,950,4300),9,340,"scrap","runeShards")
-- Append new static scenery only after all existing seeds/positions are fixed.
-- No procedural movement, NPC spawn, crate or reward is produced here.
if A.raid.enabled then
    for _,row in ipairs(A.raid.scenery) do
        pocket(A.raid.system,row.pos,row.count,row.span,row.kind,row.id)
    end
end
return field
