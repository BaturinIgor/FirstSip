#!/usr/bin/env python3
"""Writes Shared/Localizable.xcstrings from Localization/de.json (English key -> German)."""
import json, os

IOS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
de = json.load(open(os.path.join(IOS, "Localization", "de.json"), encoding="utf-8"))
catalog = {"sourceLanguage": "en", "version": "1.0",
           "strings": {k: {"localizations": {"de": {"stringUnit": {"state": "translated", "value": v}}}} for k, v in sorted(de.items())}}
with open(os.path.join(IOS, "Shared", "Localizable.xcstrings"), "w", encoding="utf-8") as f:
    json.dump(catalog, f, ensure_ascii=False, indent=2)
    f.write("\n")
print(len(de), "texts")
