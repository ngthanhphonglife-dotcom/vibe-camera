"""Gửi gói mua trong app đầu tiên CÙNG phiên bản app (Apple bắt buộc).
Rút submission đang chờ (nếu có) -> tạo submission mới -> thêm phiên bản -> gửi IAP -> nộp."""
import os, sys, time
sys.path.insert(0, os.path.dirname(__file__))
import asc_iap as A
call, all_pages = A.call, A.all_pages
APP = A.APP_ID
VERSION = open(os.path.join(os.path.dirname(__file__), "..", "VERSION")).read().strip()
PID = "com.ngthanhphonglife.vibe.plus.lifetime"

def subs():
    return all_pages(f"/v1/apps/{APP}/reviewSubmissions?filter[platform]=IOS&limit=20")
def iap():
    return next(x for x in all_pages(f"/v1/apps/{APP}/inAppPurchasesV2?limit=200") if x["attributes"]["productId"] == PID)
def ver():
    return next(v for v in all_pages(f"/v1/apps/{APP}/appStoreVersions?limit=20") if v["attributes"]["versionString"] == VERSION)

print("IAP", iap()["attributes"]["state"], "| VER", ver()["attributes"]["appStoreState"])
for s in subs(): print("SUB", s["id"], s["attributes"]["state"])

# 1. rút submission đang chờ duyệt
for s in subs():
    if s["attributes"]["state"] in ("WAITING_FOR_REVIEW", "UNRESOLVED_ISSUES"):
        r = call("PATCH", f"/v1/reviewSubmissions/{s['id']}", {"data": {"type": "reviewSubmissions", "id": s["id"], "attributes": {"canceled": True}}})
        print("rút", s["id"], "ok" if r else "LỖI")
for _ in range(30):
    st = [s["attributes"]["state"] for s in subs()]
    if not any(x in ("CANCELING", "WAITING_FOR_REVIEW") for x in st): break
    time.sleep(10)
print("sau khi rút:", [s["attributes"]["state"] for s in subs()], "| VER", ver()["attributes"]["appStoreState"])

# 2. submission mới (hoặc dùng cái đang soạn)
draft = next((s for s in subs() if s["attributes"]["state"] == "READY_FOR_REVIEW"), None)
if not draft:
    j = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
             "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})
    if not j: sys.exit("không tạo được submission")
    draft = j["data"]
sid = draft["id"]
print("submission mới", sid)

# 3. thêm phiên bản app vào submission
items = all_pages(f"/v1/reviewSubmissions/{sid}/items")
if not items:
    v = ver()
    r = call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems",
             "relationships": {"reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}},
                               "appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}})
    print("thêm phiên bản", "ok" if r else "LỖI")

# 4. gửi IAP (lúc này có submission đang soạn nên Apple gắn IAP vào cùng đợt)
i = iap()
if i["attributes"]["state"] == "READY_TO_SUBMIT":
    r = call("POST", "/v1/inAppPurchaseSubmissions", {"data": {"type": "inAppPurchaseSubmissions",
             "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": i["id"]}}}}}, ok=(200, 201))
    print("gửi IAP", "ok" if r else "LỖI")
time.sleep(5)
st = iap()["attributes"]["state"]
print("IAP sau khi gửi:", st)
if st not in ("WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED"):
    sys.exit("IAP vẫn chưa vào hàng duyệt -> CHƯA nộp app (submission đang ở dạng nháp)")

# 5. nộp
r = call("PATCH", f"/v1/reviewSubmissions/{sid}", {"data": {"type": "reviewSubmissions", "id": sid, "attributes": {"submitted": True}}})
print("NỘP DUYỆT", "THÀNH CÔNG" if r else "LỖI")
time.sleep(5)
print("IAP", iap()["attributes"]["state"], "| VER", ver()["attributes"]["appStoreState"])
for s in subs()[:3]: print("SUB", s["id"], s["attributes"]["state"])
