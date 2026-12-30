#!/usr/bin/env python3
"""Refuses a version without an entry in CHANGELOG.md and CHANGELOG.fr.md, or two files that do not say the same thing."""
import os, re, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
version = re.search(r'MARKETING_VERSION: "([^"]+)"', open("project.yml", encoding="utf8").read())[1]
problems, versions = [], []
for file in ("CHANGELOG.md", "CHANGELOG.fr.md"):
    text = open(file, encoding="utf8").read()
    parts = re.split(r"^## \[([^\]]+)\](.*)$", text, flags=re.M)
    entries = {parts[i]: (parts[i + 1], parts[i + 2]) for i in range(1, len(parts), 3)}
    versions.append([(v, len(re.findall(r"^- ", body, re.M))) for v, (_, body) in entries.items() if v[0].isdigit()])
    if version not in entries: problems.append(f"{file}: no entry for {version}"); continue
    date, body = entries[version]
    if not re.fullmatch(r" - \d{4}-\d{2}-\d{2}", date): problems.append(f"{file}: {version} has no date")
    if not re.search(r"^- \S", body, re.M): problems.append(f"{file}: the entry of {version} is empty")
    if "\u2014" in text: problems.append(f"{file}: an em dash")
if versions[0] != versions[1]: problems.append("the two files do not have the same versions, or not the same number of lines")
print("\n".join(problems) or f"changelog: {version} is in both languages")
sys.exit(bool(problems))
