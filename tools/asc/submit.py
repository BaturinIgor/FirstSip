#!/usr/bin/env python3
"""Shows what version 1.0 still lacks in App Store Connect; with --submit fills what an API can fill and sends it to App Review.

The log of a public repository is public: contact details are never printed.
Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY in the environment.
"""
import os, sys, time, jwt, requests

BUNDLE = "com.morgentakt.app"
API = "https://api.appstoreconnect.apple.com"
SUBMIT = "--submit" in sys.argv
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")

def headers():
    now = int(time.time())
    t = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                   os.environ["ASC_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})
    return {"Authorization": "Bearer " + t}

problems = []
def call(method, path, body=None, params=None, quiet=False):
    r = requests.request(method, API + path, headers=headers(), json=body, params=params, timeout=60)
    if r.status_code >= 300:
        if not quiet:
            msg = f"{method} {path} -> {r.status_code} {r.text[:700]}"
            print("PROBLEM:", msg); problems.append(msg)
        return None
    return r.json() if r.text else {}

def main():
    app = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})["data"][0]
    aid = app["id"]
    print("app", {k: app["attributes"].get(k) for k in ("name", "primaryLocale", "contentRightsDeclaration")})
    version = next(v for v in call("GET", f"/v1/apps/{aid}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 5})["data"]
                   if v["attributes"]["appStoreState"] not in ("READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION"))
    vid = version["id"]
    print("version", {k: version["attributes"].get(k) for k in ("versionString", "appStoreState", "releaseType", "copyright")})

    builds = call("GET", "/v1/builds", params={"filter[app]": aid, "sort": "-uploadedDate", "limit": 5})["data"]
    for b in builds: print("build", b["attributes"]["version"], b["attributes"]["processingState"], "expired" if b["attributes"]["expired"] else "")
    newest = next((b for b in builds if b["attributes"]["processingState"] == "VALID" and not b["attributes"]["expired"]), None)
    attached = call("GET", f"/v1/appStoreVersions/{vid}/build", quiet=True)
    print("attached build", (attached or {}).get("data") and attached["data"]["attributes"]["version"])

    price = call("GET", f"/v1/apps/{aid}/appPriceSchedule", quiet=True)
    print("price schedule", "set" if price and price.get("data") else "MISSING")
    avail = call("GET", f"/v1/apps/{aid}/appAvailabilityV2", quiet=True)
    print("availability", "set" if avail and avail.get("data") else "MISSING")

    infos = call("GET", f"/v1/apps/{aid}/appInfos", params={"include": "ageRatingDeclaration,primaryCategory"})
    info = infos["data"][0]
    print("app info", {k: info["attributes"].get(k) for k in ("appStoreState", "appStoreAgeRating", "state")})
    age = next((i for i in infos.get("included", []) if i["type"] == "ageRatingDeclarations"), None)
    unanswered = [k for k, v in (age or {"attributes": {}})["attributes"].items() if v is None]
    print("age rating unanswered", unanswered)

    detail = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail", quiet=True)
    d = (detail or {}).get("data")
    filled = {k: bool(v) for k, v in d["attributes"].items()} if d else None
    print("review detail", filled)

    for s in [i for i in call("GET", f"/v1/apps/{aid}/subscriptionGroups", params={"include": "subscriptions", "limit": 10}).get("included", []) if i["type"] == "subscriptions"]:
        print("subscription", s["attributes"]["productId"], s["attributes"]["state"])
    iaps = call("GET", f"/v1/apps/{aid}/inAppPurchasesV2", params={"limit": 10})["data"]
    for p in iaps: print("purchase", p["attributes"]["productId"], p["attributes"]["state"])

    if "--withdraw" in sys.argv:
        # Takes the version back out of the review queue, so something can still be added to it.
        waiting = call("GET", "/v1/reviewSubmissions", params={"filter[app]": aid, "filter[state]": "WAITING_FOR_REVIEW", "limit": 5})
        for w in (waiting or {}).get("data", []):
            ok = call("PATCH", f"/v1/reviewSubmissions/{w['id']}", {"data": {"type": "reviewSubmissions", "id": w["id"], "attributes": {"canceled": True}}})
            print("withdrawn" if ok is not None else "NOT withdrawn")
        time.sleep(15)
        print("version state", call("GET", f"/v1/appStoreVersions/{vid}")["data"]["attributes"]["appStoreState"])
        print(len(problems), "problems"); return
    if not SUBMIT:
        print(len(problems), "problems"); return

    # --- fill ---
    call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid,
         "attributes": {"copyright": "2026 Igor Baturin", "releaseType": "MANUAL"}}})
    if app["attributes"].get("contentRightsDeclaration") is None:
        call("PATCH", f"/v1/apps/{aid}", {"data": {"type": "apps", "id": aid, "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}})
    if newest and not ((attached or {}).get("data") and attached["data"]["id"] == newest["id"]):
        call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": newest["id"]}})
        print("attached build", newest["attributes"]["version"])
    if age and unanswered:
        skip = ("kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride", "developerAgeRatingInfoUrl", "gracRatingClassificationNumber")
        yes_no = ("gambling", "lootBox", "unrestrictedWebAccess", "advertising", "parentalControls", "ageAssurance", "userGeneratedContent",
                  "messagingAndChat", "healthOrWellnessTopics", "socialMedia", "sharedLocation", "socialMediaAgeRestricted", "datingAndRelationships")
        answers = {k: (False if k in yes_no else "NONE") for k in age["attributes"] if k not in skip}
        answers["medicalOrTreatmentInformation"] = "INFREQUENT_OR_MILD"
        answers["healthOrWellnessTopics"] = True
        # The API does not say which questions are yes/no: an answer of the wrong kind is turned around and sent again.
        for _ in range(8):
            r = requests.patch(f"{API}/v1/ageRatingDeclarations/{age['id']}", headers=headers(), timeout=60,
                               json={"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": answers}})
            if r.status_code < 300: print("age rating answered"); break
            wrong = [e.get("source", {}).get("pointer", "").rsplit("/", 1)[-1] for e in r.json().get("errors", [])]
            wrong = [k for k in wrong if k in answers and k not in ("medicalOrTreatmentInformation", "healthOrWellnessTopics")]
            if not wrong:
                print("PROBLEM: age rating", r.status_code, r.text[:1500]); problems.append("age rating"); break
            for k in wrong: answers[k] = "NONE" if answers[k] is False else False
        else:
            print("PROBLEM: age rating not accepted", r.text[:1500]); problems.append("age rating")
    manual = call("GET", f"/v1/appPriceSchedules/{aid}/manualPrices", params={"limit": 5}, quiet=True)
    if not (manual and manual.get("data")):
        points = call("GET", f"/v1/apps/{aid}/appPricePoints", params={"filter[territory]": "USA", "limit": 5})
        free = next((p for p in (points or {}).get("data", []) if p["attributes"]["customerPrice"] in ("0", "0.0", "0.00")), None)
        print("free price point", "found" if free else "NOT FOUND")
        if free:
            call("POST", "/v1/appPriceSchedules", {"data": {"type": "appPriceSchedules", "relationships": {
                "app": {"data": {"type": "apps", "id": aid}}, "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                "manualPrices": {"data": [{"type": "appPrices", "id": "${p}"}]}}},
                "included": [{"type": "appPrices", "id": "${p}", "attributes": {"startDate": None},
                              "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]})
    if not (avail and avail.get("data")):
        lands = [t["id"] for t in call("GET", "/v1/territories", params={"limit": 200})["data"]]
        call("POST", "/v2/appAvailabilities", {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
             "relationships": {"app": {"data": {"type": "apps", "id": aid}},
                               "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": "${" + t + "}"} for t in lands]}}},
             "included": [{"type": "territoryAvailabilities", "id": "${" + t + "}", "attributes": {"available": True},
                           "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in lands]})
        print("availability", len(lands), "territories")
    notes = open(os.path.join(ROOT, "store", "review-notes.md"), encoding="utf-8").read().split("\n", 1)[1].strip()[:3900]
    if d:
        call("PATCH", f"/v1/appStoreReviewDetails/{d['id']}", {"data": {"type": "appStoreReviewDetails", "id": d["id"], "attributes": {"notes": notes, "demoAccountRequired": False}}})
    else:
        # Contact of the same developer, copied from the newest other app of this account. Never printed.
        contact = None
        for other in call("GET", "/v1/apps", params={"limit": 50})["data"]:
            if other["id"] == aid: continue
            vs = call("GET", f"/v1/apps/{other['id']}/appStoreVersions", params={"limit": 1}, quiet=True)
            if not vs or not vs["data"]: continue
            od = call("GET", f"/v1/appStoreVersions/{vs['data'][0]['id']}/appStoreReviewDetail", quiet=True)
            a = (od or {}).get("data", {}).get("attributes") if od and od.get("data") else None
            if a and a.get("contactPhone") and a.get("contactEmail"):
                contact = {k: a[k] for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")}; break
        print("review contact", "copied from another app of this account" if contact else "NOT FOUND")
        call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": dict(contact or {}, notes=notes, demoAccountRequired=False),
             "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})

    # --- submit ---
    open_ones = call("GET", "/v1/reviewSubmissions", params={"filter[app]": aid, "filter[state]": "READY_FOR_REVIEW,UNRESOLVED_ISSUES", "limit": 5})
    sub = (open_ones or {}).get("data") or []
    if sub: sid = sub[0]["id"]
    else:
        made = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                    "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}})
        if not made: print(len(problems), "problems"); sys.exit(1)
        sid = made["data"]["id"]
    item = call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}}, "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
    if item is None:
        r = requests.post(API + "/v1/reviewSubmissionItems", headers=headers(), timeout=60, json={"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}}, "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        for e in r.json().get("errors", []):
            print("WHY:", e.get("detail"))
            for more in (e.get("meta") or {}).get("associatedErrors", {}).values():
                for m in more: print("WHY:", m.get("code"), m.get("detail"))
        print("version NOT added to the submission"); print(len(problems), "problems"); sys.exit(1)
    # The first purchases go with the version.
    for s in [i for i in call("GET", f"/v1/apps/{aid}/subscriptionGroups", params={"include": "subscriptions", "limit": 10}).get("included", []) if i["type"] == "subscriptions"]:
        ok = call("POST", "/v1/subscriptionSubmissions", {"data": {"type": "subscriptionSubmissions", "relationships": {"subscription": {"data": {"type": "subscriptions", "id": s["id"]}}}}})
        print("subscription", s["attributes"]["productId"], "added" if ok is not None else "NOT added")
    for p in iaps:
        ok = call("POST", "/v1/inAppPurchaseSubmissions", {"data": {"type": "inAppPurchaseSubmissions", "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": p["id"]}}}}})
        print("purchase", p["attributes"]["productId"], "added" if ok is not None else "NOT added")
    sent = call("PATCH", f"/v1/reviewSubmissions/{sid}", {"data": {"type": "reviewSubmissions", "id": sid, "attributes": {"submitted": True}}})
    print("SUBMITTED" if sent is not None else "NOT submitted")
    v = call("GET", f"/v1/appStoreVersions/{vid}")
    print("version state", v["data"]["attributes"]["appStoreState"])
    print(len(problems), "problems"); sys.exit(1 if sent is None else 0)

main()
