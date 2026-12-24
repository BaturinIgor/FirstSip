#!/usr/bin/env python3
"""Uploads the App Store screenshots to the editable version: screenshots.py <dir with de-1.png ...>. Submits nothing.

Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY in the environment.
"""
import hashlib, os, sys, time, jwt, requests

BUNDLE = "com.morgentakt.app"
API = "https://api.appstoreconnect.apple.com"
SET = "APP_IPHONE_67"

def headers():
    now = int(time.time())
    t = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                   os.environ["ASC_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})
    return {"Authorization": "Bearer " + t}

problems = []
def call(method, path, body=None, params=None):
    r = requests.request(method, API + path, headers=headers(), json=body, params=params, timeout=60)
    if r.status_code >= 300:
        msg = f"{method} {path} -> {r.status_code} {r.text[:400]}"
        print("PROBLEM:", msg); problems.append(msg); return None
    return r.json() if r.text else {}

def main():
    folder = sys.argv[1]
    app = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})["data"][0]["id"]
    versions = call("GET", f"/v1/apps/{app}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 5})["data"]
    version = next(v for v in versions if v["attributes"]["appStoreState"] not in ("READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION"))
    for loc in call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations", params={"limit": 50})["data"]:
        locale = loc["attributes"]["locale"]
        files = [os.path.join(folder, f"{locale[:2]}-{i}.png") for i in range(1, 11)]
        files = [f for f in files if os.path.exists(f)]
        if not files: print(locale, "no screenshots made"); continue
        sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets", params={"limit": 50})["data"]
        found = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == SET), None)
        if found:
            for old in call("GET", f"/v1/appScreenshotSets/{found['id']}/appScreenshots", params={"limit": 50})["data"]:
                call("DELETE", f"/v1/appScreenshots/{old['id']}")
        else:
            found = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": SET},
                         "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})
            if not found: continue
            found = found["data"]
        for path in files:
            data = open(path, "rb").read()
            made = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
                        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": found["id"]}}}}})
            if not made: continue
            shot = made["data"]
            for op in shot["attributes"]["uploadOperations"]:
                r = requests.request(op["method"], op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]},
                                     data=data[op["offset"]:op["offset"] + op["length"]], timeout=180)
                if r.status_code >= 300: problems.append(f"upload {r.status_code}"); print("PROBLEM: upload", r.status_code)
            call("PATCH", f"/v1/appScreenshots/{shot['id']}", {"data": {"type": "appScreenshots", "id": shot["id"],
                 "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
        print(locale, len(files), "screenshots")
    print(len(problems), "problems"); sys.exit(1 if problems else 0)

main()
