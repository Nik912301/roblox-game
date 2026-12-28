from xml.etree import ElementTree as ET
import sys
doc=ET.parse(sys.argv[1])
model,=[m for m in doc.iter("Item") if m.get("class")=="Model" and m.findtext("Properties/string[@name='Name']")=="Haven"]
for p in model.findall("Item/Properties"):
    prop={e.get("name"): e for e in p}
    print("block("+",".join([prop["Material"].text]+[e.text for key in ["CFrame","size"] for e in prop[key]])+")")
