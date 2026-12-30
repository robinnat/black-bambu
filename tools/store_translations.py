#!/usr/bin/env python3
"""Puts the translations of tools/languages/<code>.json into the catalogues of the app. French (the key) and English are written in the catalogues themselves.

Refuses, without writing anything: a missing key, a key too many, different variables, a plural filled in wrong, an em dash, the name of the app misspelled.
The name is "Black Bambu", in full. "Bambu" without "Black" only passes in "Bambu Lab", "Bambu Studio" and "Bambu Handy".
  tools/store_translations.py            checks and stores
  tools/store_translations.py --partial  stores what is there, to try a screen before everything is ready
"""
import json, os, re, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

LANGUAGES = ["de", "es", "it", "pt-BR", "ja", "zh-Hans", "ko"]
WITHOUT_SINGULAR = {"ja", "zh-Hans", "ko"}
CATALOGUES = {"Localizable": ("App/Resources/Localizable.xcstrings", (",", " : ")), "InfoPlist": ("App/Resources/InfoPlist.xcstrings", (",", ": "))}


def variables(text):
    """"%1$@", "%02lld": the place and the type. The padding with zeros may change from one language to another."""
    found, following = [], 1
    for place, kind in re.findall(r"%(?:(\d+)\$)?0?\d*(lld|@|%)", text):
        if kind == "%": continue
        found.append((int(place) if place else following, kind))
        following += 1
    return sorted(found)


def is_misnamed(text):
    """True for "Bamboo", "Black Bambu Lab", and "Bambu" alone."""
    brands = r"Bambu[ -](Lab|Studio|Handy)"
    rest = re.sub(rf"(?<!Black ){brands}", "", text)
    return bool(re.search(r"bamboo", text, re.I) or re.search(rf"Black {brands}|(?<!Black )Bambu", rest))


def unit(text): return {"stringUnit": {"state": "translated", "value": text}}


problems, is_partial = [], "--partial" in sys.argv
files = {l: json.load(open(f"tools/languages/{l}.json", encoding="utf8")) for l in LANGUAGES}
for name, (path, separators) in CATALOGUES.items():
    catalogue = json.load(open(path, encoding="utf8"))
    texts = {k: v for k, v in catalogue["strings"].items() if v.get("shouldTranslate", True)}
    for language in LANGUAGES:
        translations = files[language].get(name, {})
        problems += [f'{language}: missing "{k}"' for k in texts if k not in translations]
        problems += [f'{language}: one too many "{k}"' for k in translations if k not in texts]
        for key, entry in texts.items():
            if key not in translations: continue
            value, entries = translations[key], entry.setdefault("localizations", {})
            is_plural = "variations" in entries.get("en", {})
            if is_plural != isinstance(value, dict) or is_plural and set(value) != ({"other"} if language in WITHOUT_SINGULAR else {"one", "other"}):
                problems.append(f'{language}: plural filled in wrong "{key}"')
                continue
            # In the settings of the app, the key is not the text.
            model = key if name == "Localizable" else entries["fr"]["stringUnit"]["value"]
            english = re.findall(r'"value": "([^"]*)', json.dumps(entries.get("en", {}), ensure_ascii=False))
            if language == LANGUAGES[0] and any(is_misnamed(t) for t in [model, *english]): problems.append(f'fr or en: name of the app misspelled in "{key}"')
            for text in value.values() if is_plural else [value]:
                if not text.strip(): problems.append(f'{language}: empty "{key}"')
                if variables(text) != variables(model): problems.append(f'{language}: different variables "{key}": "{text}"')
                if "\u2014" in text: problems.append(f'{language}: em dash in "{key}"')
                if is_misnamed(text): problems.append(f'{language}: name of the app misspelled in "{key}": "{text}"')
            entries[language] = {"variations": {"plural": {n: unit(t) for n, t in sorted(value.items())}}} if is_plural else unit(value)
            entry["localizations"] = dict(sorted(entries.items()))
    if not problems or is_partial:
        with open(path, "w", encoding="utf8") as f: f.write(json.dumps(catalogue, ensure_ascii=False, indent=2, separators=separators) + "\n")
    print(f"{name}: {len(texts)} texts, {len(LANGUAGES)} languages")
for problem in problems: print("  ", problem)
sys.exit(bool(problems) and not is_partial)
