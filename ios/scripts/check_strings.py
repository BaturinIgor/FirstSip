#!/usr/bin/env python3
"""Fails when text in the code has no German translation.

Usage: check_strings.py              quick look at the literals in the sources (Linux)
       check_strings.py <file.xliff>  what Xcode itself exported (macOS, the full check)
       check_strings.py --keys        print the keys found in the sources
"""
import json, os, re, sys, xml.etree.ElementTree as ET

IOS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SPEC = re.compile(r"%(?:\d+\$)?(?:lld|@)")
LIT = r'"((?:[^"\\]|\\\((?:[^()"]|"[^"]*"|\((?:[^()]|\([^()]*\))*\))*\)|\\.)*)"'
CALLS = ["Text", "Label", "Button", "Toggle", "Section", "Picker", "DatePicker", "TextField", "Stepper", "LabeledContent", "Link", "Menu",
         "IntentDescription", "navigationTitle", "accessibilityLabel", "accessibilityHint", "accessibilityValue", "alert",
         "confirmationDialog", "configurationDisplayName", "description", "value"]
PAT = re.compile(r"(?:\b(?:" + "|".join(CALLS) + r")\(|String\(localized: |LocalizedStringResource = )" + LIT)


def source_keys():
    keys = set()
    for root, _, files in os.walk(IOS):
        if "Tests" in root or "/Core" in root or "build" in root:
            continue
        for name in files:
            if name.endswith(".swift"):
                keys |= set(PAT.findall(open(os.path.join(root, name), encoding="utf-8").read()))
    return keys


def normal(k):
    return re.sub(r"\\\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)", "%", k)


if __name__ == "__main__":
    if sys.argv[1:] == ["--keys"]:
        print("\n".join(sorted(source_keys())))
        sys.exit(0)
    strings = json.load(open(os.path.join(IOS, "Shared", "Localizable.xcstrings"), encoding="utf-8"))["strings"]
    bad = []
    if len(sys.argv) > 1:
        ns = {"x": "urn:oasis:names:tc:xliff:document:1.2"}
        units = 0
        for f in ET.parse(sys.argv[1]).getroot().findall("x:file", ns):
            if not f.get("original", "").endswith("Localizable.xcstrings"):
                continue
            for u in f.iter("{%s}trans-unit" % ns["x"]):
                units += 1
                source, target = u.find("x:source", ns), u.find("x:target", ns)
                if source.text and re.search(r"[A-Za-z]{2}", SPEC.sub("", source.text)) and (target is None or not target.text):
                    bad.append("no German: " + source.text)
        if not units:
            bad.append("Xcode exported no strings")
    else:
        keys = source_keys()
        have = {SPEC.sub("%", k) for k in strings}
        bad = ["no German: " + k for k in sorted(keys) if normal(k) not in have]
        used = {normal(k) for k in keys}
        bad += ["not used: " + k for k in sorted(strings) if SPEC.sub("%", k) not in used]
    import glob
    langs = sorted(os.path.basename(p)[:-5] for p in glob.glob(os.path.join(IOS, "Localization", "*.json")))
    for k, v in strings.items():
        for lang in langs:
            text = v.get("localizations", {}).get(lang, {}).get("stringUnit", {}).get("value")
            if text is None:
                # Xcode adds a key it finds in the code while building, or a language file misses the key.
                bad.append(f"no text in {lang}: " + k)
                continue
            # Same placeholders, in the same order unless numbered (%1$@).
            want, have = SPEC.findall(k), SPEC.findall(text)
            numbered = all("$" in h for h in have) and bool(have)
            strip = lambda xs: [re.sub(r"\d+\$", "", x) for x in xs]
            if numbered:
                order = sorted(have, key=lambda h: int(re.search(r"(\d+)\$", h).group(1)))
                ok = strip(order) == strip(want)
            else:
                ok = strip(have) == strip(want)
            if not ok:
                bad.append(f"placeholders differ in {lang}: " + k)
            if "..." in text or "\u2026" in text:
                bad.append(f"ellipsis in {lang}: " + k)
    print("\n".join(bad) or f"{len(strings)} texts, all in German")
    sys.exit(bool(bad))
