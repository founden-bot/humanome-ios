#!/usr/bin/env python3
"""next-version.py <version> [--submit --pictures <folder>|same]
Makes <version> in App Store Connect from the newest uploaded build of that version, with the "What's New" texts of
store/<version>.json and the description of the version before it with what store/languages.py says about the
languages, and sends it to Apple's review. Without --submit it only says what it would do. Apple allows a new
version only once the one before it is out, and copies that one's texts, pictures and review details into it; it takes
new pictures only before the version is sent. A version without British English gets it (store/british.py), with the
American pictures. So --submit asks which they are: a folder as store-upload.py reads it
(store-kept.py <version> <folder> fetches the ones made for it), or "same" for those of the version before."""
import json, os, subprocess, sys, urllib.error, urllib.request
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "store"))
from languages import speaks
import british
APP, DOOR = "6850567952", f"{os.environ['FOUNDEN_BACKEND_URL']}/enterprise/companies/{os.environ['FOUNDEN_COMPANY_ID']}/app-store/api"
version, go = sys.argv[1], "--submit" in sys.argv
pictures = sys.argv[sys.argv.index("--pictures") + 1] if "--pictures" in sys.argv[:-1] else None
if go and pictures != "same" and not (pictures and os.path.isdir(pictures)): sys.exit("--submit needs --pictures <folder>, or --pictures same")
news = json.load(open(os.path.join(os.path.dirname(__file__), "..", "store", f"{version}.json"), encoding="utf-8"))

def api(method, path, data=None):
    q = urllib.request.Request(DOOR + path, method=method, data=json.dumps({"data": data}).encode() if data else None,
        headers={"Authorization": "Bearer " + os.environ["FOUNDEN_API_TOKEN"], "Content-Type": "application/json"})
    try: body = urllib.request.urlopen(q, timeout=60).read()
    except urllib.error.HTTPError as e: sys.exit(f"{method} {path}: {e.code} {e.read().decode()[:900]}")
    return json.loads(body)["data"] if body.strip() else None

def ref(kind, id): return {"data": {"type": kind, "id": id}}

versions = api("GET", f"/v1/apps/{APP}/appStoreVersions?limit=10")
for v in versions: print("at Apple:", v["attributes"]["versionString"], v["attributes"]["appVersionState"])
builds = api("GET", f"/v1/builds?filter[app]={APP}&filter[preReleaseVersion.version]={version}&sort=-uploadedDate&limit=1")
if not builds: sys.exit(f"no build of {version} at Apple yet")
build = builds[0]; print("build:", build["attributes"]["version"], build["attributes"]["processingState"])
mine = next((v for v in versions if v["attributes"]["versionString"] == version), None)
if not mine and any(v["attributes"]["appVersionState"] != "READY_FOR_DISTRIBUTION" and v["attributes"]["appVersionState"] != "REPLACED_WITH_NEW_VERSION" for v in versions):
    sys.exit("the version before it is not out yet: nothing to do")
if not go: sys.exit("ready; run again with --submit --pictures <folder>|same")
if build["attributes"]["processingState"] != "VALID": sys.exit("Apple is not done with the build")
if not mine:
    mine = api("POST", "/v1/appStoreVersions", {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": version, "releaseType": "AFTER_APPROVAL"}, "relationships": {"app": ref("apps", APP)}})
api("PATCH", f"/v1/appStoreVersions/{mine['id']}/relationships/build", {"type": "builds", "id": build["id"]})
texts = {l["attributes"]["locale"]: l for l in api("GET", f"/v1/appStoreVersions/{mine['id']}/appStoreVersionLocalizations?limit=50")}
us = texts["en-US"]["attributes"]
words = lambda locale: "en-US" if locale.startswith("en-") else locale
for locale, l in texts.items():
    api("PATCH", f"/v1/appStoreVersionLocalizations/{l['id']}", {"type": "appStoreVersionLocalizations", "id": l["id"], "attributes": {"whatsNew": news[words(locale)], "description": speaks(l["attributes"]["description"], locale)}})
info = next(i for i in api("GET", f"/v1/apps/{APP}/appInfos") if i["attributes"]["state"] not in ("READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_INFO"))
# Apple copies the age answers of the version before. The first said the app never speaks of drugs; its tutor does when
# asked. Nudity stays "infrequent or mild": the body opens without the external genitals (Atlas.leftOut).
age = api("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")
if age["attributes"]["alcoholTobaccoOrDrugUseOrReferences"] == "NONE":
    api("PATCH", f"/v1/ageRatingDeclarations/{age['id']}", {"type": "ageRatingDeclarations", "id": age["id"], "attributes": {"alcoholTobaccoOrDrugUseOrReferences": "INFREQUENT_OR_MILD"}})
    print("age answers: drug references are infrequent or mild")
names = lambda: {n["attributes"]["locale"]: n for n in api("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations?limit=50")}
for locale in british.APPLE:
    if locale in texts: continue
    api("POST", "/v1/appStoreVersionLocalizations", {"type": "appStoreVersionLocalizations", "relationships": {"appStoreVersion": ref("appStoreVersions", mine["id"])}, "attributes": {
        "locale": locale, "description": british.british(speaks(us["description"], "en-US")), "keywords": british.KEYWORDS, "promotionalText": british.PROMOTION,
        "whatsNew": news["en-US"], "supportUrl": us["supportUrl"], "marketingUrl": us["marketingUrl"]}})
    # Apple may have made the name's own record along with it.
    have = names(); called = {"name": have["en-US"]["attributes"]["name"], "subtitle": british.SUBTITLE, "privacyPolicyUrl": have["en-US"]["attributes"]["privacyPolicyUrl"]}
    if locale in have: api("PATCH", f"/v1/appInfoLocalizations/{have[locale]['id']}", {"type": "appInfoLocalizations", "id": have[locale]["id"], "attributes": called})
    else: api("POST", "/v1/appInfoLocalizations", {"type": "appInfoLocalizations", "relationships": {"appInfo": ref("appInfos", info["id"])}, "attributes": {"locale": locale, **called}})
    print(locale, "added")
detail = api("GET", f"/v1/appStoreVersions/{mine['id']}/appStoreReviewDetail")
if not detail or not detail["attributes"].get("contactEmail"): sys.exit("the review contact did not come along: fill appStoreReviewDetail, then run again")
if pictures != "same": subprocess.run([sys.executable, "-I", os.path.join(os.path.dirname(os.path.abspath(__file__)), "store-upload.py"), version, pictures, "--keep"], check=True)
review = api("POST", "/v1/reviewSubmissions", {"type": "reviewSubmissions", "attributes": {"platform": "IOS"}, "relationships": {"app": ref("apps", APP)}})
api("POST", "/v1/reviewSubmissionItems", {"type": "reviewSubmissionItems", "relationships": {"reviewSubmission": ref("reviewSubmissions", review["id"]), "appStoreVersion": ref("appStoreVersions", mine["id"])}})
print("sent:", api("PATCH", f"/v1/reviewSubmissions/{review['id']}", {"type": "reviewSubmissions", "id": review["id"], "attributes": {"submitted": True}})["attributes"])
