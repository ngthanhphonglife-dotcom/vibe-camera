"""Hàm dùng chung gọi App Store Connect API."""
import os, time, json, hashlib, jwt, requests

APP_ID = "6838788968"
BASE = "https://api.appstoreconnect.apple.com"


def token():
    t = int(time.time())
    return jwt.encode({"iss": os.environ["ISS"], "iat": t, "exp": t + 1100, "aud": "appstoreconnect-v1"},
                      os.environ["P8"], algorithm="ES256", headers={"kid": os.environ["KID"]})


def call(method, path, body=None, ok=(200, 201, 204)):
    for attempt in range(4):
        r = requests.request(method, BASE + path, headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"},
                             data=json.dumps(body) if body is not None else None)
        if r.status_code == 401 and attempt < 3:
            time.sleep(3 * (attempt + 1)); continue
        break
    if r.status_code not in ok:
        print("!!", method, path, r.status_code, r.text[:4000])
        return None
    return r.json() if r.text else {}


def all_pages(path):
    out = []
    while path:
        j = call("GET", path)
        if not j: break
        out += j.get("data", [])
        nxt = j.get("links", {}).get("next")
        path = nxt.replace(BASE, "") if nxt else None
    return out


def territories():
    return [{"type": "territories", "id": t["id"]} for t in all_pages("/v1/territories?limit=200")]


def closest(points, target):
    best = min(points, key=lambda p: abs(float(p["attributes"]["customerPrice"]) - target))
    print("   price", best["attributes"]["customerPrice"], "for target", target)
    return best
