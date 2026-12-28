from pathlib import Path
from xml.etree import ElementTree as ET
import hashlib, sys, re
here=Path(__file__).resolve().parent
root=here.parents[1]
data=(root/'Perigee.rbxlx').read_bytes()
assert hashlib.sha256(data).hexdigest()=='5cb2de39f4c944971cf35f7b52055de9eb75ddfcfe6529627cc6993ac70285aa'
doc=ET.fromstring(data)
def read(p): return p.read_text(encoding='utf-8')
def original(name):
    item,=[obj for obj in doc.iter('Item') if obj.findtext("Properties/string[@name='Name']")==name]
    return next(f for f in doc.iter('Item') if item in f)
def inject(where,key,source):
    isClient=where=='Pilot'
    node=ET.SubElement(original(where),"Item",{'class':'LocalScript' if isClient else 'Script','referent':'RBXQA'+key})
    props=ET.SubElement(node,"Properties")
    ET.SubElement(props,'string',name='Name').text=key
    ET.SubElement(props,'ProtectedString',name='Source').text='if not game:GetService("RunService"):IsStudio() then return end\n'+source
tests=root/'tests'
postal=here.parent
journey=read(tests/'Journey.client.lua')
journey=journey.replace('local function run()',read(here/'Checks.lua')+'\nlocal function run()').replace('course("lab") use()', 'course("lab") check("L/N/M",checkView) use()')
journey=journey[:journey.index('    UI.ward()\n    expect("archive"')]+read(here/'AfterC10.lua')+'\nend\n'+journey[journey.index('local ok,msg=xpcall(run'):]
inject('Pilot','CloudJourney',journey)
inject('Pilot','CloudBounds',read(tests/'Interface.client.lua'))
ward=read(tests/'Ward.server.lua')
ward=ward.replace('    local x=fresh()',read(postal/'PostalJourney.lua')+'\n    local x=fresh()')
ward=ward.replace('frames+=1','frames+=1 if frames%60==0 then task.wait() end').replace('for _=1,1400 do','for tick=1,1400 do if tick%60==0 then task.wait() end')
inject('Main','CloudWard',ward)
checks=read(postal/'Postal.server.lua').split('-- Exercise the real Storage')[0]
inject('Main','CloudChecks','local ok,msg=xpcall(function()\n'+checks.replace('print("PASS ','print("[CloudServer] PASS ')+'\nend,debug.traceback) if not ok then warn("[CloudServer] FAIL "..tostring(msg)) end')
out=ET.tostring(doc,encoding='utf-8',short_empty_elements=False)
reloaded=ET.fromstring(out)
for parent in reloaded.iter('Item'):
    for node in list(parent.findall('Item')):
        if node.get('referent','').startswith('RBXQACloud'):parent.remove(node)
assert ET.tostring(reloaded)==ET.tostring(ET.fromstring(data))
assert re.fullmatch(r'[A-Za-z0-9-]+',sys.argv[1])
folder=root/'build'
folder.mkdir(exist_ok=True)
path=folder/('Mail-F5-'+sys.argv[1]+'.rbxlx')
with path.open('xb') as f:f.write(out)
print('PASS 16 original scripts and map unchanged; added 4 Studio-only test scripts',path)
print('SHA256',hashlib.sha256(out).hexdigest())
