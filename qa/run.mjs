// Local Luau tests. No Studio process, network or live DataStore.
import {createRequire} from 'node:module'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {readFileSync,readdirSync} from 'node:fs'
import {join,dirname,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'
import {strict as assert} from 'node:assert'

const here=dirname(fileURLToPath(import.meta.url))
const root=dirname(here)
// Separate WASM heaps for server, UI and input tests. Run sequentially.
if(process.argv[2]!=='--suite'){
    const suites=process.argv.includes('--offline-flight')?['server','frontier','storage','transit','routes']:['server','frontier','storage','layout','controls']
    if(process.argv.includes('--extended')&&!suites.includes('routes')) suites.push('transit','routes')
    if(suites.includes('routes')) suites.push('ash-routes')
    const file=resolve(process.argv.slice(2).find(arg=>!arg.startsWith('--'))||join(root,'Perigee-Workshop-Studio.rbxlx'))
    const failures=[]
    for(const name of suites){
        try {
            execFileSync(process.execPath,[process.argv[1],'--suite',name,file],{stdio:'inherit',windowsHide:true})
        } catch { failures.push(name) }
    }
    if(failures.length) console.error('Failed suites:',failures.join(', '))
    process.exit(failures.length ? 1 : 0)
}
const suite=process.argv[3]
const serverCases=['EconomyPace','Survey','Commerce','Expedition','Economy','Ward','Postal','PostalTrade','MultiplayerNPC','ManualBoost','CivilRelayRoute']
// One process per scenario: the Luau WASM heap can retain allocated memory across tests.
if(suite==='server'){
    const failures=[]
    for(const name of ['compile',...serverCases.map(name=>'server:'+name)]){
        try{execFileSync(process.execPath,[process.argv[1],'--suite',name,process.argv[4]],{stdio:'inherit',windowsHide:true})}
        catch{failures.push(name)}
    }
    if(failures.length) console.error('Failed server scenarios:',failures.join(', '))
    process.exit(failures.length?1:0)
}
const require=createRequire(import.meta.url)
const luau=require.resolve('luau-web',{paths:[here,join(root,'.local/qa')]})
const {LuauState}=await import(pathToFileURL(luau))
const read=file=>readFileSync(join(root,file),'utf8').replace(/\r\n/g,'\n')
const fixture=file=>read('qa/fixtures/'+file)
const place=process.argv[4]
const station=execFileSync('python',['-B',join(here,'fixtures/station.py'),place],{encoding:'utf8',windowsHide:true})
const vm=await LuauState.createAsync()

function insert(source,tag,value){
    assert.equal(source.split(tag).length,2,'Expected one insertion point: '+tag)
    return source.replace(tag,()=>value)
}
async function run(label,source){
    const result=await vm.loadstring(source,label,true)()
    const out=result.join(' ')
    console.log(label,out)
    assert(out.includes('PASS')&&!out.includes('FAIL'),label)
}
function gui(id){
    let source=fixture('gui.lua').replace('SYSTEM_ID',id)
    const inputs={
        POSTALCAMERA:'tests/PostalCamera.lua',ATLAS:'src/Shared/Atlas.lua',
        CHAPTER:'src/Shared/Chapter.lua',UI:'src/Client/UI.lua',
        SURVEYUI:'tests/SurveyUI.lua',POSTALUI:'tests/PostalUI.lua'
    }
    for(const [tag,file] of Object.entries(inputs)){
        const content=read(file)
        // The layout fixture supplies its own Atlas binding.
        const body=tag==='CHAPTER'?content.replace(/^local A=require\([^\n]+\)\n/,''):content
        source=insert(source,'--'+tag+'--',body)
    }
    const trees=[['UpgradeTree','src/Shared/UpgradeTree.lua'],['SettlementRules','src/Shared/SettlementRules.lua'],['UpgradeIcons','src/Client/UpgradeIcons.lua']].map(([name,file])=>
        'game.ReplicatedStorage.Perigee.'+name+'=(function()\n'+read(file)+'\nend)()').join('\n')
    return insert(source,'--TREE_MODULES--',trees)
}

function compile(){
    let count=0
    for(const dir of ['src/Client','src/Shared','src/Server','tests','tests/studio']){
        for(const name of readdirSync(join(root,dir)).filter(x=>x.endsWith('.lua'))){
            vm.loadstring(read(dir+'/'+name),name,true)
            count++
        }
    }
    console.log('PASS Luau compilation',count,'files')
}

async function check(){
    const shim=insert(fixture('flight-shim.lua'),'--STATION--',station)
    if(suite==='layout'){
        for(const id of ['nacre','thalas','rune']) await run(id,gui(id))
        return
    }
    if(suite==='controls'){
        const math=shim.split('local Random=')[0]
        return run('Controls',math+insert(fixture('controls.lua'),'--PILOT--',read('src/Client/Pilot.client.lua')))
    }
    let modules=''
    for(const name of ['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','Profile','PortHubGeometry','Obstacles','Collisions','Flight','StationProduction','TycoonManual','FreightRoute','FreightEscort','Raid','Combat','World']){
        const dir=['SettlementRules','PilotRaidRules','RaidRepeatPolicy','StationPilotRules','TycoonDeliveryRules','Atlas','Chapter','DebrisField','PortHubGeometry'].includes(name)?'Shared':'Server'
        modules+='modules.'+name+'=(function()\n'+read('src/'+dir+'/'+name+'.lua')+'\nend)()\n'
    }
    async function server(name,body){
        // Reproducible phase zero for the pace scenario; all production
        // code still uses the same server-side os.time() entry point.
        const clock=(name==='EconomyPace'||name==='DangerProgression'||name==='LateCargoDepth')?"local os=table.clone(os)\nos.time=function() return 3600 end\n":""
        const timed=name==='UpgradeProgression'?"local mockTime=3600\nlocal os=table.clone(os)\nos.time=function() return mockTime end\n":clock
        await run(name,insert(shim,'--MODULES--',timed+modules+'do\n'+body+'\nend'))
    }
    if(suite==='transit'){
        await server('Transit',read('tests/Transit.server.lua'))
        return server('Boost cargo','local boostTransit=true\n'+read('tests/PostalTrade.server.lua'))
    }
    if(suite==='ash-routes') return server('Ash corridors',fixture('ash-routes.lua'))
    if(suite==='routes'){
        await server('FlightQA',read('tests/FlightQA.server.lua'))
        return server('All routes',fixture('routes.lua'))
    }
    if(suite==='danger-progression') return server('DangerProgression',read('tests/DangerProgression.server.lua'))
    if(suite==='scout-radio') return server('ScoutRadio',read('tests/ScoutRadio.server.lua'))
    if(suite==='upgrade-progression') return server('UpgradeProgression',read('tests/UpgradeProgression.server.lua'))
    if(suite==='science-license') return server('ScienceLicense',read('tests/ScienceLicense.server.lua'))
    if(suite==='speed-relay') return server('SpeedRelay',read('tests/SpeedRelay.server.lua'))
    if(suite==='late-cargo-depth') return server('LateCargoDepth',read('tests/LateCargoDepth.server.lua'))
    if(suite==='frontier') return server('Frontier',read('tests/Frontier.server.lua'))
    if(suite==='storage') return server('Storage',insert(fixture('storage.lua'),'--STORAGE--',read('src/Server/Storage.lua')))
    if(suite==='compile'){compile();return}
    assert(suite.startsWith('server:')&&serverCases.includes(suite.slice(7)),'Unknown suite: '+suite)
    for(const name of [suite.slice(7)]){
        let test=read('tests/'+name+'.server.lua')
        if(name==='Ward'){
            const after='print("[Ward] PASS route via 3 systems, full hold, 435 -> 510 -> 540 -> 565")'
            test=insert(test,after,after+'\n'+read('tests/PostalJourney.lua'))
        }
        if(name==='Postal') test=insert(test,'--MOCK-STORAGE--',read('src/Server/Storage.lua'))
        await server(name,test)
    }
}
try{
    await check()
}finally{
    vm.destroy()
}
