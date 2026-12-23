#!/usr/bin/env python3
"""store-upload.py <version> <folder> [--keep]
Puts the pictures of each language into <version> at App Store Connect: <folder>/<App Store language>/iphone/* and
.../ipad/* (store-shots.mjs makes them), in the order of their names, in place of what that language showed. Apple takes
them only while the version is being prepared. Without --keep it says what would go up."""
import hashlib, json, os, sys, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
APP, DOOR = "6850567952", f"{os.environ['FOUNDEN_BACKEND_URL']}/enterprise/companies/{os.environ['FOUNDEN_COMPANY_ID']}/app-store/api"
version, folder, keep = sys.argv[1], sys.argv[2], "--keep" in sys.argv
KINDS = {"iphone": "APP_IPHONE_67", "ipad": "APP_IPAD_PRO_3GEN_129"}

def api(method, path, data=None):
    q = urllib.request.Request(DOOR + path, method=method, data=json.dumps({"data": data}).encode() if data is not None else None,
        headers={"Authorization": "Bearer " + os.environ["FOUNDEN_API_TOKEN"], "Content-Type": "application/json"})
    try: body = urllib.request.urlopen(q, timeout=60).read()
    except urllib.error.HTTPError as e: sys.exit(f"{method} {path}: {e.code} {e.read().decode()[:900]}")
    return json.loads(body)["data"] if body.strip() else None

def ref(kind, id): return {"data": {"type": kind, "id": id}}

def picture(shots, path):
    data = open(path, "rb").read()
    d = api("POST", "/v1/appScreenshots", {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)}, "relationships": {"appScreenshotSet": ref("appScreenshotSets", shots)}})
    for o in d["attributes"]["uploadOperations"]:
        q = urllib.request.Request(o["url"], method=o["method"], data=data[o["offset"]:o["offset"] + o["length"]], headers={h["name"]: h["value"] for h in o["requestHeaders"]})
        urllib.request.urlopen(q, timeout=120).read()
    api("PATCH", f"/v1/appScreenshots/{d['id']}", {"type": "appScreenshots", "id": d["id"], "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}})
    return d["id"]

mine = next((v for v in api("GET", f"/v1/apps/{APP}/appStoreVersions?limit=10") if v["attributes"]["versionString"] == version), None)
if not mine: sys.exit(f"{version} is not at Apple yet: next-version.py makes it")
print(version, mine["attributes"]["appVersionState"])
for l in api("GET", f"/v1/appStoreVersions/{mine['id']}/appStoreVersionLocalizations?limit=50"):
    locale = l["attributes"]["locale"]
    for kind, shown in KINDS.items():
        here = os.path.join(folder, locale, kind)
        files = sorted(f for f in os.listdir(here) if f.endswith((".png", ".jpg"))) if os.path.isdir(here) else []
        if not files: print(locale, kind, "nothing here: it keeps what it shows"); continue
        old = [s for s in api("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets") if s["attributes"]["screenshotDisplayType"] == shown]
        if not keep: print(locale, kind, len(files), "would go up", "in place of a set" if old else ""); continue
        for s in old: api("DELETE", f"/v1/appScreenshotSets/{s['id']}")
        shots = api("POST", "/v1/appScreenshotSets", {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": shown}, "relationships": {"appStoreVersionLocalization": ref("appStoreVersionLocalizations", l["id"])}})["id"]
        with ThreadPoolExecutor(6) as x: ids = list(x.map(lambda f: picture(shots, os.path.join(here, f)), files))
        api("PATCH", f"/v1/appScreenshotSets/{shots}/relationships/appScreenshots", [{"type": "appScreenshots", "id": i} for i in ids])
        print(locale, kind, len(ids), "up")
