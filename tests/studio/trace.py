"""Read only local Studio test output. No full diagnostic dumps or external transfers."""
from pathlib import Path
from datetime import datetime, timezone,timedelta
from hashlib import sha256
import sys,re
folder=Path(__file__).resolve().parents[2]/'build'
assert len(sys.argv)==4
letter,log,stamp=sys.argv[1:]
assert re.fullmatch('[A-Z][0-9]?',letter)
assert re.fullmatch('[0-9a-fA-F]+',log)
files=list((Path.home()/'AppData/Local/Roblox/logs').glob('*Studio_'+log+'_*.log'))
assert len(files)==1
place=folder/('Mail-F5-'+letter+'.rbxlx')
started=datetime.fromisoformat(stamp).astimezone(timezone.utc)
tz=timezone(timedelta(hours=5))
records=[]
saw_file=False
for line in files[0].read_text(encoding="utf-8",errors="replace").splitlines():
    if not re.match(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d+Z',line):continue
    stamp=datetime.fromisoformat(line.split(',',1)[0].replace('Z','+00:00'))
    if stamp<started:continue
    if place.name in line:saw_file=True
    if '[CloudServer] PASS 16' in line and any('[CloudServer] PASS 16' in a for a in records):break
    hit=re.search(r'\[(?:Cloud(?:Server|Keys)?|Ward|Journey|Postal|Perigee)\].*|\[InterfaceCheck\] (?:buttons|overlap|version).*',line)
    if hit:
        records.append(stamp.astimezone(tz).strftime('%Y-%m-%d %H:%M:%S.%f')[:-3]+' '+hit[0].strip())
assert saw_file and records,'No matching session'
bounds=[int(x) for x in re.findall(r'buttons \d+ intersections (\d+)',"\n".join(records))]
header=[str(place), 'SHA256 '+sha256(place.read_bytes()).hexdigest(), 'Roblox Studio F5, local UTC+05:00, filtered CreatorOutput, '+files[0].name, f'HUD samples {len(bounds)}, button/chat intersections {sum(bounds)}']
path=place.with_suffix('.log')
path.write_text('\n'.join(header+records)+'\n',encoding='utf-8')
print(path.name,len(records),'events',header[-1])
for line in records:
    if 'FAIL' in line or '[Cloud] PASS live D1-D6' in line or '[Cloud] READY' in line:print(line)
print(records[-1])
