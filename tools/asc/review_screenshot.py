#!/usr/bin/env python3
"""Attaches the paywall screenshot to the three Plus products, for App Review. Submits nothing.

Usage: review_screenshot.py <image>. Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY in the environment.
"""
import hashlib, os, sys, time, jwt, requests

BUNDLE = "com.morgentakt.app"
API = "https://api.appstoreconnect.apple.com"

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

def attach(kind, relation, target_type, target, name, data):
    version = "v2" if target_type == "inAppPurchases" else "v1"
    r = requests.get(f"{API}/{version}/{target_type}/{target}/appStoreReviewScreenshot", headers=headers(), timeout=60)
    if r.status_code == 200 and r.json().get("data"):
        state = r.json()["data"]["attributes"].get("assetDeliveryState") or {}
        print(target, "already has a screenshot:", state.get("state"), state.get("errors"))
        if state.get("state") != "FAILED": return
        call("DELETE", f"/v1/{kind}/{r.json()['data']['id']}")
    made = call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"fileName": name, "fileSize": len(data)},
                "relationships": {relation: {"data": {"type": target_type, "id": target}}}}})
    if not made: return
    shot = made["data"]
    for op in shot["attributes"]["uploadOperations"]:
        part = data[op["offset"]:op["offset"] + op["length"]]
        r = requests.request(op["method"], op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]}, data=part, timeout=120)
        if r.status_code >= 300: problems.append(f"upload {r.status_code}"); print("PROBLEM: upload", r.status_code)
    done = call("PATCH", f"/v1/{kind}/{shot['id']}", {"data": {"type": kind, "id": shot["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    print(target_type, target, "screenshot", "ok" if done else "FAILED")

def main():
    path = sys.argv[1]
    data = open(path, "rb").read()
    name = os.path.basename(path)
    app = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})["data"][0]["id"]
    groups = call("GET", f"/v1/apps/{app}/subscriptionGroups", params={"include": "subscriptions", "limit": 10})
    for s in [i for i in groups.get("included", []) if i["type"] == "subscriptions"]:
        print(s["attributes"]["productId"], s["attributes"]["state"])
        attach("subscriptionAppStoreReviewScreenshots", "subscription", "subscriptions", s["id"], name, data)
    for p in call("GET", f"/v1/apps/{app}/inAppPurchasesV2", params={"limit": 10})["data"]:
        print(p["attributes"]["productId"], p["attributes"]["state"])
        attach("inAppPurchaseAppStoreReviewScreenshots", "inAppPurchaseV2", "inAppPurchases", p["id"], name, data)
    time.sleep(20)
    # What each product still lacks, as far as the API shows it.
    def count(path):
        r = requests.get(API + path, headers=headers(), params={"limit": 200} if path.endswith(("ations", "prices", "Offers")) else None, timeout=60)
        return len(r.json().get("data") or []) if r.status_code == 200 and isinstance(r.json().get("data"), list) else f"{r.status_code} {'set' if r.status_code == 200 else r.text[:120]}"
    for g in groups["data"]:
        print("group", g["attributes"]["referenceName"], "localizations", count(f"/v1/subscriptionGroups/{g['id']}/subscriptionGroupLocalizations"))
    for s in [i for i in groups.get("included", []) if i["type"] == "subscriptions"]:
        i = s["id"]
        print(s["attributes"]["productId"], "localizations", count(f"/v1/subscriptions/{i}/subscriptionLocalizations"), "prices", count(f"/v1/subscriptions/{i}/prices"),
              "availability", count(f"/v1/subscriptions/{i}/subscriptionAvailability"), "offers", count(f"/v1/subscriptions/{i}/introductoryOffers"))
    for p in call("GET", f"/v1/apps/{app}/inAppPurchasesV2", params={"limit": 10})["data"]:
        i = p["id"]
        print(p["attributes"]["productId"], "localizations", count(f"/v2/inAppPurchases/{i}/inAppPurchaseLocalizations"), "price schedule", count(f"/v2/inAppPurchases/{i}/iapPriceSchedule"),
              "availability", count(f"/v2/inAppPurchases/{i}/inAppPurchaseAvailability"))
    for s in [i for i in call("GET", f"/v1/apps/{app}/subscriptionGroups", params={"include": "subscriptions", "limit": 10}).get("included", []) if i["type"] == "subscriptions"]:
        print("now", s["attributes"]["productId"], s["attributes"]["state"])
    for p in call("GET", f"/v1/apps/{app}/inAppPurchasesV2", params={"limit": 10})["data"]:
        print("now", p["attributes"]["productId"], p["attributes"]["state"])
    print(len(problems), "problems"); sys.exit(1 if problems else 0)

main()
