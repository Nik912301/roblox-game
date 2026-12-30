from pathlib import Path
import sys
import math
import xml.etree.ElementTree as ET

# Compare the actual authored model against the previous release, no Roblox engine.
current = Path(__file__).resolve().parents[2]
previous = Path(sys.argv[1])

def parts(root):
    return ET.parse(root / 'assets/models/Ochre.rbxmx').findall('.//Item[@class="Part"]')

def values(part):
    p = part.find('Properties')
    s = p.find('Vector3[@name="size"]')
    c = p.find('CoordinateFrame[@name="CFrame"]')
    return (int(p.findtext('token[@name="shape"]')),
            [float(s.findtext(k))/2 for k in 'XYZ'],
            [float(c.findtext(k)) for k in 'XYZ'],
            [[float(c.findtext(f'R{i}{j}')) for j in range(3)] for i in range(3)])

def bounds(items, axes):
    spans = []
    for a in axes:
        mins, maxs = [], []
        for part in items:
            shape, h, p, rot = values(part)
            n = [sum(a[i]*rot[i][j] for i in range(3)) for j in range(3)]
            c = sum(a[i]*p[i] for i in range(3))
            if shape == 0: extent = math.sqrt(sum((h[i]*n[i])**2 for i in range(3)))
            else:
                assert shape == 2
                extent = abs(h[0]*n[0])+math.hypot(h[1]*n[1], h[2]*n[2])
            mins.append(c-extent); maxs.append(c+extent)
        spans += [min(mins), max(maxs)]
    return spans

old, new = parts(previous), parts(current)
assert len(old) == len(new) == 8
for i, (a, b) in enumerate(zip(old, new)):
    assert a.attrib == b.attrib
    ap, bp = a.find('Properties'), b.find('Properties')
    ad = {k.attrib['name']: ET.tostring(k) for k in ap}
    bd = {k.attrib['name']: ET.tostring(k) for k in bp}
    assert ad.keys() == bd.keys()
    change = {k for k in ad if ad[k] != bd[k]}
    assert change <= ({'Material'} if i == 0 else set() if i == 7 else {'size', 'Material', 'Color3uint8'}), (i, change)
    assert int(bp.findtext('token[@name="Material"]')) == 896
    if i in range(1,7):
        ash, av, apos, arot = values(a); bsh, bv, bpos, brot = values(b)
        assert ash == bsh == 2 and apos == bpos and arot == brot
        assert all(x <= y for x,y in zip(bv,av)) and abs(bv[0]/av[0]-.35)<1e-6
        assert math.hypot(abs(bpos[1])+bv[0], bv[1]) <= 16.060001
assert values(old[0])==values(new[0]) and values(old[-1])==values(new[-1])
for axes in (((1,0,0),(0,1,0),(0,0,1)),((0,-1,0),(1,0,0),(0,0,1))):
    assert max(abs(a-b) for a,b in zip(bounds(old,axes),bounds(new,axes))) < 1e-6
print('PASS Amber 8 parts: geometry of body/satellite exact, contained bands, material Rock, AABB unchanged in both orientations')
