"""Check both real Play sessions and verify that the playtest copies only added QA."""
from pathlib import Path
from xml.etree import ElementTree as ET
import hashlib,re
from datetime import datetime
root=Path(__file__).resolve().parents[2]
folder=root/'build'
source=(root/'Perigee.rbxlx').read_bytes()
assert hashlib.sha256(source).hexdigest()=='5cb2de39f4c944971cf35f7b52055de9eb75ddfcfe6529627cc6993ac70285aa'
orig=ET.tostring(ET.fromstring(source))
for tag,choice,branch,money in [('A','Watch','relay',[490,490,500,510,510,530]),('B','Artel','mailbox',[490,430,520,530,530,550])]:
    place=folder/f'Mail-F5-{tag}.rbxlx'
    data=place.read_bytes()
    log=place.with_suffix('.log').read_text(encoding='utf-8')
    assert hashlib.sha256(data).hexdigest() in log
    doc=ET.fromstring(data)
    removed=set()
    for parent in doc.iter('Item'):
        for child in list(parent.findall('Item')):
            if child.get('referent','').startswith('RBXQACloud'):
                removed.add(child.get('referent'))
                parent.remove(child)
    assert len(removed)==4 and ET.tostring(doc)==orig
    assert 'FAIL' not in log and 'Pilot ready session' in log
    assert 'workspace.StreamingEnabled=false' in log and '[CloudServer] PASS 16' in log
    assert 'PASS N visible Lens' in log and 'PASS N distant Ice' in log
    assert 'PASS N planet blocks station' in log and 'PASS N empty, map fallback, L atlas and courses' in log
    pos=log.index('PASS live C01-C10, '+choice+', 485')
    for index,cash in enumerate(money,1):
        for needle in (f'OK K D{index}',f'PASS live D{index} repeat, balance {cash}'):
            pos=log.index(needle,pos)
    assert 'PASS live D1-D6 '+branch in log[pos:]
    assert 'OK wrong answer D1' in log and 'OK wrong answer D4' in log
    assert all(f'OK HUD D{i}' in log for i in [1,4,5])
    samples=[int(n) for n in re.findall(r'buttons \d+ intersections (\d+)',log)]
    assert samples and not any(samples)
    if tag=='A':
        assert 'L used=false guide=true' in log and 'N used=false guide=false map=false object=true' in log and 'M used=false guide=false map=true' in log
        def time(event):
            stamp=next(x[:23] for x in log.splitlines() if event in x)
            return datetime.fromisoformat(stamp)
        seconds=(time('PASS live recovery')-time('PASS live Amber impact')).total_seconds()
        assert 3.5<seconds<5
        print('PASS L/N/M actual keys, recovery %.3fs'%seconds)
    else:
        assert 'PASS D2 two reserved slots, zero saleable cells' in log
    print(tag,branch,'PASS fresh flight C10 then D1-D6, replays, letter, '+str(len(samples))+' HUD samples, 0 overlaps')
