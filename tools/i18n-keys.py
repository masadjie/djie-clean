#!/usr/bin/env python3
"""List every L("…") text in Sources and check i18n/en.json.

  python3 tools/i18n-keys.py            # report missing / unused English entries
  python3 tools/i18n-keys.py --missing  # print missing keys as JSON ({"key": ""}) to translate
  Add --ios to check the iPhone app (ios/) instead of the Mac app.
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "Sources")
EN = os.path.join(ROOT, "i18n", "en.json")
if "--ios" in sys.argv:
    SRC = os.path.join(ROOT, "ios", "Sources")
    EN = os.path.join(ROOT, "ios", "Resources", "en.json")

LIT = re.compile(r'\bL\("((?:[^"\\]|\\.)*)"')

def unescape(s):
    return s.encode("utf-8").decode("unicode_escape").encode("latin-1").decode("utf-8") if "\\" in s else s

keys = set()
for d, _, files in os.walk(SRC):
    for f in files:
        if f.endswith(".swift"):
            for m in LIT.finditer(open(os.path.join(d, f), encoding="utf-8").read()):
                keys.add(unescape(m.group(1)))

table = json.load(open(EN, encoding="utf-8")) if os.path.exists(EN) else {}
missing = sorted(k for k in keys if k not in table)
unused = sorted(k for k in table if k.removesuffix("|1") not in keys)
bad = [k for k, v in table.items() if k.count("{}") != v.count("{}")]

if "--missing" in sys.argv:
    print(json.dumps({k: "" for k in missing}, ensure_ascii=False, indent=1))
else:
    print(f"{len(keys)} texts · {len(table)} translated · {len(missing)} missing · {len(unused)} unused · {len(bad)} placeholder mismatches")
    for k in missing[:50]: print("  missing:", k)
    for k in bad: print("  {} mismatch:", k)
    sys.exit(1 if missing or bad else 0)
