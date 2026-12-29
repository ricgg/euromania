"""Checks firestore.rules on the live project with two throwaway anonymous users, and cleans up after itself."""
import json, re, secrets, urllib.error, urllib.request
src = open("lib/live.dart", encoding="utf-8").read() if __import__("os").path.exists("lib/live.dart") else ""
KEY = (re.search(r"apiKey = '([^']+)'", src) or [0, "AIzaSyBS8rqZ5WMqEXIgJdqYTMDYd86M9PFObrc"])[1]
P = "projects/euromania-acd25/databases/(default)/documents"; F = f"https://firestore.googleapis.com/v1/{P}"; ID = "https://identitytoolkit.googleapis.com/v1/accounts"
def call(url, body=None, token=None, method=None):
    r = urllib.request.Request(url, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json", **({"Authorization": "Bearer " + token} if token else {})}, method=method)
    try:
        with urllib.request.urlopen(r, timeout=20) as f: return f.status, json.loads(f.read() or "{}")
    except urllib.error.HTTPError as e: return e.code, json.loads(e.read() or "{}")
def user():
    s, j = call(f"{ID}:signUp?key={KEY}", {"returnSecureToken": True}); assert s == 200, j; return j["localId"], j["idToken"]
def write(name, owner, token, data="x", extra=None, stamp=True):
    w = {"update": {"name": f"{P}/shared/{name}", "fields": {"owner": {"stringValue": owner}, "data": {"stringValue": data}, **(extra or {})}}}
    if stamp: w["updateTransforms"] = [{"fieldPath": "updated", "setToServerValue": "REQUEST_TIME"}]
    return call(f"{F}:commit", {"writes": [w]}, token)[0]
(a, ta), (b, tb) = user(), user(); n, m = secrets.token_hex(32), secrets.token_hex(32); ok = True
def check(what, got, want):
    global ok; good = got == want; ok &= good; print("ok  " if good else "FAIL", what, got)
try:
    check("owner creates", write(n, a, ta), 200)
    check("owner updates", write(n, a, ta, "y"), 200)
    check("anyone with the name reads", call(f"{F}/shared/{n}")[0], 200)
    check("an unknown name gives nothing", call(f"{F}/shared/{m}")[0] in (403, 404), True)
    check("listing is refused", call(f"{F}/shared")[0], 403)
    check("listing is refused to users too", call(f"{F}/shared", token=tb)[0], 403)
    check("another user cannot overwrite", write(n, b, tb), 403)
    check("another user cannot pass as the owner", write(n, a, tb), 403)
    check("another user cannot delete", call(f"{F}/shared/{n}", token=tb, method="DELETE")[0], 403)
    check("without a user nothing is written", write(m, a, None), 403)
    check("cannot create for someone else", write(m, a, tb), 403)
    check("odd names are refused", write("hello", a, ta), 403)
    check("extra fields are refused", write(m, a, ta, extra={"z": {"stringValue": "1"}}), 403)
    check("the time cannot be left out", write(m, a, ta, stamp=False), 403)
    check("too much is refused", write(m, a, ta, "x" * 400001), 403)
    check("other places are closed", call(f"{F}/other/x")[0], 403)
finally:
    check("owner deletes", call(f"{F}/shared/{n}", token=ta, method="DELETE")[0], 200)
    for t in (ta, tb): check("test user removed", call(f"{ID}:delete?key={KEY}", {"idToken": t})[0], 200)
raise SystemExit(0 if ok else 1)
