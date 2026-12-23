#!/usr/bin/env python3
"""store-kept.py <version> <new folder>
Fetches the store pictures kept with the company's files ("App Store pictures <version> <language>.zip", folder app-store)
into <new folder>/<App Store language>/iphone|ipad, ready for store-upload.py. Mexico shows Spain's."""
import io, json, os, shutil, sys, urllib.request, zipfile
from concurrent.futures import ThreadPoolExecutor
version, out = sys.argv[1:3]
DOOR = f"{os.environ['FOUNDEN_BACKEND_URL']}/enterprise/companies/{os.environ['FOUNDEN_COMPANY_ID']}/files"
def get(url): return urllib.request.urlopen(urllib.request.Request(url, headers={"Authorization": "Bearer " + os.environ["FOUNDEN_API_TOKEN"]}), timeout=120).read()
kept = {}
for f in json.loads(get(DOOR))["files"]:
    if f["name"].startswith(f"App Store pictures {version} ") and f["name"].endswith(".zip"): kept.setdefault(f["name"], f["id"])
if not kept: sys.exit(f"no pictures of {version} are kept")
os.makedirs(out)
def fetch(name):
    with zipfile.ZipFile(io.BytesIO(get(f"{DOOR}/{kept[name]}/file"))) as z: z.extractall(out)
    print(name, flush=True)
with ThreadPoolExecutor(6) as x: list(x.map(fetch, sorted(kept)))
if os.path.isdir(f"{out}/es-ES"): shutil.copytree(f"{out}/es-ES", f"{out}/es-MX")
print(sum(len(f) for _, _, f in os.walk(out)), "pictures in", len(os.listdir(out)), "languages")
