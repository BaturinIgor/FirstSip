#!/usr/bin/env python3
"""Creates the three Morgentakt Plus products in App Store Connect. Safe to run again: what exists is left alone.

Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY in the environment. Prices are set from the German price and Apple's
own equivalents for the other countries. Nothing here submits anything for review.
"""
import os, sys, time, jwt, requests

BUNDLE = "com.morgentakt.app"
BASE = "DEU"
API = "https://api.appstoreconnect.apple.com"
SUBS = [
    dict(id=BUNDLE + ".plus.yearly", ref="Plus yearly", period="ONE_YEAR", level=1, price="19.99", trial="TWO_WEEKS",
         loc={"de-DE": ("Plus für ein Jahr", "Zeitachse, Bericht mit Grafiken, Wochenblick"),
              "en-US": ("Plus for one year", "Timeline, report with charts, week view")}),
    dict(id=BUNDLE + ".plus.monthly", ref="Plus monthly", period="ONE_MONTH", level=2, price="3.99", trial=None,
         loc={"de-DE": ("Plus für einen Monat", "Zeitachse, Bericht mit Grafiken, Wochenblick"),
              "en-US": ("Plus for one month", "Timeline, report with charts, week view")}),
]
ONCE = dict(id=BUNDLE + ".plus.lifetime", ref="Plus lifetime", price="39.99",
            loc={"de-DE": ("Plus als Einmalkauf", "Alle Plus-Funktionen, einmal bezahlt"),
                 "en-US": ("Plus, one-time purchase", "All Plus features, paid once")})
GROUP = ("Morgentakt Plus", {"de-DE": "Morgentakt Plus", "en-US": "Morgentakt Plus"})

_token = [None, 0]
def headers():
    if time.time() > _token[1] - 60:
        exp = int(time.time()) + 900
        _token[0] = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": exp, "aud": "appstoreconnect-v1"},
                               os.environ["ASC_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})
        _token[1] = exp
    return {"Authorization": "Bearer " + _token[0]}

problems = []
def call(method, path, body=None, params=None, quiet=False):
    url = path if path.startswith("http") else API + path
    for attempt in range(4):
        r = requests.request(method, url, headers=headers(), json=body, params=params, timeout=60)
        if r.status_code in (429, 500, 502, 503, 504): time.sleep(3 * (attempt + 1)); continue
        break
    if r.status_code >= 300:
        if not quiet:
            msg = f"{method} {path.split('?')[0]} -> {r.status_code} {r.text[:500]}"
            print("PROBLEM:", msg); problems.append(msg)
        return None
    return r.json() if r.text else {}

def pages(path, params=None):
    out, url = [], path
    while url:
        d = call("GET", url, params=params); params = None
        if not d: break
        out += d["data"]; url = d.get("links", {}).get("next")
    return out

def rel(kind, ident): return {"data": {"type": kind, "id": ident}}

def main():
    apps = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})
    if not apps or not apps["data"]: sys.exit(f"No app with bundle id {BUNDLE} in App Store Connect")
    app = apps["data"][0]["id"]
    print("app", app, apps["data"][0]["attributes"].get("name"))
    territories = [t["id"] for t in pages("/v1/territories", {"limit": 200})]
    print(len(territories), "territories")

    # Subscription group
    groups = pages(f"/v1/apps/{app}/subscriptionGroups", {"limit": 50})
    group = next((g for g in groups if g["attributes"]["referenceName"] == GROUP[0]), None)
    if not group:
        d = call("POST", "/v1/subscriptionGroups", {"data": {"type": "subscriptionGroups", "attributes": {"referenceName": GROUP[0]},
                                                               "relationships": {"app": rel("apps", app)}}})
        if not d: return
        group = d["data"]; print("group created")
    gid = group["id"]
    have = {l["attributes"]["locale"] for l in pages(f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations")}
    for locale, name in GROUP[1].items():
        if locale not in have:
            call("POST", "/v1/subscriptionGroupLocalizations", {"data": {"type": "subscriptionGroupLocalizations",
                 "attributes": {"name": name, "locale": locale}, "relationships": {"subscriptionGroup": rel("subscriptionGroups", gid)}}})

    existing = {s["attributes"]["productId"]: s for s in pages(f"/v1/subscriptionGroups/{gid}/subscriptions", {"limit": 50})}
    for s in SUBS:
        sub = existing.get(s["id"])
        if not sub:
            d = call("POST", "/v1/subscriptions", {"data": {"type": "subscriptions", "attributes": {
                "name": s["ref"], "productId": s["id"], "subscriptionPeriod": s["period"], "groupLevel": s["level"], "familySharable": False},
                "relationships": {"group": rel("subscriptionGroups", gid)}}})
            if not d: continue
            sub = d["data"]; print(s["id"], "created")
        sid = sub["id"]
        have = {l["attributes"]["locale"] for l in pages(f"/v1/subscriptions/{sid}/subscriptionLocalizations")}
        for locale, (name, desc) in s["loc"].items():
            if locale not in have:
                call("POST", "/v1/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
                     "attributes": {"name": name, "description": desc, "locale": locale}, "relationships": {"subscription": rel("subscriptions", sid)}}})
        if call("GET", f"/v1/subscriptions/{sid}/subscriptionAvailability", quiet=True) is None:
            call("POST", "/v1/subscriptionAvailabilities", {"data": {"type": "subscriptionAvailabilities", "attributes": {"availableInNewTerritories": True},
                 "relationships": {"subscription": rel("subscriptions", sid),
                                   "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}})
        priced = {p["relationships"]["territory"]["data"]["id"] for p in pages(f"/v1/subscriptions/{sid}/prices", {"include": "territory", "limit": 200})
                  if p.get("relationships", {}).get("territory", {}).get("data")}
        if len(priced) < len(territories):
            points = pages(f"/v1/subscriptions/{sid}/pricePoints", {"filter[territory]": BASE, "limit": 200})
            point = next((p for p in points if p["attributes"]["customerPrice"] in (s["price"], s["price"].rstrip("0"))), None)
            if not point: problems.append(f"{s['id']}: no {s['price']} price point in {BASE}"); print("PROBLEM: no price point"); continue
            todo = [(BASE, point["id"])] + [(e["relationships"]["territory"]["data"]["id"], e["id"])
                    for e in pages(f"/v1/subscriptionPricePoints/{point['id']}/equalizations", {"include": "territory", "limit": 200})]
            done = 0
            for territory, pid in todo:
                if territory in priced: continue
                if call("POST", "/v1/subscriptionPrices", {"data": {"type": "subscriptionPrices", "attributes": {"preserveCurrentPrice": False},
                        "relationships": {"subscription": rel("subscriptions", sid), "subscriptionPricePoint": rel("subscriptionPricePoints", pid)}}}):
                    done += 1
            print(s["id"], "prices set in", done, "territories")
        if s["trial"] and not pages(f"/v1/subscriptions/{sid}/introductoryOffers", {"limit": 5}):
            ok = 0
            for t in territories:
                if call("POST", "/v1/subscriptionIntroductoryOffers", {"data": {"type": "subscriptionIntroductoryOffers",
                        "attributes": {"duration": s["trial"], "offerMode": "FREE_TRIAL", "numberOfPeriods": 1},
                        "relationships": {"subscription": rel("subscriptions", sid), "territory": rel("territories", t)}}}, quiet=ok > 0):
                    ok += 1
                elif ok == 0: break
            print(s["id"], "free trial in", ok, "territories")

    # One-time purchase
    iaps = {i["attributes"]["productId"]: i for i in pages(f"/v1/apps/{app}/inAppPurchasesV2", {"limit": 50})}
    iap = iaps.get(ONCE["id"])
    if not iap:
        d = call("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases", "attributes": {
            "name": ONCE["ref"], "productId": ONCE["id"], "inAppPurchaseType": "NON_CONSUMABLE", "familySharable": False},
            "relationships": {"app": rel("apps", app)}}})
        if d: iap = d["data"]; print(ONCE["id"], "created")
    if iap:
        iid = iap["id"]
        have = {l["attributes"]["locale"] for l in pages(f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations")}
        for locale, (name, desc) in ONCE["loc"].items():
            if locale not in have:
                call("POST", "/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
                     "attributes": {"name": name, "description": desc, "locale": locale}, "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid)}}})
        if call("GET", f"/v2/inAppPurchases/{iid}/inAppPurchaseAvailability", quiet=True) is None:
            call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {"type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": True},
                 "relationships": {"inAppPurchase": rel("inAppPurchases", iid),
                                   "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}})
        if call("GET", f"/v2/inAppPurchases/{iid}/iapPriceSchedule", quiet=True) is None or \
           not pages(f"/v1/inAppPurchasePriceSchedules/{iid}/manualPrices", {"limit": 5}):
            points = pages(f"/v2/inAppPurchases/{iid}/pricePoints", {"filter[territory]": BASE, "limit": 200})
            point = next((p for p in points if p["attributes"]["customerPrice"] in (ONCE["price"], ONCE["price"].rstrip("0"))), None)
            if not point: problems.append("lifetime: no price point"); print("PROBLEM: no lifetime price point")
            else:
                call("POST", "/v1/inAppPurchasePriceSchedules", {"data": {"type": "inAppPurchasePriceSchedules",
                     "relationships": {"inAppPurchase": rel("inAppPurchases", iid), "baseTerritory": rel("territories", BASE),
                                       "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p1}"}]}}},
                     "included": [{"type": "inAppPurchasePrices", "id": "${p1}", "attributes": {"startDate": None},
                                   "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid),
                                                     "inAppPurchasePricePoint": rel("inAppPurchasePricePoints", point["id"])}}]})
                print(ONCE["id"], "price set")

    # State of things
    for s in pages(f"/v1/subscriptionGroups/{gid}/subscriptions", {"limit": 50}): print("STATE", s["attributes"]["productId"], s["attributes"]["state"])
    for i in pages(f"/v1/apps/{app}/inAppPurchasesV2", {"limit": 50}): print("STATE", i["attributes"]["productId"], i["attributes"]["state"])
    print(len(problems), "problems")
    sys.exit(1 if problems else 0)

main()
