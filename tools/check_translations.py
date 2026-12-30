#!/usr/bin/env python3
"""Checks that every text of the app is in the catalogue, with its English translation. Run it after a Debug build, or with the folder of another build."""
import glob, json, os, sys
folder = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else "build/dd/Build/Intermediates.noindex/BlackBambu.build/Debug/BlackBambu.build"
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
catalogue = json.load(open("App/Resources/Localizable.xcstrings", encoding="utf8"))["strings"]
keys = set()
for f in glob.glob(folder + "/**/*.stringsdata", recursive=True):
    for entries in json.load(open(f)).get("tables", {}).values():
        keys |= {e["key"] for e in entries}
missing = [k for k in sorted(keys) if k not in catalogue]
unused = [k for k in catalogue if k not in keys]
dashes = [k for k, v in catalogue.items() if "\u2014" in json.dumps(v, ensure_ascii=False) + k]
print(f"{len(keys)} texts, {len(missing)} without a translation, {len(unused)} unused, {len(dashes)} with an em dash")
if not keys: print("   no build found in", folder)
for k in missing + unused + dashes: print("  ", k)
sys.exit(bool(missing or dashes or not keys))
