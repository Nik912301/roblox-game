import {createRequire} from 'node:module';
import {readFileSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {strict as assert} from 'node:assert';
const base=resolve(process.argv[2]);const require=createRequire(join(base,'qa/package.json'));const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));
const scene=readFileSync(join(base,'src/Client/Scene.lua'),'utf8');const a=scene.indexOf('local walkLight\nfunction Scene.walkLighting'),b=scene.indexOf('local sceneId,sceneSurface',a);assert(a>=0&&b>a);
const code=`local Scene={}
local function rgb(r,g,b) return {r,g,b} end
local Light={Brightness=2.2,Ambient=rgb(98,109,149),OutdoorAmbient=rgb(152,167,197),ColorShift_Top=rgb(183,255,205),ColorShift_Bottom=rgb(4,5,6),ExposureCompensation=.3,GlobalShadows=false}
local glow={Intensity=.44,Parent=Light,IsA=function(_,kind) return kind=="BloomEffect" end};local sky={Intensity=.7,Parent=Light,IsA=function() return false end}
function Light:GetChildren() return {glow,sky} end
local old=table.clone(Light)
`+scene.slice(a,b)+`
Scene.walkLighting(true);assert(Light.Brightness==1.05 and Light.ExposureCompensation==-.2 and glow.Intensity==.08 and sky.Intensity==.7)
local dim=Light.Ambient;Scene.walkLighting(true);assert(Light.Ambient==dim,"reentered lighting changed state")
Scene.walkLighting(false);for k,v in pairs(old) do assert(Light[k]==v,"not restored "..k) end;assert(glow.Intensity==.44)
Scene.walkLighting(false);assert(Light.Brightness==old.Brightness)
Scene.walkLighting(true);glow.Parent=nil;Scene.walkLighting(false);assert(Light.Ambient==old.Ambient)
return "PASS walk-only neutral lighting; exact orbit palette/Bloom restored, duplicate entry safe"`;
const vm=await LuauState.createAsync();const result=(await vm.loadstring(code,'walk lighting lifecycle',true)()).join(' ');console.log(result);assert(result.startsWith('PASS'));vm.destroy();
