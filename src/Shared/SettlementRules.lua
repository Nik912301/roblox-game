-- Pure settlement rules. No writes, world access, timers or economy side effects.
local Rules={}
local levels={
    {level=1,price=6800,title="Личный участок",benefit="Ангар и место для собственной станции",receipt="settlement:level:1"},
    {level=2,price=4800,title="Логистический модуль",benefit="Площадка снабжения и ввод терминала",receipt="settlement:level:2",requiresProject="settlement:project:survey"},
    {level=3,price=7200,title="Мастерская",benefit="Доступ к архиву и чертежу снабженца",receipt="settlement:level:3",requiresProject="settlement:project:terminal"},
}
local projects={
    {id="survey",level=1,receipt="settlement:project:survey",title="Сверка маяка",objective="Проверьте знак района у обзорной точки",seconds=0},
    {id="terminal",level=2,receipt="settlement:project:terminal",title="Ввод терминала",objective="Подтвердите проверку грузового терминала района",seconds=8},
}
for _,row in ipairs(levels) do table.freeze(row) end
for _,row in ipairs(projects) do table.freeze(row) end
Rules.levels=table.freeze(levels)
Rules.projects=table.freeze(projects)
Rules.maxLevel=#levels

function Rules.eligible(p)
    if type(p)~="table" then return false,"invalid_profile" end
    if type(p.seen)~="table" or p.seen.lab~=true then return false,"missing_lab" end
    if p.seen.jade~=true then return false,"missing_jade" end
    if p.sail~=true then return false,"missing_expedition" end
    if type(p.chapter2)~="table" or type(p.chapter2.done)~="table" or p.chapter2.done.C03~=true then
        return false,"missing_c03"
    end
    return true,"ready"
end

function Rules.receipt(target)
    if type(target)~="number" or target%1~=0 then return nil end
    local row=levels[target]
    return row and row.receipt
end

local function receiptValid(value)
    return value==nil or value==false or value==true
end

-- All ownership derives from one contiguous set of receipts. No duplicate
-- level field, and inconsistent or out-of-order state is rejected, not repaired.
function Rules.level(p)
    if type(p)~="table" then return nil end
    local done=p.completed
    if done==nil then return 0 end
    if type(done)~="table" then return nil end
    local n=0
    for id,row in ipairs(levels) do
        local value=done[row.receipt]
        if not receiptValid(value) then return nil end
        if value==true then
            if id~=n+1 or (row.requiresProject and done[row.requiresProject]~=true) then return nil end
            n=id
        end
    end
    for _,row in ipairs(projects) do
        local value=done[row.receipt]
        if not receiptValid(value) or (value==true and n<row.level) then return nil end
    end
    return n
end

local function validCredits(p)
    local value=p.credits
    return type(value)=="number" and value>=0 and value<=1e9 and value%1==0
end

-- Only an advisory working-capital remainder; it never blocks a purchase.
function Rules.reserve(p)
    if type(p)~="table" then return nil end
    if p.ship==4 then return 2000 end
    if p.ship==1 or p.ship==2 then return 700 end
    return 1000
end

function Rules.canPurchase(p,target)
    local n=Rules.level(p)
    if n==nil then return false,"invalid_progress" end
    local row=type(target)=="number" and target%1==0 and levels[target] or nil
    if not row or target~=n+1 then return false,"not_next_level" end
    local eligible,why=Rules.eligible(p)
    if not eligible then return false,why end
    if row.requiresProject and (type(p.completed)~="table" or p.completed[row.requiresProject]~=true) then
        return false,"project_required"
    end
    if not validCredits(p) then return false,"invalid_credits" end
    if p.credits<row.price then return false,"insufficient_credits" end
    return true,"ready"
end

function Rules.next(p)
    local n=Rules.level(p)
    if n==nil then return nil,false,"invalid_progress" end
    local row=levels[n+1]
    if not row then return nil,false,"complete" end
    local ok,why=Rules.canPurchase(p,n+1)
    return row,ok,why
end

-- These checks only describe progression eligibility. Trusted World code
-- must additionally prove correct district, location, active state and timer.
function Rules.canProject(p,id)
    local n=Rules.level(p)
    if n==nil then return false,"invalid_progress" end
    local row=projects[n]
    if not row or id~=row.id then return false,"not_current_project" end
    local eligible,why=Rules.eligible(p)
    if not eligible then return false,why end
    if p.completed and p.completed[row.receipt]==true then return false,"already_complete" end
    return true,"ready"
end

function Rules.project(p)
    local n=Rules.level(p)
    if n==nil then return nil,false,"invalid_progress" end
    local row=projects[n]
    if not row then return nil,false,"no_project" end
    local ok,why=Rules.canProject(p,row.id)
    return row,ok,why
end

function Rules.snapshot(p)
    local n=Rules.level(p)
    local eligible,gateReason=Rules.eligible(p)
    local nextRow,canPurchase,purchaseReason=Rules.next(p)
    local projectRow,canProject,projectReason=Rules.project(p)
    local credits=type(p)=="table" and validCredits(p) and p.credits or nil
    local reserve=Rules.reserve(p)
    local remaining=credits and nextRow and credits-nextRow.price or nil
    return {level=n,valid=n~=nil,eligible=eligible,gateReason=gateReason,
        nextLevel=nextRow and nextRow.level,nextPrice=nextRow and nextRow.price,
        nextTitle=nextRow and nextRow.title,nextBenefit=nextRow and nextRow.benefit,
        canPurchase=canPurchase,purchaseReason=purchaseReason,
        credits=credits,recommendedReserve=reserve,remaining=remaining,
        lowReserve=remaining~=nil and remaining>=0 and remaining<reserve,
        projectId=projectRow and projectRow.id,projectTitle=projectRow and projectRow.title,
        projectObjective=projectRow and projectRow.objective,projectSeconds=projectRow and projectRow.seconds,
        canProject=canProject,projectReason=projectReason,
        supplierBlueprint=n==Rules.maxLevel}
end

return table.freeze(Rules)
