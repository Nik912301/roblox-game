// Read-only local fixture; actual world modules, no live Studio. 
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync} from 'node:fs'
import {join,dirname,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'
const here=dirname(fileURLToPath(import.meta.url))
const root=resolve(process.argv[2]||join(here,'../..'))
const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n')
const require=createRequire(import.meta.url)
const luau=require.resolve('luau-web',{paths:[join(root,'qa'),join(root,'../../.local/qa'),join(root,'../../../qa'),join(root,'../../../.local/qa'),join(root,'../../../../.local/qa')]})
const {LuauState}=await import(pathToFileURL(luau))
const vm=await LuauState.createAsync()
const place=join(root,'Perigee-Frontier-Settlements.rbxlx')
let shim=read(join(root,'qa/fixtures/flight-shim.lua')).replace('--STATION--',()=>execFileSync('python',['-B',join(root,'qa/fixtures/station.py'),place],{encoding:'utf8',windowsHide:true}))
let modules=''
for(const name of ['SettlementRules','Atlas','Chapter','DebrisField','Profile','Obstacles','Collisions','Flight','Combat','World']){
    const dir=['SettlementRules','Atlas','Chapter','DebrisField'].includes(name)?'Shared':'Server'
    let source=read(name==='Atlas'&&process.argv[3]?process.argv[3]:join(root,'src/'+dir+'/'+name+'.lua'))
    if(name==='Atlas') source=source.replace('enabled=false,id="outlands"','enabled=true,id="outlands"').replace('arena={enabled=false','arena={enabled=true')
    modules+='modules.'+name+'=(function()\n'+source+'\nend)()\n'
}
const body=read(join(here,'settlement-gate.lua'))

try {
    const result=await vm.loadstring(shim.replace('--MODULES--',()=>modules+'do\n'+body+'\nend'),'Settlement gate routes',true)()
    console.log(result.join(' '))
}finally{vm.destroy()}
