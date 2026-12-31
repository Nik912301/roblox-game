// Exact base modules + narrow Atlas candidate and existing targeted wholesale suite.
import {createRequire} from 'node:module';import {pathToFileURL} from 'node:url';
import {join,resolve} from 'node:path';import {readFileSync} from 'node:fs';import {execFileSync} from 'node:child_process';import {strict as assert} from 'node:assert';
const root=resolve(process.argv[2]),draft=resolve(process.argv[3]);const read=p=>readFileSync(p,'utf8').replace(/\r\n/g,'\n');const require=createRequire(import.meta.url);
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web',{paths:[join(root,'qa')]})));
let shim=read(join(root,'qa/fixtures/flight-shim.lua')).replace('--STATION--',()=>execFileSync('python',['-B',join(root,'qa/fixtures/station.py'),join(root,'Perigee-Freight-Works.rbxlx')],{encoding:'utf8'}));let modules='local os=table.clone(os)\nos.time=function() return 3600 end\n';
for(const name of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','Profile','PortHubGeometry','Obstacles','Collisions','Flight','StationProduction','TycoonManual','Raid','Combat','World']){
 const dir=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry'].includes(name)?'Shared':'Server';modules+='modules.'+name+'=(function()\n'+read(join(name==='Atlas'?draft:root,'src/'+dir+'/'+name+'.lua'))+'\nend)()\n';}
const body=read(join(draft,'tests/LateCargoDepth.server.lua'));const source=shim.replace('--MODULES--',()=>modules+'do\n'+body+'\nend');
const vm=await LuauState.createAsync();try{const result=(await vm.loadstring(source,'stable buyer depth',true)()).join(' ');console.log(result);assert(result.includes('PASS established stable buyer depth'));}catch(e){const line=Number(String(e).match(/:(\d+):/)?.[1]);console.log(source.split('\n').slice(line-3,line+2).join('\n'));throw e}finally{vm.destroy()}
