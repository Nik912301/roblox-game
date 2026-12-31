local Catalog=require(script.Parent:WaitForChild("ActivityCatalog"))
local M={}
local rgb=Color3.fromRGB
local off=UDim2.fromOffset
local ice,white,steel,amber,ink,shade=rgb(94,235,238),rgb(234,244,253),rgb(153,177,200),rgb(255,185,101),rgb(7,15,28),rgb(16,31,49)
local labels={active="В работе",ready="Готово к сдаче",available="Доступно",locked="Закрыто",busy="Другой контракт",done="Выполнено"}
local categories={story="Сюжет",contract="Контракты",exploration="Исследования",trade="Добыча и торговля",combat="Бой",station="Станция"}
local edge=rgb(43,65,84)
local function part(parent,kind,name)
    local x=Instance.new(kind);x.Name=name;x.Parent=parent;return x
end
local function rect(parent,name,c,alpha)
    local x=part(parent,"Frame",name);x.BackgroundColor3=c;x.BackgroundTransparency=alpha or 0;x.BorderSizePixel=0;return x
end
local function label(parent,name,txt,c,size)
    local x=part(parent,"TextLabel",name);x.BackgroundTransparency=1;x.Text=txt;x.TextColor3=c;x.Font=Enum.Font.GothamMedium
    x.TextXAlignment=Enum.TextXAlignment.Left;x.TextYAlignment=Enum.TextYAlignment.Center;x.TextSize=size or 15;x.TextWrapped=true;return x
end
local function button(parent,name,txt,fn)
    local x=part(parent,"TextButton",name);x.BackgroundColor3=shade;x.BorderSizePixel=0;x.Text=txt;x.TextColor3=ice
    x.Font=Enum.Font.GothamBold;x.TextSize=14;x.TextWrapped=true;x.Activated:Connect(fn);return x
end
local function bounds(x,a,b,w,h) x.Position=off(a,b);x.Size=off(w,h) end
local function available(r) return r and (r.state=="active" or r.state=="ready" or r.state=="available") end
local function detail(r)
    return table.concat({r.detail or "", "Место: "..tostring(r.destination or "—"),"Прогресс: "..tostring(r.progress or "—"),
        "Риск: "..tostring(r.risk or "Не определён"),"Награда: "..tostring(r.reward or "—"),"Дальше: "..tostring(r.nextAction or "—")},"\n\n")
end
function M.new(parent,callbacks)
    local self={enabled=true,opened=false,collapsed=false,tab="all",category=0,modeFilter=false,rows={},selected=nil,pinned=nil}
    local screen=part(parent,"ScreenGui","PerigeeActivity")
    screen.IgnoreGuiInset=true;screen.ResetOnSpawn=false;screen.DisplayOrder=20
    local root=rect(screen,"ActivityRoot",ink,1);root.Size=UDim2.fromScale(1,1)
    local bar=rect(root,"TrackedGoal",ink,.12)
    local title=label(bar,"Goal","Задания",white,14)
    local progressTrack=rect(bar,"ProgressTrack",edge,.1)
    local progressFill=rect(progressTrack,"ProgressFill",ice,0)
    local action=button(bar,"Action","",function() self:act(true) end)
    local open=button(bar,"Journal","Журнал / U",function() self:toggle() end)
    local mini=button(bar,"Collapse","−",function() self.collapsed=not self.collapsed;self:layout();self:updateBar() end)
    local modal=rect(root,"ActivityJournal",ink,0);modal.Active=true;modal.Visible=false
    local head=label(modal,"Header","ЖУРНАЛ  /  ЗАДАНИЯ",white,22)
    local close=button(modal,"Close","Закрыть ×",function() self:close() end)
    local tabs={}
    for i,v in ipairs({{"all","Все задания"},{"work","В работе"},{"archive","Выполненные"}}) do
        tabs[i]=button(modal,"Filter"..v[1],v[2],function() self.tab=v[1];self.selected=nil;self:draw() end)
    end
    local cats={"Все типы","Сюжет","Контракты","Исследования","Добыча и торговля","Бой","Станция"}
    local keys={false,"story","contract","exploration","trade","combat","station"}
    local cat=button(modal,"Category","Все типы ▾",function() self.category=(self.category+1)%#cats;self.selected=nil;self:draw() end)
    local mode=button(modal,"Mode","Все места",function() self.modeFilter=not self.modeFilter;self.selected=nil;self:draw() end)
    local list=part(modal,"ScrollingFrame","Activities");list.BackgroundColor3=shade;list.BorderSizePixel=0;list.ScrollBarThickness=6;list.CanvasSize=off(0,0)
    local info=part(modal,"ScrollingFrame","Details");info.BackgroundColor3=shade;info.BorderSizePixel=0;info.ScrollBarThickness=6;info.CanvasSize=off(0,0)
    local dtitle=label(info,"DetailTitle","Выберите задание",white,18)
    local dstate=label(info,"DetailStatus","",ice,14)
    local body=label(info,"Description","",steel,15);body.TextYAlignment=Enum.TextYAlignment.Top
    local pin=button(modal,"Track","Отслеживать",function()
        local r=self.byId and self.byId[self.selected]
        if not available(r) then return end
        if self.pinned==r.id then self.pinned=nil else self.pinned=r.id end;self.explicit=true;self.collapsed=false;self:draw();self:updateBar()
    end)
    local go=button(modal,"OpenSection","Открыть раздел",function() self:act(false) end)
    self.modal=modal;self.bar=bar
    function self:layout()
        local w,h=root.AbsoluteSize.X,root.AbsoluteSize.Y
        if w<1 or h<1 then return end
        local small=w<600
        local rects=callbacks.hudRects()
        local l,r,t,b=callbacks.chatBounds()
        if r>l and b>t then table.insert(rects,{l,r,t,b}) end
        local origin=root.AbsolutePosition
        local ox,oy=origin and origin.X or 0,origin and origin.Y or 0
        local y=self.snapshot and self.snapshot.mode=="dock" and 62 or (small and 74 or 86)
        local rows={y}
        for _,q in ipairs(rects) do
            q[1]-=ox; q[2]-=ox; q[3]-=oy; q[4]-=oy
            local nextY=math.ceil(q[4]+6)
            if nextY>y and nextY+40<=h-6 then table.insert(rows,nextY) end
        end
        table.sort(rows)
        local x,width=8,118
        self.noSlot=true
        for _,row in ipairs(rows) do
            local cut={}
            for _,q in ipairs(rects) do
                if row<q[4]+6 and row+40>q[3]-6 then table.insert(cut,{q[1]-6,q[2]+6}) end
            end
            table.sort(cut,function(a,b) return a[1]<b[1] end)
            local a,room,left=8,0,8
            for _,q in ipairs(cut) do
                local z=math.min(w-8,q[1])-a
                if z>room then room,left=z,a end
                a=math.max(a,q[2])
            end
            if w-8-a>room then room,left=w-8-a,a end
            if row+40<=h and room>=118 then
                self.autoCompact=room<300
                width=(self.collapsed or self.autoCompact) and 118 or math.min(room,680)
                x=math.clamp(math.floor((w-width)/2),left,left+room-width)
                y=row; self.noSlot=false; break
            end
        end
        bar.Visible=self.snapshot~=nil and not self.noSlot and not self.hidden and not self.opened and not self.toastVisible
        self.narrow=width<450
        title.TextWrapped=not self.narrow
        if Enum.TextTruncate then title.TextTruncate=self.narrow and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None end
        bounds(bar,x,y,width,40)
        bounds(mini,width-28,3,25,30);bounds(open,width-118,3,85,30)
        local aw=self.narrow and 82 or 155
        bounds(action,width-124-aw,3,aw,30)
        bounds(title,8,2,math.max(1,width-132-aw),32)
        bounds(progressTrack,7,36,math.max(1,width-14),3)
        bounds(modal,0,0,w,h)
        local left,top=10,62 -- reserve native Roblox menu/title zone.
        bounds(head,left,top,w-130,34);bounds(close,w-114,top,104,34)
        for i,b in ipairs(tabs) do local tw=math.floor((w-24)/3);bounds(b,left+(i-1)*(tw+2),top+39,tw,32) end
        bounds(cat,left,top+75,math.floor((w-24)/2),32);bounds(mode,math.floor(w/2)+2,top+75,math.floor((w-24)/2),32)
        local start=top+112;local finish=h-53;local space=math.max(1,finish-start)
        local lw=small and w-20 or math.floor(w*.40)-14
        local lh=small and math.max(60,math.floor(space*.43)) or space
        local ix=small and 10 or lw+20;local iy=small and start+lh+5 or start
        local iw=small and w-20 or w-ix-10;local ih=math.max(1,finish-iy)
        bounds(list,left,start,lw,lh);bounds(info,ix,iy,iw,ih)
        bounds(dtitle,8,4,math.max(1,iw-22),42);bounds(dstate,8,47,math.max(1,iw-22),27)
        local bh=math.max(150,math.ceil(#body.Text/math.max(16,math.floor((iw-22)/8)))*22+110)
        bounds(body,8,79,math.max(1,iw-22),bh);info.CanvasSize=off(0,bh+90)
        local bw=math.floor((w-24)/2);bounds(pin,left,h-46,bw,36);bounds(go,left+bw+4,h-46,bw,36)
    end
    function self:filtered()
        local result={}
        for _,r in ipairs(self.rows) do
            local ok=self.tab=="archive" and r.state=="done" or self.tab=="work" and (r.state=="active" or r.state=="ready") or self.tab=="all" and r.state~="done"
            if ok and (self.category==0 or r.category==keys[self.category+1] or r.role==keys[self.category+1] or self.category==2 and r.section=="contracts") and (not self.modeFilter or callbacks.localRow(r,self.snapshot)) then table.insert(result,r) end
        end
        return result
    end
    function self:draw()
        if not self.opened then return end
        local rows=self:filtered();local valid=false
        for _,r in ipairs(rows) do if r.id==self.selected then valid=true end end
        if not valid then self.selected=rows[1] and rows[1].id end
        local old=list.CanvasPosition
        list:ClearAllChildren()
        local y=4
        for _,r in ipairs(rows) do
            local b=button(list,"Activity:"..r.id,(r.id==self.pinned and "◆ " or "")..r.title.."  •  "..(labels[r.state] or r.state),function()
                self.selected=r.id;info.CanvasPosition=Vector2.new(0,0);self:draw()
            end)
            b.TextXAlignment=Enum.TextXAlignment.Left;b.BackgroundColor3=r.id==self.selected and edge or ink
            b.TextColor3=(r.state=="locked" or r.state=="busy") and steel or white
            b.Position=off(4,y);b.Size=UDim2.new(1,-14,0,48);y+=52
        end
        if #rows==0 then local e=label(list,"Empty","Нет заданий в этом разделе",steel,15);e.Size=UDim2.new(1,-14,0,48) end
        list.CanvasSize=off(0,y);list.CanvasPosition=old
        local r=self.byId and self.byId[self.selected]
        dtitle.Text=r and r.title or "Выберите задание";dstate.Text=r and ((categories[r.category] or "Задание").."  •  "..(labels[r.state] or r.state)) or ""
        body.Text=r and detail(r) or "Задания обновляются после подтверждения игры."
        cat.Text=cats[self.category+1].." ▾";mode.Text=self.modeFilter and "Здесь / сейчас" or "Все места"
        for i,b in ipairs(tabs) do b.BackgroundColor3=({"all","work","archive"})[i]==self.tab and ice or shade;b.TextColor3=b.BackgroundColor3==ice and ink or white end
        pin.Text=r and self.pinned==r.id and "Снять отслеживание" or "Отслеживать";pin.Visible=available(r)
        go.Visible=r~=nil and r.state~="done" and callbacks.canSection(r,self.snapshot)
        go.Text="Открыть раздел"
        self:layout()
    end
    function self:act(fromBar)
        if self.hidden or (fromBar and (self.opened or self.toastVisible)) or (not fromBar and not self.opened) or not callbacks.fresh() then return end
        local id=fromBar and self.pinned or self.selected
        local old=self.byId and self.byId[id];if not old then return end
        local current
        for _,row in ipairs(Catalog.rows(self.snapshot,true)) do if row.id==id then current=row break end end
        if not current or current.state=="done" or current.state~=old.state or current.action~=old.action or current.section~=old.section then return end
        if fromBar then
            if not self.opened and available(current) then callbacks.act(current) end
        else
            if not callbacks.canSection(current,self.snapshot) then return end;self:close();callbacks.section(current)
        end
    end
    function self:updateBar()
        local r=self.byId and self.byId[self.pinned]
        local compact=self.collapsed or self.autoCompact
        title.Visible=not compact;action.Visible=not compact and available(r) and r.action~=nil and (r.action~="section" or callbacks.canSection(r,self.snapshot))
        title.Text=r and (r.title.."  •  "..tostring(r.progress or "")..(self.narrow and "" or "  •  "..tostring(r.nextAction or ""))) or "Задания • выберите цель"
        local names={launch="Вылет",oreCourse="Курс",stop="Стоп",use="Добыть",home="Домой",claim="Забрать",stationEnter="На базу",stationOrder="Заказать",stationLoad="Загрузить",stationExit="На корабль",section="Раздел"};action.Text=r and (names[r.action] or "") or "";mini.Text=self.collapsed and "+" or "−"
        local n,total
        if r then n,total=string.match(tostring(r.progress or ""),"^(%d+)%s*/%s*(%d+)") end
        n,total=tonumber(n),tonumber(total)
        progressTrack.Visible=not compact and n~=nil and total~=nil and total>0
        progressFill.Size=UDim2.fromScale(progressTrack.Visible and math.clamp(n/total,0,1) or 0,1)
    end
    function self:close()
        if not self.opened then return end
        self.opened=false;modal.Visible=false;callbacks.modal(false);bar.Visible=not self.noSlot and not self.hidden and not self.toastVisible
    end
    function self:toggle()
        if self.opened then self:close();return end
        if self.hidden or not callbacks.fresh() then return end
        self.opened=true;modal.Visible=true;bar.Visible=false;callbacks.modal(true);self:draw()
    end
    function self:update(s,blocked,toastVisible)
        self.toastVisible=toastVisible==true
        self.snapshot=s
        local danger=s.danger or s.rocketAlert or s.elitePhase or s.pvp
        if self.opened and (self.lastMode~=s.mode or self.lastSystem~=s.p.system) then self:close() end
        self.lastMode,self.lastSystem=s.mode,s.p.system
        self.hidden=blocked or s.mode=="down" or danger or not (s.mode=="dock" or s.mode=="space" or s.mode=="surface" or s.mode=="walk")
        if self.hidden then self:close() end
        bar.Visible=not self.hidden and not self.opened and not self.toastVisible
        self.rows=Catalog.rows(s,true);self.byId={}
        local sig={}
        for _,r in ipairs(self.rows) do self.byId[r.id]=r;table.insert(sig,r.id..":"..r.state..":"..tostring(r.progress)..":"..tostring(r.nextAction)..":"..tostring(r.action)..":"..tostring(r.detail)..":"..tostring(r.risk)..":"..tostring(r.destination)) end
        if self.pinned and not available(self.byId[self.pinned]) then self.pinned=nil end
        -- Default ore only while its authoritative contract is active; opt-out stays local.
        if not self.pinned and not self.explicit then
            local work=self.byId["station:manual"];local q=s.station and s.station.walk
            local ore=self.byId.ore
            if q and (q.canEnter or s.mode=="walk") and available(work) then self.pinned=work.id
            elseif s.p.system=="nacre" and ore and (ore.state=="active" or ore.state=="ready") then self.pinned=ore.id end
        end
        if self.opened and self.signature~=table.concat(sig,"|") then self:draw() end
        self.signature=table.concat(sig,"|");self:layout();self:updateBar()
    end
    root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() self:layout();self:updateBar() end)
    bar.Visible=false
    return self
end
return M
