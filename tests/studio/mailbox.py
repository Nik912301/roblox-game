"""Derive the alternative route, editing only the added client QA script."""
from pathlib import Path
from xml.etree import ElementTree as ET
import hashlib
here=Path(__file__).resolve().parents[2]/'build'
src=(here/'Mail-F5-A.rbxlx').read_bytes()
from release import release_bytes
check=ET.fromstring(src)
drivers=[]
for parent in check.iter('Item'):
    for node in list(parent.findall('Item')):
        if node.get('referent','').startswith('RBXQACloud'):
            drivers.append(node.get('referent'))
            parent.remove(node)
assert sorted(drivers)==['RBXQACloudBounds','RBXQACloudChecks','RBXQACloudJourney','RBXQACloudWard']
assert ET.tostring(check)==ET.tostring(ET.fromstring(release_bytes()))
doc=ET.fromstring(src)
target=doc.find(".//Item[@referent='RBXQACloudJourney']/Properties/ProtectedString[@name='Source']")
start=target.text
text=start.split('    -- Use the standard ship input remote')[0]
for old,new in [
    ('confirm(62)','confirm(61)'),('=="watch"','=="artel"'),('Watch, 485','Artel, 485'),
    ('Артель  /  бесплатно','Своя  /  −60 кр.'),('Спектр  /  Приглашения','Артель  /  Каталог'),
    ('490,490,500,510,510,530','490,430,520,530,530,550'),('12,22,30,41,52,60','12,21,30,41,51,60'),
    ('FireServer("postal",51)','FireServer("postal",52)'),
    ('Личная папка в архиве','Доска обмена открытками'),('=="relay"','=="mailbox"'),('=="sealed"','=="own"'),
    ('workspace.rune:FindFirstChild("Folio"),"folio and HUD"','workspace:FindFirstChild("Ward7") and workspace.thalas:FindFirstChild("Lantern"),"board and HUD"'),
    ('Мама узнала мой почерк','В ящике семь уже три рисунка'),
    ('state.p.credits==530','state.p.credits==550'),
    ('relay, Folio, letter, no D6 replay, 485 -> 530','mailbox, board, Lantern, letter, no D6 replay, 485 -> 550'),
    ('        if i==6 then','''        if i==2 then
            assert(A.reserved(state.p)==2 and state.p.cells==0 and hasVisible("Под накладную занято 2 т"))
            print("[Cloud] PASS D2 two reserved slots, zero saleable cells")
        end
        if i==3 then assert(A.reserved(state.p)==0) end
        if i==6 then'''),
]:
    assert old in text,old
    text=text.replace(old,new)
target.text=text+'''    link:FireServer("launch")
    expect("keys",function(s) return s.mode=="space" end)
    print("[Cloud] READY keyboard L/N/M")
end
'''+start[start.index('local ok,msg=xpcall(run'):]
output=ET.tostring(doc,encoding='utf-8',short_empty_elements=False)
target.text=start
assert ET.tostring(doc,encoding='utf-8',short_empty_elements=False)==src
with (here/'Mail-F5-B.rbxlx').open('xb') as f:f.write(output)
print('B client alternate QA only',hashlib.sha256(output).hexdigest())
