// Actual Pilot and current controls.lua fixture with optional override paths.
import {createRequire} from 'node:module';
import {readFileSync} from 'node:fs';
import {resolve,dirname,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {strict as assert} from 'node:assert';
const base=resolve(process.argv[2]||join(dirname(fileURLToPath(import.meta.url)),'../..'));
const pilot=process.argv[3]||join(base,'src/Client/Pilot.client.lua');
const fixture=process.argv[4]||join(base,'qa/fixtures/controls.lua');
const require=createRequire(join(base,'qa/package.json'));
const {LuauState}=await import(pathToFileURL(require.resolve('luau-web')));
const read=file=>readFileSync(file,'utf8').replace(/\r\n/g,'\n');
const shim=read(join(base,'qa/fixtures/flight-shim.lua')).split('local Random=')[0];
const body=read(fixture);assert.equal(body.split('--PILOT--').length,2);
const vm=await LuauState.createAsync();const output=(await vm.loadstring(shim+body.replace('--PILOT--',()=>read(pilot)),'controls-input-focus',true)()).join(' ');vm.destroy();assert(output.startsWith('PASS'));console.log(output);
