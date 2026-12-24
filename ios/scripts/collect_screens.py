#!/usr/bin/env python3
"""Gives the screenshots Xcode exported their own names: collect_screens.py <exported dir> <out dir>"""
import json, os, re, shutil, sys

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
manifest = os.path.join(src, "manifest.json")
if not os.path.exists(manifest):
    sys.exit(0)
for test in json.load(open(manifest)):
    for a in test.get("attachments", []):
        name = a.get("suggestedHumanReadableName") or a.get("exportedFileName")
        ext = os.path.splitext(a["exportedFileName"])[1]
        # "de-due_0_6F1C….png" -> "de-due.png"
        base = re.sub(r"_\d+_[0-9A-Fa-f-]{36}$", "", os.path.splitext(name)[0])
        if not re.match(r"^(de|en|audit|store)-", base):
            continue
        shutil.copy(os.path.join(src, a["exportedFileName"]), os.path.join(out, base + ext))
