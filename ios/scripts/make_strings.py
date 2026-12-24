#!/usr/bin/env python3
"""Writes Shared/Localizable.xcstrings from Localization/<language>.json (English key -> translation).

German (de.json) is the reference: its keys are the app's texts. Every other file must have the same keys.
"""
import glob, json, os

IOS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
langs = {os.path.basename(p)[:-5]: json.load(open(p, encoding="utf-8"))
         for p in sorted(glob.glob(os.path.join(IOS, "Localization", "*.json")))}
keys = sorted(langs["de"])
catalog = {"sourceLanguage": "en", "version": "1.0", "strings": {
    k: {"localizations": {lang: {"stringUnit": {"state": "translated", "value": texts[k]}} for lang, texts in langs.items() if k in texts}}
    for k in keys}}
with open(os.path.join(IOS, "Shared", "Localizable.xcstrings"), "w", encoding="utf-8") as f:
    json.dump(catalog, f, ensure_ascii=False, indent=2)
    f.write("\n")
print(len(keys), "texts,", ", ".join(langs))
