#!/usr/bin/env python3
"""lanes.py <ios|android> list | start <lane>[:<image>] ... | stop [<lane> ...] | get <lane> <folder> [<name> ...]
The build machines of both apps: GitHub's runners on founden-bot/humanome-ios and founden-bot/humanome-android. push.sh
sends the sources; a lane (tools/steps.sh says which there are) then builds every new commit of main until ten minutes
pass without one, and leaves its results on the branch results-<lane>. `get` fetches commit.txt, steps.log and every
result whose path holds one of the names, by commit, so no old copy answers."""
import json, os, subprocess, sys, urllib.error, urllib.request
app, what, rest = sys.argv[1], sys.argv[2], sys.argv[3:]
REPO = f"/repos/founden-bot/humanome-{app}"
def gh(method, path, body=None):
    q = urllib.request.Request(f"{os.environ['FOUNDEN_BACKEND_URL']}/enterprise/companies/{os.environ['FOUNDEN_COMPANY_ID']}/github",
        data=json.dumps({"method": method, "path": path, **({"body": body} if body else {})}).encode(),
        headers={"Authorization": "Bearer " + os.environ["FOUNDEN_API_TOKEN"], "Content-Type": "application/json"})
    try: return json.load(urllib.request.urlopen(q, timeout=40))
    except urllib.error.HTTPError as e: sys.exit(f"{method} {path}: {e.code} {e.read().decode()[:400]}")
def runs(n): return gh("GET", f"{REPO}/actions/runs?per_page={n}")["body"]["workflow_runs"]
if what == "list":
    for r in runs(12): print(r["id"], r["display_title"], r["status"], r["conclusion"] or "", r["run_started_at"], r["head_sha"][:7])
elif what == "start":
    for a in rest:
        lane, _, image = a.partition(":")
        inputs = {"lane": lane, **({"image": image or "macos-latest"} if app == "ios" else {})}
        print(lane, gh("POST", f"{REPO}/actions/workflows/session.yml/dispatches", {"ref": "main", "inputs": inputs})["status"])
elif what == "stop":
    for r in runs(20):
        if r["status"] != "completed" and (not rest or r["display_title"].split()[-1] in rest): print(r["display_title"], gh("POST", f"{REPO}/actions/runs/{r['id']}/cancel")["status"])
elif what == "get":
    lane, folder, names = rest[0], rest[1], rest[2:]
    sha = gh("GET", f"{REPO}/commits/results-{lane}")["body"]["sha"]
    have = [t["path"] for t in gh("GET", f"{REPO}/git/trees/{sha}?recursive=1")["body"]["tree"] if t["type"] == "blob"]
    want = [p for p in have if p in ("commit.txt", "steps.log") or any(n in p for n in names)]
    os.makedirs(folder, exist_ok=True)
    config = "".join(f'url = "https://raw.githubusercontent.com/founden-bot/humanome-{app}/{sha}/{p}"\noutput = "{folder}/{p}"\n' for p in want)
    subprocess.run(["curl", "-sS", "-f", "-Z", "--parallel-max", "8", "--create-dirs", "--retry", "2", "-K", "-"], input=config, text=True, check=True)
    print(open(f"{folder}/commit.txt").read().strip(), "|", len(want), "files of", len(have))
else: sys.exit(__doc__)
