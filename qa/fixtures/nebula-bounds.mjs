// Local static geometry test. Reads actual Atlas/DebrisField from build.
import {createRequire} from 'node:module'
import {readFileSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {strict as assert} from 'node:assert'
const base=resolve(process.argv[2]||'.'); const data=resolve(process.argv[3]||join(base,'src/Shared/NebulaField.lua'));
const req=createRequire(import.meta.url);const {LuauState}=await import(pathToFileURL(req.resolve('luau-web',{paths:[join(base,'qa'),join(base,'../../.local/qa')]})));
const read=name=>readFileSync(join(base,name),'utf8').replace(/\r\n/g,'\n');
let shim=read('qa/fixtures/flight-shim.lua').replace('--STATION--','');
let modules='local Color3={fromRGB=function(r,g,b) return {R=r,G=g,B=b} end}\n';
for(const name of ['SettlementRules','PilotRaidRules','Atlas','DebrisField']) modules+='modules.'+name+'=(function()\n'+read('src/Shared/'+name+'.lua')+'\nend)()\n';
modules+='local N=(function()\n'+readFileSync(data,'utf8')+'\nend)()\n';
modules+=`local A,rocks=modules.Atlas,modules.DebrisField
assert(N.enabled==true)
local function segment(p,a,b)
    local axis=b-a
    local t=math.clamp((p-a):Dot(axis)/axis:Dot(axis),0,1)
    return (p-a-axis*t).Magnitude
end
local seen,count={},0
for _,id in ipairs({"nacre","thalas","rune","outlands","cinderReach"}) do
    local sys=A.systems[id]
    local rows=N[id]
    assert(sys and #rows>=1 and #rows<=2,"required system not enabled: "..id)
    local minSite,minLane,minObstacle,minEdge=math.huge,math.huge,math.huge,math.huge
    for i,row in ipairs(rows) do
        local p,r=row.center,row.radius
        count+=1
        assert(not seen[row.id]);seen[row.id]=true
        assert(r>=1400 and r<=2300 and row.inner>0 and row.inner<r*.5 and row.density>0 and row.density<=.5)
        assert(row.style=="arc" or row.style=="ribbon" or row.style=="fan")
        minEdge=math.min(minEdge,sys.edge-p.Magnitude-r)
        for j,site in ipairs(sys.sites) do
            local clearance=math.max(700,site.radius or 0,site.solid or 0)
            if site.settlement or site.raid then clearance=1500 end
            if id=="cinderReach" then
                if site.id=="port" then clearance=1800 elseif site.id=="gate" then clearance=1500 end
            end
            minSite=math.min(minSite,(p-site.pos).Magnitude-r-clearance)
            for k=1,j-1 do
                local lane=id=="cinderReach" and 800 or 220
                minLane=math.min(minLane,segment(p,site.pos,sys.sites[k].pos)-r-lane)
            end
        end
        for _,zone in ipairs(A.patrols) do
            if zone.system==id then minObstacle=math.min(minObstacle,(p-zone.pos).Magnitude-r-zone.r-500) end
        end
        local arena=id=="outlands" and A.settlement.arena or id=="cinderReach" and A.raid.arena
        if arena then minObstacle=math.min(minObstacle,(p-arena.pos).Magnitude-r-arena.r-arena.buffer) end
        for _,rock in ipairs(rocks[id]) do minObstacle=math.min(minObstacle,(p-rock.pos).Magnitude-r-rock.size-80) end
        for k=1,i-1 do assert((p-rows[k].center).Magnitude>r+rows[k].radius+1000,"overlapping clouds") end
    end
    assert(minEdge>=700,id..": system edge")
    assert(minSite>0,id..": landmark")
    assert(minLane>0,id..": lane")
    assert(minObstacle>0,id..": rock/arena/pirate")
    print(string.format("%s: %d clouds, margins site %.0f lane %.0f obstacle %.0f edge %.0f",id,#rows,minSite,minLane,minObstacle,minEdge))
end
assert(count==6)
print("PASS nebula data: 6 isolated cosmetic fields in 5 systems")
`;
shim=shim.replace('--MODULES--',modules);const vm=await LuauState.createAsync();const output=(await vm.loadstring(shim,'nebula bounds',true)()).join(' ');console.log(output); assert(output.includes('PASS'));
