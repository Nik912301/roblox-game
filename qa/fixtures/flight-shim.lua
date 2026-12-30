local mt={}
local function v(x,y,z) return setmetatable({X=x,Y=y,Z=z},mt) end
function mt.__add(a,b) return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function mt.__sub(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function mt.__unm(a) return v(-a.X,-a.Y,-a.Z) end
function mt.__mul(a,b) if type(a)=="number" then a,b=b,a end return v(a.X*b,a.Y*b,a.Z*b) end
function mt.__div(a,b) return a*(1/b) end
function mt:Dot(b) return self.X*b.X+self.Y*b.Y+self.Z*b.Z end
function mt:Cross(b) local a=self return v(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
function mt:Lerp(b,t) return self+(b-self)*t end
function mt:Min(b) return v(math.min(self.X,b.X),math.min(self.Y,b.Y),math.min(self.Z,b.Z)) end
function mt:Max(b) return v(math.max(self.X,b.X),math.max(self.Y,b.Y),math.max(self.Z,b.Z)) end
function mt:Abs() return v(math.abs(self.X),math.abs(self.Y),math.abs(self.Z)) end
function mt.__index(a,k)
    if k=="Magnitude" then return math.sqrt(a:Dot(a)) end
    if k=="Unit" then return a/a.Magnitude end
    return mt[k]
end
local X,Y,Z,O=v(1,0,0),v(0,1,0),v(0,0,1),v(0,0,0)
local Vector3={new=v,zero=O,xAxis=X,yAxis=Y,zAxis=Z}
local cf={}
cf.__index=cf
local function frame(p,x,y,z) return setmetatable({Position=p,RightVector=x,up=y,back=z},cf) end
function cf:PointToObjectSpace(p)
    local d=p-self.Position
    return v(d:Dot(self.RightVector),d:Dot(self.up),d:Dot(self.back))
end
function cf:VectorToWorldSpace(p) return self.RightVector*p.X+self.up*p.Y+self.back*p.Z end
function cf.__mul(a,b)
    return frame(a.Position+a:VectorToWorldSpace(b.Position),a:VectorToWorldSpace(b.RightVector),a:VectorToWorldSpace(b.up),a:VectorToWorldSpace(b.back))
end
local CFrame={}
function CFrame.new(x,y,z) return frame(y and v(x,y,z) or x,X,Y,Z) end
function CFrame.lookAt(p,q)
    local z=(p-q).Unit
    local x=Y:Cross(z).Unit
    return frame(p,x,z:Cross(x),z)
end
function CFrame.Angles(a,b,c)
    local s,t,u=math.sin(a),math.sin(b),math.sin(c)
    local l,m,n=math.cos(a),math.cos(b),math.cos(c)
    return frame(O,X,v(0,l,s),v(0,-s,l))*frame(O,v(m,0,-t),Y,v(t,0,m))*frame(O,v(n,u,0),v(-u,n,0),Z)
end
local Random={new=function(seed)
    math.randomseed(seed)
    return {NextNumber=function(_,a,b) return a+math.random()*(b-a) end}
end}
local Enum={Material={Neon=288}}
local parts={}
local function block(mat,x,y,z,a,b,c,d,e,f,g,h,i,w,l,m)
    table.insert(parts,{Material=mat,Size=v(w,l,m),CFrame=frame(v(x,y,z),v(a,d,g),v(b,e,h),v(c,f,i)),IsA=function() return true end})
end
--STATION--
local workspace={Haven={GetChildren=function() return parts end}}
local modules={}
local function require(x) return assert(x,"module") end
local function copy(t)
    if type(t)~="table" then return t end
    local target={}
    for k,item in pairs(t) do target[k]=copy(item) end
    return target
end
-- Each offline world needs its own event id. Do not mask unknown services.
local fixtureGuid=0
local game={ReplicatedStorage={Perigee=modules},GetService=function(_,name)
    local service={JSONEncode=function(_,t) return copy(t) end,JSONDecode=function(_,t) return t end}
    if name=="HttpService" then
        function service:GenerateGUID()
            fixtureGuid+=1
            return "offline-event-"..fixtureGuid
        end
    end
    return service
end}
game.HttpService=game:GetService("HttpService")
local script={Parent=modules}
local out={}
local function print(x) table.insert(out,x) end
local function warn(x) error(x) end
local debug={traceback=function(x) return tostring(x) end}
--MODULES--
return table.concat(out,"\n")
