local rayOps={}
local function direction(x,y,z)
    return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},rayOps)
end
sub=function(a,b) return direction(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
rayOps.__sub=sub
rayOps.__mul=function(a,n) return direction(a.X*n,a.Y*n,a.Z*n) end
rayOps.__index=function(a,k)
    if k=="Dot" then return function(u,v) return u.X*v.X+u.Y*v.Y+u.Z*v.Z end end
    if k=="Unit" then local m=a.Magnitude; return m==0 and direction(0,0,0) or direction(a.X/m,a.Y/m,a.Z/m) end
end
Vector3.zero=v3(0,0,0)
camera.CFrame={Position=Vector3.zero}
local RaycastParams={new=function() return {} end}
function workspace:FindFirstChild(name) return self[name] end
function workspace:Raycast(origin,ray,params)
    assert(params.FilterDescendantsInstances[1]==self.Haven)
    return self.hit
end
