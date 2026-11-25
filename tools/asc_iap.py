"""Tạo/cập nhật gói Vibe PLUS trên App Store Connect (chạy lại an toàn)."""
import os, time, json, hashlib, jwt, requests

APP_ID = "6838788968"
GROUP_NAME = "Vibe Plus"
SUBS = [  # productId, tên, chu kỳ, giá VND
    ("com.ngthanhphonglife.vibe.plus.monthly", "Vibe Plus Monthly", "ONE_MONTH", 19000),
    ("com.ngthanhphonglife.vibe.plus.yearly", "Vibe Plus Yearly", "ONE_YEAR", 99000),
]
LIFETIME = ("com.ngthanhphonglife.vibe.plus.lifetime", "Vibe Plus Lifetime", 199000)
SHOT = os.path.join(os.path.dirname(__file__), "review_plus.png")
LOC = {
    "vi": ("Vibe PLUS", "Mở khóa toàn bộ máy ảnh phim và bộ lọc."),
    "en-US": ("Vibe PLUS", "Unlock every film camera and style."),
}
BASE = "https://api.appstoreconnect.apple.com"


def token():
    t = int(time.time())
    return jwt.encode({"iss": os.environ["ISS"], "iat": t, "exp": t + 1100, "aud": "appstoreconnect-v1"},
                      os.environ["P8"], algorithm="ES256", headers={"kid": os.environ["KID"]})


def call(method, path, body=None, ok=(200, 201, 204)):
    r = requests.request(method, BASE + path, headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"},
                         data=json.dumps(body) if body is not None else None)
    if r.status_code not in ok:
        print("!!", method, path, r.status_code, r.text[:800])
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


def upload_shot(kind, rel_type, rel_id):
    data = open(SHOT, "rb").read()
    j = call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"fileName": "plus.png", "fileSize": len(data)},
                                     "relationships": {rel_type: {"data": {"type": {"subscription": "subscriptions", "inAppPurchaseV2": "inAppPurchases"}[rel_type], "id": rel_id}}}}})
    if not j: return
    sid = j["data"]["id"]
    for op in j["data"]["attributes"]["uploadOperations"]:
        chunk = data[op["offset"]: op["offset"] + op["length"]]
        requests.request(op["method"], op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]}, data=chunk)
    call("PATCH", f"/v1/{kind}/{sid}", {"data": {"type": kind, "id": sid, "attributes": {"uploaded": True,
                                        "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    print("   screenshot uploaded")


def main():
    terr = territories()
    print("territories", len(terr))

    # --- Nhóm đăng ký
    groups = all_pages(f"/v1/apps/{APP_ID}/subscriptionGroups")
    g = next((x for x in groups if x["attributes"]["referenceName"] == GROUP_NAME), None)
    if not g:
        g = call("POST", "/v1/subscriptionGroups", {"data": {"type": "subscriptionGroups", "attributes": {"referenceName": GROUP_NAME},
                 "relationships": {"app": {"data": {"type": "apps", "id": APP_ID}}}}})["data"]
    gid = g["id"]; print("group", gid)
    have = {x["attributes"]["locale"] for x in all_pages(f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations")}
    for loc, (name, _) in LOC.items():
        if loc not in have:
            call("POST", "/v1/subscriptionGroupLocalizations", {"data": {"type": "subscriptionGroupLocalizations",
                 "attributes": {"name": name, "locale": loc}, "relationships": {"subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": gid}}}}})

    existing = {s["attributes"]["productId"]: s for s in all_pages(f"/v1/subscriptionGroups/{gid}/subscriptions")}
    for level, (pid, name, period, price) in enumerate(SUBS, start=1):
        print("subscription", pid)
        s = existing.get(pid)
        if not s:
            s = call("POST", "/v1/subscriptions", {"data": {"type": "subscriptions", "attributes": {"name": name, "productId": pid,
                     "subscriptionPeriod": period, "familySharable": False, "groupLevel": level},
                     "relationships": {"group": {"data": {"type": "subscriptionGroups", "id": gid}}}}})
            if not s: continue
            s = s["data"]
        sid = s["id"]
        print("   state", s["attributes"].get("state"))
        have = {x["attributes"]["locale"] for x in all_pages(f"/v1/subscriptions/{sid}/subscriptionLocalizations")}
        for loc, (n, d) in LOC.items():
            if loc not in have:
                call("POST", "/v1/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
                     "attributes": {"name": n, "locale": loc, "description": d},
                     "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})
        call("POST", "/v1/subscriptionAvailabilities", {"data": {"type": "subscriptionAvailabilities",
             "attributes": {"availableInNewTerritories": True},
             "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}, "availableTerritories": {"data": terr}}}},
             ok=(200, 201, 409))
        # giá: đặt cho Việt Nam rồi quy đổi tương đương cho mọi nước
        cur = all_pages(f"/v1/subscriptions/{sid}/prices?filter[territory]=VNM&include=subscriptionPricePoint&limit=5")
        cur_ok = False
        if cur:
            j = call("GET", f"/v1/subscriptions/{sid}/prices?filter[territory]=VNM&include=subscriptionPricePoint&limit=5") or {}
            for inc in j.get("included", []):
                if abs(float(inc["attributes"].get("customerPrice", 0)) - price) < 1: cur_ok = True
        if cur and not cur_ok:
            old = all_pages(f"/v1/subscriptions/{sid}/prices?limit=200")
            print("   removing old prices", len(old))
            for o in old:
                call("DELETE", f"/v1/subscriptionPrices/{o['id']}", ok=(200, 204, 404, 409))
        if not cur_ok:
            pts = all_pages(f"/v1/subscriptions/{sid}/pricePoints?filter[territory]=VNM&limit=200")
            base = closest(pts, price)
            eq = all_pages(f"/v1/subscriptionPricePoints/{base['id']}/equalizations?limit=200")
            n = 0
            for pp in [base] + eq:
                if call("POST", "/v1/subscriptionPrices", {"data": {"type": "subscriptionPrices",
                        "attributes": {"preserveCurrentPrice": False},
                        "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}},
                                          "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": pp["id"]}}}}},
                        ok=(200, 201, 409)) is not None:
                    n += 1
            print("   prices set", n)
        if not call("GET", f"/v1/subscriptions/{sid}/appStoreReviewScreenshot", ok=(200,)) or \
           not (call("GET", f"/v1/subscriptions/{sid}/appStoreReviewScreenshot", ok=(200,)) or {}).get("data"):
            upload_shot("subscriptionAppStoreReviewScreenshots", "subscription", sid)

    # --- Trọn đời (mua một lần)
    pid, name, price = LIFETIME
    print("lifetime", pid)
    iaps = {x["attributes"]["productId"]: x for x in all_pages(f"/v1/apps/{APP_ID}/inAppPurchasesV2?limit=200")}
    iap = iaps.get(pid)
    if not iap:
        iap = call("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases", "attributes": {"name": name, "productId": pid,
                   "inAppPurchaseType": "NON_CONSUMABLE", "familySharable": False},
                   "relationships": {"app": {"data": {"type": "apps", "id": APP_ID}}}}})
        iap = iap["data"] if iap else None
    if iap:
        iid = iap["id"]
        print("   state", iap["attributes"].get("state"))
        have = {x["attributes"]["locale"] for x in all_pages(f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations")}
        for loc, (n, d) in LOC.items():
            if loc not in have:
                call("POST", "/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
                     "attributes": {"name": n + (" (trọn đời)" if loc == "vi" else " Lifetime"), "locale": loc, "description": d},
                     "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iid}}}}})
        call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {"type": "inAppPurchaseAvailabilities",
             "attributes": {"availableInNewTerritories": True},
             "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iid}}, "availableTerritories": {"data": terr}}}},
             ok=(200, 201, 409))
        manual = call("GET", f"/v1/inAppPurchasePriceSchedules/{iid}/manualPrices?include=inAppPurchasePricePoint", ok=(200, 404)) or {}
        okp = any(abs(float(i["attributes"].get("customerPrice", 0)) - price) < 1 for i in manual.get("included", []))
        print("   lifetime price ok", okp)
        if not okp:
            pts = all_pages(f"/v2/inAppPurchases/{iid}/pricePoints?filter[territory]=VNM&limit=200")
            base = closest(pts, price)
            call("POST", "/v1/inAppPurchasePriceSchedules", {
                "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
                    "inAppPurchase": {"data": {"type": "inAppPurchases", "id": iid}},
                    "baseTerritory": {"data": {"type": "territories", "id": "VNM"}},
                    "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p1}"}]}}},
                "included": [{"type": "inAppPurchasePrices", "id": "${p1}", "attributes": {"startDate": None},
                              "relationships": {"inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": base["id"]}}}}]})
            print("   price schedule set")
        shot = call("GET", f"/v2/inAppPurchases/{iid}/appStoreReviewScreenshot", ok=(200, 404))
        if not shot or not shot.get("data"):
            upload_shot("inAppPurchaseAppStoreReviewScreenshots", "inAppPurchaseV2", iid)

    # --- Trạng thái cuối
    for s in all_pages(f"/v1/subscriptionGroups/{gid}/subscriptions"):
        print("FINAL", s["attributes"]["productId"], s["attributes"].get("state"))
    for x in all_pages(f"/v1/apps/{APP_ID}/inAppPurchasesV2?limit=200"):
        print("FINAL", x["attributes"]["productId"], x["attributes"].get("state"))
    for a in all_pages(f"/v1/apps/{APP_ID}/appInfos"):
        pass


main()
