"""App Store Connect helper for زحمة (safe to run again: it only fills in what is missing).

  python3 tools/asc.py bundle               register the bundle id com.zahma.game
  python3 tools/asc.py app                  print the App Store Connect app id for the bundle id
  python3 tools/asc.py iap <shop.png>       create «بدون إعلانات» + the VIP subscriptions

Reads ASC_KEY_ID, ASC_ISSUER_ID and the key file at ASC_KEY_PATH, as in CI.
"""
import hashlib, json, os, sys, time, urllib.error, urllib.request
import jwt

BUNDLE = "com.zahma.game"
KEY = open(os.environ["ASC_KEY_PATH"]).read()


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      KEY, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


FAILED = 0


def api(method, path, body=None, quiet=False):
    global FAILED
    url = path if path.startswith("http") else "https://api.appstoreconnect.apple.com" + path
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            t = r.read()
            return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        msg = e.read().decode()[:700]
        if not quiet:
            FAILED += 1
            print(f"   ! {method} {path.split('?')[0]} -> {e.code} {msg}")
        return None


def all_pages(path):
    out, nxt = [], path
    while nxt:
        r = api("GET", nxt)
        if not r:
            break
        out += r.get("data", [])
        nxt = r.get("links", {}).get("next")
    return out


def upload(kind, rel_name, rel_type, rel_id, shot, name="shop.png"):
    r = api("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"fileName": name, "fileSize": len(shot)},
                                             "relationships": {rel_name: {"data": {"type": rel_type, "id": rel_id}}}}})
    if not r:
        return
    sid = r["data"]["id"]
    for op in r["data"]["attributes"]["uploadOperations"]:
        part = shot[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], method=op["method"], data=part,
                                     headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
        urllib.request.urlopen(req).read()
    api("PATCH", f"/v1/{kind}/{sid}", {"data": {"type": kind, "id": sid,
                                               "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(shot).hexdigest()}}})
    print("   screenshot uploaded")


def bundle():
    found = api("GET", f"/v1/bundleIds?filter[identifier]={BUNDLE}")
    if found and any(b["attributes"]["identifier"] == BUNDLE for b in found["data"]):
        print("bundle id exists")
        return
    r = api("POST", "/v1/bundleIds", {"data": {"type": "bundleIds",
                                               "attributes": {"identifier": BUNDLE, "name": "Zahma", "platform": "IOS"}}})
    print("bundle id registered" if r else "bundle id FAILED")


def app_id():
    r = api("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
    if r and r["data"]:
        return r["data"][0]["id"]
    return None


def noads(app, shot, territories):
    pid, price = "zahma_noads", "18.99"
    print("==", pid)
    found = api("GET", f"/v1/apps/{app}/inAppPurchasesV2?filter[productId]={pid}")
    if found and found["data"]:
        iap = found["data"][0]["id"]
        print("   exists", found["data"][0]["attributes"].get("state"))
    else:
        r = api("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases",
            "attributes": {"name": "Remove Ads", "productId": pid, "inAppPurchaseType": "NON_CONSUMABLE",
                           "reviewNote": "Tap «المتجر» (top of the game screen), then the price next to «بدون إعلانات»."},
            "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})
        if not r:
            return
        iap = r["data"]["id"]
        print("   created")
    have = {l["attributes"]["locale"] for l in all_pages(f"/v2/inAppPurchases/{iap}/inAppPurchaseLocalizations")}
    for loc, n, d in (("ar-SA", "بدون إعلانات", "تختفي الإعلانات بين المراحل للأبد"),
                      ("en-US", "Remove Ads", "No more ads between levels, forever")):
        if loc not in have:
            api("POST", "/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
                "attributes": {"locale": loc, "name": n, "description": d},
                "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap}}}}})
    points = all_pages(f"/v2/inAppPurchases/{iap}/pricePoints?filter[territory]=SAU&limit=200")
    best = min(points, key=lambda p: abs(float(p["attributes"]["customerPrice"]) - float(price)), default=None)
    if best:
        print("   price", best["attributes"]["customerPrice"], "SAR")
        api("POST", "/v1/inAppPurchasePriceSchedules", {
            "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
                "inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap}},
                "baseTerritory": {"data": {"type": "territories", "id": "SAU"}},
                "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p0}"}]}}},
            "included": [{"type": "inAppPurchasePrices", "id": "${p0}", "attributes": {"startDate": None},
                          "relationships": {"inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": best["id"]}}}}]})
    api("POST", "/v1/inAppPurchaseAvailabilities", {"data": {"type": "inAppPurchaseAvailabilities",
        "attributes": {"availableInNewTerritories": True},
        "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap}},
                          "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}}, quiet=True)
    cur = api("GET", f"/v2/inAppPurchases/{iap}/appStoreReviewScreenshot", quiet=True)
    if not (cur and cur.get("data")):
        upload("inAppPurchaseAppStoreReviewScreenshots", "inAppPurchaseV2", "inAppPurchases", iap, shot)


SUBS = [  # product id, period, level, SAR price, Arabic name, English name
    ("zahma_vip_monthly", "ONE_MONTH", 1, "24.99", "VIP شهري", "VIP Monthly"),
    ("zahma_vip_weekly", "ONE_WEEK", 2, "8.99", "VIP أسبوعي", "VIP Weekly"),
]
SUB_DESC = ("بدون إعلانات، تلميحات بلا حد، قلب رابع ولقب ذهبي", "No ads, unlimited hints, a 4th heart and a gold title")


def subscriptions(app, shot, territories):
    groups = all_pages(f"/v1/apps/{app}/subscriptionGroups")
    group = next((g["id"] for g in groups if g["attributes"]["referenceName"] == "VIP"), None)
    if not group:
        r = api("POST", "/v1/subscriptionGroups", {"data": {"type": "subscriptionGroups", "attributes": {"referenceName": "VIP"},
                                                            "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})
        if not r:
            return
        group = r["data"]["id"]
        print("== group VIP created")
    have = {l["attributes"]["locale"] for l in all_pages(f"/v1/subscriptionGroups/{group}/subscriptionGroupLocalizations")}
    for loc, n in (("ar-SA", "VIP زحمة"), ("en-US", "Zahma VIP")):
        if loc not in have:
            api("POST", "/v1/subscriptionGroupLocalizations", {"data": {"type": "subscriptionGroupLocalizations",
                "attributes": {"locale": loc, "name": n},
                "relationships": {"subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": group}}}}})
    existing = {s["attributes"]["productId"]: s["id"] for s in all_pages(f"/v1/subscriptionGroups/{group}/subscriptions")}
    for pid, period, level, price, ar_name, en_name in SUBS:
        print("==", pid)
        sid = existing.get(pid)
        if not sid:
            r = api("POST", "/v1/subscriptions", {"data": {"type": "subscriptions",
                "attributes": {"name": en_name, "productId": pid, "subscriptionPeriod": period, "groupLevel": level,
                               "familySharable": False,
                               "reviewNote": "Tap «المتجر» (top of the game screen), pick weekly or monthly, then «اشترك»."},
                "relationships": {"group": {"data": {"type": "subscriptionGroups", "id": group}}}}})
            if not r:
                continue
            sid = r["data"]["id"]
            print("   created")
        have = {l["attributes"]["locale"] for l in all_pages(f"/v1/subscriptions/{sid}/subscriptionLocalizations")}
        for loc, n, d in (("ar-SA", ar_name, SUB_DESC[0]), ("en-US", en_name, SUB_DESC[1])):
            if loc not in have:
                api("POST", "/v1/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
                    "attributes": {"locale": loc, "name": n, "description": d},
                    "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})
        api("POST", "/v1/subscriptionAvailabilities", {"data": {"type": "subscriptionAvailabilities",
            "attributes": {"availableInNewTerritories": True},
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}},
                              "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}}, quiet=True)
        # price: Saudi point, then Apple's matching price in every other country
        if not all_pages(f"/v1/subscriptions/{sid}/prices?limit=1"):
            points = all_pages(f"/v1/subscriptions/{sid}/pricePoints?filter[territory]=SAU&limit=200")
            best = min(points, key=lambda p: abs(float(p["attributes"]["customerPrice"]) - float(price)), default=None)
            if best:
                print("   price", best["attributes"]["customerPrice"], "SAR")
                eq = [best] + all_pages(f"/v1/subscriptionPricePoints/{best['id']}/equalizations?limit=200")
                for p in eq:
                    terr = p.get("relationships", {}).get("territory", {}).get("data", {}).get("id")
                    api("POST", "/v1/subscriptionPrices", {"data": {"type": "subscriptionPrices",
                        "attributes": {"preserveCurrentPrice": False},
                        "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}},
                                          "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": p["id"]}},
                                          **({"territory": {"data": {"type": "territories", "id": terr}}} if terr else {})}}},
                        quiet=True)
                print("   prices set for", len(eq), "countries")
        cur = api("GET", f"/v1/subscriptions/{sid}/appStoreReviewScreenshot", quiet=True)
        if not (cur and cur.get("data")):
            upload("subscriptionAppStoreReviewScreenshots", "subscription", "subscriptions", sid, shot)


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "bundle":
        bundle()
    elif cmd == "app":
        print("app id:", app_id())
    elif cmd == "iap":
        app = app_id()
        if not app:
            sys.exit("no App Store Connect app for " + BUNDLE)
        shot = open(sys.argv[2], "rb").read()
        territories = [t["id"] for t in all_pages("/v1/territories?limit=200")]
        noads(app, shot, territories)
        subscriptions(app, shot, territories)
    print("FAILED STEPS:", FAILED)
