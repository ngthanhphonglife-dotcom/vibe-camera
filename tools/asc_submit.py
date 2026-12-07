"""Chuẩn bị toàn bộ hồ sơ App Store cho Vibe Camera và (tuỳ chọn) nộp duyệt. Chạy lại an toàn."""
import os, re, sys, glob, json, time, hashlib, requests
sys.path.insert(0, os.path.dirname(__file__))
import asc_iap as A
call, all_pages, BASE = A.call, A.all_pages, A.BASE

APP = A.APP_ID
VERSION = open(os.path.join(os.path.dirname(__file__), "..", "VERSION")).read().strip()
SUBMIT = os.environ.get("SUBMIT", "") == "1"
PRIVACY = os.environ.get("PRIVACY_URL", "").strip()
SUPPORT = os.environ.get("SUPPORT_URL", "").strip() or (PRIVACY.rsplit("/", 1)[0] + "/support.html" if PRIVACY else "")
EMAIL = os.environ.get("CONTACT_EMAIL", "ngthanhphong.life@gmail.com")
PHONE = os.environ.get("CONTACT_PHONE", "").strip()
FIRST = os.environ.get("CONTACT_FIRST", "Phong")
LAST = os.environ.get("CONTACT_LAST", "Nguyen")
ROOT = os.path.join(os.path.dirname(__file__), "..")

# ---- đọc nội dung từ docs/store/listing.md
md = open(os.path.join(ROOT, "docs/store/listing.md"), encoding="utf-8").read()
def block(title):
    m = re.search(r"## " + re.escape(title) + r".*?\n(.*?)(?=\n## |\Z)", md, re.S)
    t = m.group(1)
    def f(label):
        mm = re.search(r"\*\*" + re.escape(label) + r"[^*]*\*\*\s*(.*?)(?=\n\*\*|\Z)", t, re.S)
        return mm.group(1).strip() if mm else ""
    return dict(name=f("Name"), subtitle=f("Subtitle"), promo=f("Promotional text"), keywords=f("Keywords"), desc=f("Description"))
LOCALES = {"en-US": block("Tiếng Anh (en-US)"), "vi": block("Tiếng Việt (vi)")}
SHOTPREFIX = {"en-US": "en_", "vi": "vi_"}
WHATS_NEW = {
    "en-US": "New: free retouch tools (skin, face, body, background, object removal), drag & zoom crop, more fonts, cleaner film looks, and a single one-time Vibe PLUS purchase.",
    "vi": "Mới: công cụ làm đẹp miễn phí (da, mặt, dáng, nền, xóa vật thể), cắt ảnh kéo và thu phóng, thêm kiểu chữ, bộ lọc phim sạch hạt hơn, và Vibe PLUS chỉ một lần mua.",
}

def step(s): print("\n==", s)

# ---- 1. build
step("build")
builds = call("GET", f"/v1/builds?filter[app]={APP}&sort=-uploadedDate&limit=30&include=preReleaseVersion") or {}
pre = {i["id"]: i["attributes"]["version"] for i in builds.get("included", []) if i["type"] == "preReleaseVersions"}
build = None
for b in builds.get("data", []):
    pv = pre.get(((b["relationships"].get("preReleaseVersion") or {}).get("data") or {}).get("id"))
    if pv == VERSION and b["attributes"]["processingState"] == "VALID" and not b["attributes"]["expired"]:
        build = b; break
print("build", build and (build["id"], build["attributes"]["version"]))

# ---- 2. phiên bản
step("version " + VERSION)
vers = all_pages(f"/v1/apps/{APP}/appStoreVersions?limit=50")
for v in vers: print("  existing", v["attributes"]["versionString"], v["attributes"]["appStoreState"])
ver = next((v for v in vers if v["attributes"]["versionString"] == VERSION), None)
if not ver:
    ed = next((v for v in vers if v["attributes"]["appStoreState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")), None)
    if ed:
        ver = (call("PATCH", f"/v1/appStoreVersions/{ed['id']}", {"data": {"type": "appStoreVersions", "id": ed["id"], "attributes": {"versionString": VERSION}}}) or {}).get("data")
    else:
        ver = (call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": VERSION, "releaseType": "AFTER_APPROVAL"},
               "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}}) or {}).get("data")
if not ver: sys.exit("không tạo được phiên bản")
vid = ver["id"]
call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid, "attributes": {"copyright": "2026 Nguyen Thanh Phong", "releaseType": "AFTER_APPROVAL"}}}, ok=(200,))
if build:
    call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": build["id"]}}, ok=(200, 204))
    print("  build attached")
call("PATCH", f"/v1/builds/{build['id']}", {"data": {"type": "builds", "id": build["id"], "attributes": {"usesNonExemptEncryption": False}}}, ok=(200, 409)) if build else None

# ---- 3. ngôn ngữ của phiên bản + ảnh
step("localizations")
locs = {l["attributes"]["locale"]: l for l in all_pages(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")}
for loc, d in LOCALES.items():
    attrs = {"description": d["desc"], "keywords": d["keywords"], "promotionalText": d["promo"], "whatsNew": WHATS_NEW[loc]}
    if SUPPORT: attrs["supportUrl"] = SUPPORT
    if os.environ.get("MARKETING_URL"): attrs["marketingUrl"] = os.environ["MARKETING_URL"]
    if loc in locs:
        r = call("PATCH", f"/v1/appStoreVersionLocalizations/{locs[loc]['id']}", {"data": {"type": "appStoreVersionLocalizations", "id": locs[loc]["id"], "attributes": attrs}}, ok=(200,))
        if r is None:  # lần phát hành đầu chưa cho sửa "whatsNew"
            attrs.pop("whatsNew", None)
            r = call("PATCH", f"/v1/appStoreVersionLocalizations/{locs[loc]['id']}", {"data": {"type": "appStoreVersionLocalizations", "id": locs[loc]["id"], "attributes": attrs}})
    else:
        attrs["locale"] = loc
        r = call("POST", "/v1/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations", "attributes": attrs,
                 "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        if r: locs[loc] = r["data"]
    print("  ", loc, "ok" if r else "LỖI")

def upload(kind_set_id, path):
    data = open(path, "rb").read()
    j = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
              "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": kind_set_id}}}}})
    if not j: return None
    sid = j["data"]["id"]
    for op in j["data"]["attributes"]["uploadOperations"]:
        requests.request(op["method"], op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]}, data=data[op["offset"]: op["offset"] + op["length"]])
    call("PATCH", f"/v1/appScreenshots/{sid}", {"data": {"type": "appScreenshots", "id": sid, "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    return sid

step("screenshots")
for loc, l in locs.items():
    sets = all_pages(f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets")
    st = next((s for s in sets if s["attributes"]["screenshotDisplayType"] in ("APP_IPHONE_69", "APP_IPHONE_67")), None)
    for dt in ("APP_IPHONE_69", "APP_IPHONE_67"):
        if st: break
        st = (call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": dt},
              "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": l["id"]}}}}}, ok=(200, 201, 409)) or {}).get("data")
    if not st: continue
    have = all_pages(f"/v1/appScreenshotSets/{st['id']}/appScreenshots")
    if len(have) >= 6:
        print("  ", loc, "đã có", len(have), "ảnh"); continue
    for h in have: call("DELETE", f"/v1/appScreenshots/{h['id']}", ok=(200, 204))
    files = sorted(glob.glob(os.path.join(ROOT, "docs/store/shots", SHOTPREFIX[loc] + "*.png")))
    for f in files: upload(st["id"], f)
    print("  ", loc, "đã tải", len(files), "ảnh")

# ---- 4. app info: danh mục, tên, quyền riêng tư, độ tuổi
step("app info")
infos = all_pages(f"/v1/apps/{APP}/appInfos")
info = next((i for i in infos if i["attributes"].get("appStoreState") in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "READY_FOR_REVIEW", "METADATA_REJECTED")), infos[0] if infos else None)
if info:
    iid = info["id"]
    call("PATCH", f"/v1/appInfos/{iid}", {"data": {"type": "appInfos", "id": iid, "relationships": {
        "primaryCategory": {"data": {"type": "appCategories", "id": "PHOTO_AND_VIDEO"}},
        "secondaryCategory": {"data": {"type": "appCategories", "id": "LIFESTYLE"}}}}})
    il = {x["attributes"]["locale"]: x for x in all_pages(f"/v1/appInfos/{iid}/appInfoLocalizations")}
    for loc, d in LOCALES.items():
        a = {"subtitle": d["subtitle"]}
        if PRIVACY: a["privacyPolicyUrl"] = PRIVACY
        if loc in il:
            call("PATCH", f"/v1/appInfoLocalizations/{il[loc]['id']}", {"data": {"type": "appInfoLocalizations", "id": il[loc]["id"], "attributes": a}})
        else:
            a.update(locale=loc, name=d["name"])
            call("POST", "/v1/appInfoLocalizations", {"data": {"type": "appInfoLocalizations", "attributes": a,
                 "relationships": {"appInfo": {"data": {"type": "appInfos", "id": iid}}}}})
    age = call("GET", f"/v1/appInfos/{iid}/ageRatingDeclaration", ok=(200, 404))
    if age and age.get("data"):
        aid = age["data"]["id"]
        cur = age["data"]["attributes"]
        BOOLS = {"gambling", "lootBox", "messagingAndChat", "parentalControls", "ageAssurance", "unrestrictedWebAccess",
                 "userGeneratedContent", "advertising", "healthOrWellnessTopics", "socialMedia", "datingAndRelationships", "sharedLocation", "socialMediaAgeRestricted"}
        z = {}
        for k, v in cur.items():
            if "verride" in k or k in ("kidsAgeBand", "developerAgeRatingInfoUrl", "gracRatingClassificationNumber"): continue
            if v is None:
                z[k] = False if k in BOOLS else "NONE"
        print("  age rating gửi:", sorted(z))
        r = call("PATCH", f"/v1/ageRatingDeclarations/{aid}", {"data": {"type": "ageRatingDeclarations", "id": aid, "attributes": z}})
        print("  age rating", "ok" if r else "LỖI")
call("PATCH", f"/v1/apps/{APP}", {"data": {"type": "apps", "id": APP, "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}}, ok=(200, 409))

# ---- 5. giá: miễn phí
step("price")
sched = call("GET", f"/v1/apps/{APP}/appPriceSchedule", ok=(200, 404))
have_price = False
if sched and sched.get("data"):
    mp = call("GET", f"/v1/appPriceSchedules/{sched['data']['id']}/manualPrices", ok=(200, 404)) or {}
    have_price = bool(mp.get("data"))
    print("  manual prices:", len(mp.get("data", [])))
if not have_price:
    pts = all_pages(f"/v1/apps/{APP}/appPricePoints?filter[territory]=USA&limit=200")
    print("  price points:", len(pts), [p["attributes"].get("customerPrice") for p in pts[:3]])
    free = next((p for p in pts if float(p["attributes"].get("customerPrice") or 0) == 0), None)
    if free:
        r = call("POST", "/v1/appPriceSchedules", {"data": {"type": "appPriceSchedules", "relationships": {
            "app": {"data": {"type": "apps", "id": APP}}, "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
            "manualPrices": {"data": [{"type": "appPrices", "id": "${p}"}]}}},
            "included": [{"type": "appPrices", "id": "${p}", "attributes": {"startDate": None}, "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]})
        print("  đặt giá miễn phí", "ok" if r else "LỖI")
    else:
        print("  không thấy mức giá 0")

# ---- 6. thông tin cho người duyệt
step("review detail")
if PHONE:
    notes = (
        "1) SCREEN RECORDING: attached to this submission (recorded on a physical iPhone running the latest iOS). It starts from launching the app and shows: "
        "taking a photo with a film look, picking a photo, editing (filters, crop, text, retouch), saving, and the Vibe PLUS purchase / restore screen. "
        "The app has NO account registration, login or account deletion, and NO user-generated content or social features.\n\n"
        "2) PURPOSE AND AUDIENCE: Vibe Camera is a film-style camera and simple photo editor for everyday iPhone users (especially people who like a "
        "soft film look). It solves the problem of getting a nice look quickly without complicated editing apps: one tap on a film filter, easy crop, text, and free "
        "on-device retouch tools (skin smoothing, face and body reshape, background blur or replace, small object removal).\n\n"
        "3) HOW TO USE: No setup, login or sample files are needed. Allow Camera access to shoot, or tap the photo button to pick an image from the library. "
        "Main features: the camera screen (choose a film camera at the bottom), the editor (tabs: Filter, Retouch, Adjust, Film, Crop, Text) and the Vibe PLUS screen "
        "(Settings > Vibe PLUS). For retouch, use a photo with a clear face; body and background tools need a person visible from shoulders to feet.\n\n"
        "4) EXTERNAL SERVICES: None. All processing runs on the device. The app uses only Apple frameworks: AVFoundation (camera), Core Image (filters), "
        "Vision (on-device face, body and person segmentation for retouch) and StoreKit 2 (the in-app purchase handled by Apple). "
        "No servers, no analytics, no ads, no AI cloud services, no data leaves the device.\n\n"
        "5) REGIONS: The app and its features are identical in all regions. The interface is available in Vietnamese and English.\n\n"
        "6) REGULATED INDUSTRY / THIRD-PARTY MATERIAL: Not applicable. The app is not in a regulated industry and includes no third-party protected material "
        "(all filters, icons and artwork are original).\n\n"
        "IN-APP PURCHASE: Vibe PLUS Lifetime (non-consumable, com.ngthanhphonglife.vibe.plus.lifetime) unlocks extra film cameras. Everything else is free. "
        "The purchase is submitted together with this app version."
    )
    attrs = {"contactFirstName": FIRST, "contactLastName": LAST, "contactPhone": PHONE, "contactEmail": EMAIL, "demoAccountRequired": False, "notes": notes}
    cur = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail", ok=(200, 404))
    if cur and cur.get("data"):
        call("PATCH", f"/v1/appStoreReviewDetails/{cur['data']['id']}", {"data": {"type": "appStoreReviewDetails", "id": cur["data"]["id"], "attributes": attrs}})
    else:
        call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
             "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
    print("  đã điền")
else:
    print("  THIẾU số điện thoại liên hệ (CONTACT_PHONE)")

# ---- 6b. video quay màn hình đính kèm cho người duyệt
step("review attachment")
vp = os.path.join(ROOT, "docs/store/review.mp4")
cur = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail", ok=(200, 404))
if os.path.exists(vp) and cur and cur.get("data"):
    rid = cur["data"]["id"]
    olds = all_pages(f"/v1/appStoreReviewDetails/{rid}/appStoreReviewAttachments")
    if any(o["attributes"].get("fileName") == "Vibe_Camera_App_Review.mp4" and o["attributes"].get("assetDeliveryState", {}).get("state") == "COMPLETE" for o in olds):
        print("  đã có video")
    else:
        data = open(vp, "rb").read()
        j = call("POST", "/v1/appStoreReviewAttachments", {"data": {"type": "appStoreReviewAttachments", "attributes": {"fileName": "Vibe_Camera_App_Review.mp4", "fileSize": len(data)},
                  "relationships": {"appStoreReviewDetail": {"data": {"type": "appStoreReviewDetails", "id": rid}}}}})
        if j:
            aid = j["data"]["id"]
            for op in j["data"]["attributes"]["uploadOperations"]:
                requests.request(op["method"], op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]}, data=data[op["offset"]: op["offset"] + op["length"]])
            r = call("PATCH", f"/v1/appStoreReviewAttachments/{aid}", {"data": {"type": "appStoreReviewAttachments", "id": aid, "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            print("  đã tải video", "ok" if r else "LỖI")

# ---- 7. gói mua trong app (phải gửi duyệt cùng phiên bản app)
step("in-app purchase")
IAP_SHOT = os.path.join(ROOT, "docs/store/iap_review.png")
iaps = {x["attributes"]["productId"]: x for x in all_pages(f"/v1/apps/{APP}/inAppPurchasesV2?limit=200")}
life = iaps.get("com.ngthanhphonglife.vibe.plus.lifetime")
def iap_state():
    j = call("GET", f"/v2/inAppPurchases/{life['id']}", ok=(200,))
    return (j or {}).get("data", {}).get("attributes", {}).get("state")
if not life:
    print("  KHÔNG thấy gói lifetime")
else:
    iid = life["id"]
    print("  lifetime trước:", iap_state())
    # tên + mô tả hiển thị
    locs = {l["attributes"]["locale"]: l for l in all_pages(f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations")}
    for loc, (nm, ds) in {"en-US": ("Vibe PLUS Lifetime", "Unlock everything once, yours forever."),
                          "vi": ("Vibe PLUS Trọn đời", "Mua một lần, dùng trọn đời.")}.items():
        if loc not in locs:
            call("POST", "/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
                 "attributes": {"locale": loc, "name": nm, "description": ds},
                 "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iid}}}}})
            print("  thêm tên", loc)
    # bán ở mọi quốc gia
    av = call("GET", f"/v2/inAppPurchases/{iid}/inAppPurchaseAvailability", ok=(200, 404))
    if not av or not av.get("data"):
        terr = [{"type": "territories", "id": t["id"]} for t in all_pages("/v1/territories?limit=200")]
        call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {"type": "inAppPurchaseAvailabilities",
             "attributes": {"availableInNewTerritories": True},
             "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iid}},
                               "availableTerritories": {"data": terr}}}})
        print("  đặt bán ở", len(terr), "quốc gia")
    # ghi chú + ảnh màn hình cho người duyệt (thay bằng màn Vibe PLUS hiện tại)
    call("PATCH", f"/v2/inAppPurchases/{iid}", {"data": {"type": "inAppPurchases", "id": iid, "attributes": {
         "reviewNote": "Open the app > Settings (gear) > Vibe PLUS. One non-consumable lifetime purchase (19,000 VND). Restore Purchases is on the same screen."}}})
    old = call("GET", f"/v2/inAppPurchases/{iid}/appStoreReviewScreenshot", ok=(200, 404))
    if old and old.get("data"):
        call("DELETE", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{old['data']['id']}", ok=(204, 200, 404))
    A.SHOT = IAP_SHOT
    A.upload_shot("inAppPurchaseAppStoreReviewScreenshots", "inAppPurchaseV2", iid)
    time.sleep(5)
    st = iap_state()
    print("  lifetime sau:", st)
    if SUBMIT and st in ("READY_TO_SUBMIT", "DEVELOPER_ACTION_NEEDED", "REJECTED"):
        r = call("POST", "/v1/inAppPurchaseSubmissions", {"data": {"type": "inAppPurchaseSubmissions",
                 "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iid}}}}}, ok=(200, 201, 409))
        print("  gửi duyệt IAP", "ok" if r is not None else "LỖI")
        print("  lifetime cuối:", iap_state())
    elif SUBMIT and st not in ("WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED"):
        sys.exit(f"IAP chưa sẵn sàng để gửi duyệt (state={st}); dừng, chưa nộp app.")

# ---- 8. kiểm tra còn thiếu gì
step("còn thiếu")
miss = []
if not build: miss.append(f"build {VERSION} chưa xử lý xong")
if not PRIVACY: miss.append("Privacy Policy URL (cần trang web công khai)")
if not PHONE: miss.append("số điện thoại liên hệ cho người duyệt")
print("\n".join(" - " + m for m in miss) or "  đủ")

# ---- 9. nộp duyệt
if SUBMIT:
    step("nộp duyệt")
    if miss: sys.exit("chưa nộp vì còn thiếu: " + "; ".join(miss))
    subs = all_pages(f"/v1/apps/{APP}/reviewSubmissions?filter[state]=READY_FOR_REVIEW,UNRESOLVED_ISSUES&limit=20")
    for s_ in subs: print("  submission", s_["id"], s_["attributes"]["state"])
    unres = next((x for x in subs if x["attributes"]["state"] == "UNRESOLVED_ISSUES"), None)
    if unres:
        items = all_pages(f"/v1/reviewSubmissions/{unres['id']}/items")
        for it in items:
            call("PATCH", f"/v1/reviewSubmissionItems/{it['id']}", {"data": {"type": "reviewSubmissionItems", "id": it["id"], "attributes": {"resolved": True}}})
        r = call("PATCH", f"/v1/reviewSubmissions/{unres['id']}", {"data": {"type": "reviewSubmissions", "id": unres["id"], "attributes": {"submitted": True}}})
        print("  NỘP LẠI", "THÀNH CÔNG" if r else "LỖI (xem log ở trên)")
        sys.exit(0)
    sub = next((x for x in subs if x["attributes"]["state"] == "READY_FOR_REVIEW"), None)
    if not sub:
        sub = (call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
               "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}}) or {}).get("data")
    if sub:
        it = call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        print("  item", "ok" if it else "LỖI")
        r = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
        print("  NỘP DUYỆT", "THÀNH CÔNG" if r else "LỖI (xem log ở trên)")
