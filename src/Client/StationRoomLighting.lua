-- Owner-calibrated, client-local interior lighting. No UI, remote or saved state.
local Lighting=game:GetService("Lighting")
local Workspace=game:GetService("Workspace")
local M={}
local values={hangar=2.00,factory=2.50,loading=2.25,warehouse=1.00,command=2.50,captain=1.75,crew=.50,corridor=1.75}
local map={Hangar="hangar",Factory="factory",CargoHold="loading",Warehouse="warehouse",CommandCentre="command",
    QuietCorridor="corridor",RingJunction="corridor",IndustrialCorridor="corridor",ExpansionReserve="corridor"}
local function roomId(model)
    if not model:IsA("Model") then return end
    local tag=model:GetAttribute("StationRoomId")
    if values[tag] then return tag end
    if model.Name=="Cabin_-145_-34" then return "captain" end
    if string.sub(model.Name,1,6)=="Cabin_" then return "crew" end
    return map[model.Name]
end
local function ownedModel(center)
    if not center then return end
    for _,m in ipairs(Workspace:GetChildren()) do
        if m:IsA("Model") and string.match(m.Name,"^PersonalStation_%d+$") then
            local spawn=m:FindFirstChild("PrivateSpawn")
            local shell=m:FindFirstChild("ShipyardR2")
            if spawn and spawn:IsA("BasePart") and shell and shell:IsA("Model") then
                local delta=spawn.Position-center
                if math.abs(delta.X)<212 and math.abs(delta.Z)<127 and math.abs(delta.Y)<6 then return m,shell end
            end
        end
    end
end
local function tint(base,mul)
    return Color3.new(math.clamp(base.R*mul,0,.78),math.clamp(base.G*mul,0,.80),math.clamp(base.B*mul,0,.83))
end
function M.new()
    local self={original={},current=nil,group={},nextCheck=0}
    function self:applyLight(l,row)
        if not l.Parent then return end
        local value=values[row.id]
        -- Never change Enabled or visibility; locked-room entitlement is authoritative.
        l.Brightness=row.brightness*value
        l.Range=math.min(60,row.range*math.sqrt(value))
    end
    function self:applyAmbient()
        if not self.baseline or not self.current then return end
        local b=self.baseline;local value=values[self.current]
        local factor=math.sqrt(value)
        Lighting.Ambient=tint(b.ambient,factor)
        Lighting.OutdoorAmbient=tint(b.outdoor,math.min(1.7,factor))
        Lighting.ExposureCompensation=math.clamp(b.exposure+.26*(value-1),-.8,.65)
    end
    function self:restoreModel()
        if self.added then self.added:Disconnect();self.added=nil end
        for l,row in pairs(self.original) do
            if l.Parent then l.Brightness=row.brightness;l.Range=row.range end
        end
        self.original={};self.group={};self.model,self.shell=nil,nil
    end
    function self:remember(l)
        if not self.shell or self.original[l] or not (l:IsA("PointLight") or l:IsA("SurfaceLight") or l:IsA("SpotLight")) then return end
        local node=l.Parent
        while node and node~=self.shell and node.Parent~=self.shell do node=node.Parent end
        if not node or node==self.shell then return end
        local id=roomId(node)
        if not id then return end
        local row={id=id,brightness=l.Brightness,range=l.Range};self.original[l]=row;self:applyLight(l,row)
    end
    function self:attach(model,shell)
        self:restoreModel();self.model,self.shell=model,shell
        for _,m in ipairs(shell:GetChildren()) do
            local id=roomId(m);local floor=id and m:FindFirstChild("RoomFloor")
            if floor and floor:IsA("BasePart") then table.insert(self.group,{id=id,floor=floor}) end
        end
        for _,l in ipairs(shell:GetDescendants()) do self:remember(l) end
        self.added=shell.DescendantAdded:Connect(function(l) self:remember(l) end)
    end
    function self:roomAt(pos,view)
        if view and values[view.id] then return view.id end
        if not pos then return end
        for _,g in ipairs(self.group) do
            if g.floor.Parent then
                local p=g.floor.CFrame:PointToObjectSpace(pos)
                if math.abs(p.X)<=g.floor.Size.X/2+.1 and math.abs(p.Z)<=g.floor.Size.Z/2+.1 then return g.id end
            end
        end
        return "corridor"
    end
    function self:leave()
        self:restoreModel()
        if self.baseline then
            local b=self.baseline;Lighting.Ambient=b.ambient;Lighting.OutdoorAmbient=b.outdoor;Lighting.ExposureCompensation=b.exposure
        end
        self.baseline=nil;self.current=nil;self.center=nil;self.nextCheck=0
    end
    function self:update(q,pos,view,now)
        if not q or not q.active or q.phase~="active" or not q.center then
            if self.baseline then self:leave() end
            return
        end
        if self.center and (self.center.X~=q.center.X or self.center.Y~=q.center.Y or self.center.Z~=q.center.Z) then self:leave() end
        self.center=q.center
        if not self.baseline then
            -- Scene.walkLighting(true) already established the local interior baseline.
            self.baseline={ambient=Lighting.Ambient,outdoor=Lighting.OutdoorAmbient,exposure=Lighting.ExposureCompensation}
        end
        if now>=self.nextCheck then
            self.nextCheck=now+.25
            if not self.model or not self.model.Parent then
                local model,shell=ownedModel(q.center)
                if model then self:attach(model,shell) end
            end
        end
        if not self.model then return end
        local room=self:roomAt(pos,view)
        if room and self.current~=room then self.current=room;self:applyAmbient() end
    end
    return self
end
return M
