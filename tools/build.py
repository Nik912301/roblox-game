"""Assemble the local Perigee place from its inert world, models and Luau sources."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import re
import wave
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / 'assets'
PLACE = ROOT / 'Perigee-Workshop-Studio.rbxlx'
RELEASE_SHA256 = None  # Local Studio build only


def require(valid, message):
    if not valid:
        raise ValueError(message)


def name(item):
    return item.findtext("Properties/string[@name='Name']")


def read_csv(path, delim=','):
    with path.open(encoding='utf-8-sig', newline='') as stream:
        return list(csv.DictReader(stream, delimiter=delim))


def cockpit_audio(folder):
    """Optional owner-configured original mono effects; no generated IDs."""
    path = folder / 'cockpit_sfx.json'
    if not path.exists():
        return {}
    files = {'ShieldHit': 'ShieldHit.wav', 'HullHit': 'HullHit.wav', 'Radio': 'EnemyRadio.wav'}
    manifest = json.loads(path.read_text('utf-8'))
    require(isinstance(manifest, dict) and set(manifest) <= set(files), 'Optional cockpit SFX keys')
    ids = {}
    for key, row in manifest.items():
        require(isinstance(row, dict) and set(row) in ({'file', 'sha256'}, {'file', 'sha256', 'id'}), 'Cockpit SFX record')
        require(row['file'] == files[key], 'Cockpit SFX filename')
        owner_id = row.get('id', '')
        require(isinstance(owner_id, str) and re.fullmatch(r'(?:[1-9][0-9]*)?', owner_id), 'Invalid cockpit SFX ID')
        require(isinstance(row['sha256'], str) and re.fullmatch(r'[0-9a-f]{64}', row['sha256']), 'Cockpit SFX digest')
        audio_path = folder / files[key]
        require(hashlib.sha256(audio_path.read_bytes()).hexdigest() == row['sha256'], 'Cockpit SFX digest mismatch')
        with wave.open(str(audio_path)) as wav:
            require(wav.getnchannels() == 1 and wav.getframerate() == 48000 and wav.getsampwidth() == 2 and
                    wav.getcomptype() == 'NONE' and 0 < wav.getnframes() <= 48000, 'Cockpit SFX PCM format')
            wav.setpos(wav.getnframes() - 1)
            require(len(wav.readframes(1)) == 2, 'Truncated cockpit SFX')
        if owner_id:
            ids[key] = owner_id  # supplied by owner, not evidence of access or load
    return ids


def configure_cockpit(source):
    """Adapt only the emitted source when at least one optional ID is present.
    With no optional ID, prior Fx and the entire assembled place stay identical.
    """
    pairs = (
        (
            '    s.PlaybackSpeed=pitch\n    s:Play()\n    -- Only a cue',
            '    local dedicated=ok and (k=="ShieldHit" or k=="HullHit" or k=="Radio")\n'
            '    if k=="Radio" then\n'
            '        local other=ok and backup.Radio or custom.Radio\n'
            '        if other then other:Stop() end\n'
            '    end\n'
            '    s.PlaybackSpeed=dedicated and 1 or pitch\n    s:Play()\n    -- Only a cue'
        ),
        (
            '    requestDuck(k,t)\n    return true\nend',
            '    requestDuck(k,t)\n    return true,dedicated==true\nend'
        ),
        (
            '    if cue("Radio",attack and .42 or .36,attack and 1.48 or 1.32,0,.62) then\n'
            '        task.delay(.20,function()\n'
            '            if radioEpoch==epoch and prevMode=="space" then\n'
            '                cue("RadioTail",attack and .32 or .25,attack and 1.12 or .88,0,.62)\n'
            '            end\n'
            '        end)',
            '    local played,dedicated=cue("Radio",attack and .42 or .36,attack and 1.48 or 1.32,0,.62)\n'
            '    if played then\n'
            '        if not dedicated then\n'
            '            task.delay(.20,function()\n'
            '                if radioEpoch==epoch and prevMode=="space" then\n'
            '                    cue("RadioTail",attack and .32 or .25,attack and 1.12 or .88,0,.62)\n'
            '                end\n'
            '            end)\n'
            '        end'
        ),
    )
    for before, after in pairs:
        require(source.count(before) == 1, 'Cockpit adapter source mismatch')
        source = source.replace(before, after)
    return source


def check_audio():
    folder = ASSETS / 'audio'
    events = json.loads((folder / 'mix.json').read_text('utf-8'))['events']
    table = read_csv(folder / 'events.csv')
    require(len(events) == len(table) == 12 and {r['event'] for r in table} == set(events), 'Audio events')
    clips = {'Orbit', 'Engine', 'Dock', 'Bump', 'UI', 'Boost', 'Cabin', 'Pressure', 'Warp'}
    require({r['clip'] for r in table} == clips, 'Clip list')
    for row in table:
        clip = events[row['event']]['clip']
        require(clip == row['clip'] and row['file'] == clip + '.wav', row['event'])
        require(row['SoundId'] == '', 'Local-only audio must not carry published IDs')
    manifest = json.loads((folder / 'manifest.json').read_text('utf-8'))
    ids = json.loads((folder / 'ids.json').read_text('utf-8'))
    require(set(ids) == set(manifest) == clips, 'Clip manifest')
    for clip in clips:
        require(isinstance(ids[clip], str) and re.fullmatch(r'(?:[1-9][0-9]*)?', ids[clip]), 'Invalid audio ID')
        require(hashlib.sha256((folder / (clip + '.wav')).read_bytes()).hexdigest() == manifest[clip]['sha256'], clip)
        with wave.open(str(folder / (clip + '.wav'))) as wav:
            require(wav.getnframes() > 0 and wav.getnchannels() == 2, clip)
            wav.setpos(wav.getnframes() - 1)
            require(len(wav.readframes(1)) == wav.getsampwidth() * 2, 'Truncated WAV ' + clip)
    ids.update(cockpit_audio(folder))
    return '{' + ','.join(k+'="'+v+'"' for k,v in sorted(ids.items()) if v) + '}'


def check_chapters(code):
    for csv_file, prefix, length, reward in [('ward','C',10,100), ('postal','D',6,45)]:
        rows = read_csv(ROOT / 'data' / (csv_file + '.csv'), ';')
        require(len(rows) == length and sum(int(r['credits']) for r in rows) == reward, csv_file)
        for i, row in enumerate(rows, 1):
            ident = f'C{i:02}' if prefix == 'C' else f'D{i}'
            require(row['id'] == ident, ident)
            system, site = row['site'].split('/')
            expected = dict(id=ident, system=system, site=site, title=row['title'],
                            unique=row.get('unique') or row['keepsake'])
            lines = [line for line in code.splitlines() if f'id="{ident}"' in line]
            require(len(lines) == 1, ident)
            for key, value in expected.items():
                require(f'{key}="{value}"' in lines[0], f'{ident} {key}')
            require(f"reward={row['credits']}," in lines[0], f'{ident} credits')


def attach_models(doc):
    folder, = [i for i in doc.iter('Item') if name(i) == 'CivilModels']
    require(not folder.findall('Item'), 'World template already contains models')
    path = ASSETS / 'models'
    records = json.loads((path / 'index.json').read_text('utf-8'))
    names = {m['name'] for m in records}
    require(len(names) == len(records) == 18 and names == {f.stem for f in path.glob('*.rbxmx')}, 'Models')
    total = 0
    for m in records:
        key = m['name']
        model, = ET.parse(path / (key + '.rbxmx')).findall('Item')
        require(name(model) == key and model.get('class') == 'Model', key)
        model.set('referent', m['model'])
        prefix, start = re.fullmatch(r'(.+?)(\d+)', m['first']).groups()
        parts = model.findall('Item')
        require(len(parts) == m['parts'] == len(list(model.iter('Item'))) - 1, key)
        for i, part in enumerate(parts, int(start)):
            require(part.get('class') == 'Part', f'Unexpected object in {key}')
            part.set('referent', prefix + str(i))
            for flag in ['Anchored', 'CanCollide', 'CanTouch', 'CanQuery', 'CastShadow']:
                value = part.findtext(f"Properties/bool[@name='{flag}']")
                require(value == ('true' if flag == 'Anchored' else 'false'), f'{key} {flag}')
        folder.append(model)
        total += len(parts)
    return total


def assemble():
    doc = ET.parse(ROOT / 'source/fixtures/world.xml').getroot()
    scripts = {name(item): item for item in doc.iter('Item')
               if item.get('class') in ('Script', 'ModuleScript', 'LocalScript')}
    files = list((ROOT / 'src').rglob('*.lua'))
    require(len(scripts) == len(files) == 42, 'Expected 42 script slots')
    shared, = [p for p in doc.iter('Item') if scripts['Atlas'] in list(p)]
    require(all(scripts[key] in list(shared) for key in ['SettlementRules', 'PilotRaidRules', 'RaidRepeatPolicy', 'StationPilotRules', 'TycoonDeliveryRules', 'NebulaField', 'UpgradeTree', 'PortHubGeometry']), 'Shared rules must be replicated with Atlas')
    server, = [p for p in doc.iter('Item') if scripts['Combat'] in list(p)]
    require(all(scripts[key] in list(server) for key in ['Raid', 'StationProduction', 'TycoonManual', 'FreightRoute', 'FreightEscort', 'StationWalkRules', 'StationBulkConsole', 'StationWalkController', 'FactoryRoomDetail']), 'Raid/Production must be server-only with Combat')
    parent, = [p for p in doc.iter('Item') if scripts['Pilot'] in list(p)]
    require(all(scripts[key] in list(parent) for key in ['Fx', 'Detail', 'RaidDetail', 'NebulaDetail', 'StationProductionDetail', 'UpgradeIcons', 'ActivityCatalog', 'ActivityUI', 'StationRoomLighting']), 'Client dependencies')
    remaining = set(scripts)
    for path in files:
        key = path.name.split('.')[0]
        remaining.remove(key)
        source = path.read_text('utf-8')
        require(source.strip(), f'Empty source {key}')
        slot = scripts[key].find("Properties/ProtectedString[@name='Source']")
        require(slot is not None and not slot.text, f'Missing or filled slot {key}')
        if key == 'Fx':
            require(source.count('{} -- CONFIG_IDS') == 1, 'Expected one audio ID table')
            config = check_audio()
            if re.search(r'(?:\{|,)(?:ShieldHit|HullHit|Radio)="[1-9][0-9]*"', config):
                source = configure_cockpit(source)
            source = source.replace('{} -- CONFIG_IDS', config)
        slot.text = source
        if key == 'Chapter':
            check_chapters(source)
    parts = attach_models(doc)
    ids = [item.get('referent') for item in doc.iter('Item')]
    require(None not in ids and len(ids) == len(set(ids)), 'Invalid XML referents')
    require(doc.findtext(".//Item[@class='Workspace']/Properties/bool[@name='StreamingEnabled']") == 'false',
            'Unexpected streaming settings')
    print(f'PASS 42 scripts, C01-C10 + D1-D6, 18 models ({parts} parts), 9 local WAVs')
    return ET.tostring(doc, encoding='utf-8', short_empty_elements=False)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, help='Write only to a new .rbxlx file')
    parser.add_argument('--release', action='store_true', help='Require the Frontier SHA-256')
    args = parser.parse_args()
    data = assemble()
    digest = hashlib.sha256(data).hexdigest()
    if args.release:
        raise ValueError('Studio-only test place. Release mode disabled.')
    path = args.output.resolve() if args.output else PLACE
    require(path.suffix == '.rbxlx', 'Output must be an .rbxlx file')
    if path.exists():
        require(path.read_bytes() == data, 'Different place exists. Use --output build/NewName.rbxlx')
        print('MATCH', path)
    else:
        require(not Path(str(path) + '.lock').exists(), 'Roblox Studio lock present')
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open('xb') as f:
            f.write(data)
        require(path.read_bytes() == data, 'Output verification failed')
        print('CREATED', path)
    print('SHA256', digest)


if __name__ == '__main__':
    main()
