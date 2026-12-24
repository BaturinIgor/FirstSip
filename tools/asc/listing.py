#!/usr/bin/env python3
"""Puts the store texts into App Store Connect: names, subtitles, keywords, promotional text, descriptions.

Reads store/listing.json and store/<language>.md. Changes only the editable version; submits nothing.
Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY in the environment.
"""
import json, os, re, sys, time, jwt, requests

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
BUNDLE = "com.morgentakt.app"
API = "https://api.appstoreconnect.apple.com"
SITE = "https://baturinigor.github.io/FirstSip/"
FILES = {"de-DE": "de", "en-US": "en", "en-GB": "en", "en-AU": "en", "fr-FR": "fr", "fr-CA": "fr", "es-ES": "es", "es-MX": "es", "nl-NL": "nl"}

def texts(lang):
    lines = open(os.path.join(ROOT, "store", lang + ".md"), encoding="utf-8").read().split("\n")
    labels = [i for i, l in enumerate(lines) if l.startswith("**")]
    promo_at, desc_at = labels[3], labels[4]
    promo = " ".join(l for l in lines[promo_at + 1:desc_at] if l.strip()).strip()
    end = labels[5] if len(labels) > 5 else len(lines)
    desc = "\n".join(lines[desc_at + 1:end]).strip()
    assert len(promo) <= 170 and 100 < len(desc) <= 4000, (lang, len(promo), len(desc))
    return promo, desc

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
    listing = json.load(open(os.path.join(ROOT, "store", "listing.json"), encoding="utf-8"))
    if "--dry" in sys.argv:
        for loc in listing: print(loc, [len(x) for x in texts(FILES[loc])])
        return
    app = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})["data"][0]["id"]
    infos = call("GET", f"/v1/apps/{app}/appInfos")["data"]
    info = next((i for i in infos if i["attributes"].get("appStoreState") != "READY_FOR_SALE"), infos[0])["id"]
    call("PATCH", f"/v1/appInfos/{info}", {"data": {"type": "appInfos", "id": info, "relationships": {
        "primaryCategory": {"data": {"type": "appCategories", "id": "HEALTH_AND_FITNESS"}}}}})
    have = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/appInfos/{info}/appInfoLocalizations", params={"limit": 50})["data"]}
    for loc, t in listing.items():
        attrs = {"name": t["name"], "subtitle": t["subtitle"], "privacyPolicyUrl": SITE + "privacy.html"}
        if loc in have:
            ok = call("PATCH", f"/v1/appInfoLocalizations/{have[loc]}", {"data": {"type": "appInfoLocalizations", "id": have[loc], "attributes": attrs}})
        else:
            ok = call("POST", "/v1/appInfoLocalizations", {"data": {"type": "appInfoLocalizations", "attributes": dict(attrs, locale=loc),
                      "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info}}}}})
        print("info", loc, "ok" if ok is not None else "FAILED")
    versions = call("GET", f"/v1/apps/{app}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 5})["data"]
    version = next(v for v in versions if v["attributes"]["appStoreState"] not in ("READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION"))
    vid = version["id"]; print("version", version["attributes"]["versionString"], version["attributes"]["appStoreState"])
    have = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations", params={"limit": 50})["data"]}
    for loc, t in listing.items():
        promo, desc = texts(FILES[loc])
        attrs = {"description": desc, "keywords": t["keywords"], "promotionalText": promo,
                 "supportUrl": SITE + "support.html", "marketingUrl": SITE}
        if loc in have:
            ok = call("PATCH", f"/v1/appStoreVersionLocalizations/{have[loc]}", {"data": {"type": "appStoreVersionLocalizations", "id": have[loc], "attributes": attrs}})
        else:
            ok = call("POST", "/v1/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations", "attributes": dict(attrs, locale=loc),
                      "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        print("version", loc, "ok" if ok is not None else "FAILED")
    print(len(problems), "problems"); sys.exit(1 if problems else 0)

main()
