"""Fill the App Store page of this game from docs/store.json (safe to run again). Never submits anything.

Reads the API key from env (ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8), as in CI.
Pictures: docs/store/iphone-*.png and ipad-*.png, uploaded in name order when that slot is still empty.
"""
import glob, hashlib, json, os, sys, time, urllib.error, urllib.parse, urllib.request
import jwt

C = json.load(open("docs/store.json", encoding="utf8"))
APP, FAILED = C["app"], 0

def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})

def call(method, path, body=None, **params):
    global FAILED
    url = "https://api.appstoreconnect.apple.com" + path + ("?" + urllib.parse.urlencode(params) if params else "")
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        FAILED += 1
        print(f"! {method} {path} -> {e.code} {" ".join(e.read().decode().split())[:600]}")
        return {"data": None}

def patch(kind, id_, attrs, rel=None):
    r = call("PATCH", f"/v1/{kind}/{id_}", {"data": {"type": kind, "id": id_, **({"attributes": attrs} if attrs else {}), **({"relationships": rel} if rel else {})}})
    print("saved" if r["data"] else "FAILED", kind, ", ".join(attrs or rel))

def ref(kind, id_): return {"data": {"type": kind, "id": id_}}

versions = [v for v in call("GET", f"/v1/apps/{APP}/appStoreVersions")["data"] or [] if v["attributes"]["appStoreState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")]
if not versions: sys.exit("no version being prepared")
ver = versions[0]; vid = ver["id"]
want = C.get("new_version", C["version"])
patch("appStoreVersions", vid, {"copyright": C["copyright"], "releaseType": "AFTER_APPROVAL", **({"versionString": want} if ver["attributes"]["versionString"] != want else {})})

for loc in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"] or []:
    t = C["locales"].get(loc["attributes"]["locale"])
    if not t: print("no text for", loc["attributes"]["locale"]); continue
    patch("appStoreVersionLocalizations", loc["id"], {"description": t["description"], "keywords": t["keywords"], "promotionalText": t["promotionalText"], "supportUrl": C["supportUrl"]})
    sets = {s["attributes"]["screenshotDisplayType"]: s["id"] for s in call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"] or []}
    for prefix, kind in (("iphone", "APP_IPHONE_67"), ("ipad", "APP_IPAD_PRO_3GEN_129")):
        files = sorted(glob.glob(f"docs/store/{prefix}-*.png"))
        if not files: continue
        sid = sets.get(kind) or call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": kind},
              "relationships": {"appStoreVersionLocalization": ref("appStoreVersionLocalizations", loc["id"])}}})["data"]["id"]
        if call("GET", f"/v1/appScreenshotSets/{sid}/appScreenshots")["data"]: print(prefix, "pictures already there"); continue
        for f in files:
            data = open(f, "rb").read()
            shot = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(f), "fileSize": len(data)},
                        "relationships": {"appScreenshotSet": ref("appScreenshotSets", sid)}}})["data"]
            for op in shot["attributes"]["uploadOperations"]:
                urllib.request.urlopen(urllib.request.Request(op["url"], method=op["method"], data=data[op["offset"]:op["offset"] + op["length"]],
                                       headers={h["name"]: h["value"] for h in op["requestHeaders"]})).read()
            patch("appScreenshots", shot["id"], {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()})

review = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
attrs = {"notes": C["notes"], "demoAccountRequired": False}
if review and review["attributes"].get("notes") == C["notes"]: print("review notes already saved")
elif review: patch("appStoreReviewDetails", review["id"], attrs)
else:
    r = call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs, "relationships": {"appStoreVersion": ref("appStoreVersions", vid)}}})
    print("review notes", "saved" if r["data"] else "FAILED")

for info in call("GET", f"/v1/apps/{APP}/appInfos")["data"] or []:
    if info["attributes"].get("appStoreState") in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION"): continue
    main, one, two = C["categories"]
    patch("appInfos", info["id"], None, {"primaryCategory": ref("appCategories", main), "primarySubcategoryOne": ref("appCategories", one), "primarySubcategoryTwo": ref("appCategories", two)})
    for loc in call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations")["data"] or []:
        t = C["locales"].get(loc["attributes"]["locale"])
        if t: patch("appInfoLocalizations", loc["id"], {"subtitle": t["subtitle"], "privacyPolicyUrl": C["privacyPolicyUrl"]})
patch("apps", APP, {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"})

for b in call("GET", "/v1/builds", **{"filter[app]": APP, "limit": 5, "include": "preReleaseVersion"})["data"] or []:
    print("build", b["attributes"]["version"], b["attributes"]["processingState"])
# free in every country (set once)
sched = call("GET", f"/v1/apps/{APP}/appPriceSchedule").get("data")
if not (sched and call("GET", f"/v1/appPriceSchedules/{sched['id']}/manualPrices").get("data")):
    free = next(p for p in call("GET", f"/v1/apps/{APP}/appPricePoints", **{"filter[territory]": "SAU", "limit": 200})["data"] if float(p["attributes"]["customerPrice"]) == 0)
    r = call("POST", "/v1/appPriceSchedules", {"data": {"type": "appPriceSchedules", "relationships": {"app": ref("apps", APP), "baseTerritory": ref("territories", "SAU"),
             "manualPrices": {"data": [{"type": "appPrices", "id": "${p}"}]}}},
             "included": [{"type": "appPrices", "id": "${p}", "attributes": {"startDate": None}, "relationships": {"appPricePoint": ref("appPricePoints", free["id"])}}]})
    print("price free", "saved" if r["data"] else "FAILED")
have = call("GET", f"/v1/apps/{APP}/appAvailabilityV2")
if not have.get("data"):
    FAILED -= 1   # "not set yet" answers with an error
    terr = [t["id"] for t in call("GET", "/v1/territories", limit=200)["data"]]
    r = call("POST", "/v2/appAvailabilities", {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
             "relationships": {"app": ref("apps", APP), "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": "${%s}" % t} for t in terr]}}},
             "included": [{"type": "territoryAvailabilities", "id": "${%s}" % t, "attributes": {"available": True}, "relationships": {"territory": ref("territories", t)}} for t in terr]})
    print("countries", len(terr), "saved" if r["data"] else "FAILED")

# age rating: none of the listed content is in the game
BOOL = {"datingAndRelationships", "advertising", "ageAssurance", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat", "parentalControls", "unrestrictedWebAccess", "userGeneratedContent",
        "socialMedia", "socialMediaAgeRestricted", "sharedLocation", "locationSharing"}
SKIP = {"kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride", "developerAgeRatingInfoUrl", "seventeenPlus", "gamblingAndContests", "gracRatingClassificationNumber"}
for info in call("GET", f"/v1/apps/{APP}/appInfos")["data"] or []:
    if info["attributes"].get("appStoreState") in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION"): continue
    age = call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")["data"]
    empty = {k for k, v in age["attributes"].items() if v is None and k not in SKIP}
    print("age fields state:", sorted(empty))
    if empty: patch("ageRatingDeclarations", age["id"], {k: (False if k in BOOL else "NONE") for k in empty})
print("FAILED STEPS:", FAILED)
