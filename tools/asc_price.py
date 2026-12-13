"""Xem / đặt giá bán app (bán một lần). APPLY=1 mới đặt giá; mặc định chỉ liệt kê."""
import os, sys
sys.path.insert(0, os.path.dirname(__file__))
from asc_api import call, all_pages, APP_ID

TARGET = float(os.environ.get("TARGET_VND", "19000"))
TERR = os.environ.get("BASE_TERR", "VNM")

cur = call("GET", f"/v1/apps/{APP_ID}/appPriceSchedule?include=baseTerritory,manualPrices")
if cur:
    print("CURRENT base:", cur.get("data", {}).get("relationships", {}).get("baseTerritory", {}).get("data"))
pts = all_pages(f"/v1/apps/{APP_ID}/appPricePoints?filter[territory]={TERR}&limit=200")
pts = [p for p in pts if p["attributes"].get("customerPrice") is not None]
pts.sort(key=lambda p: float(p["attributes"]["customerPrice"]))
print("POINTS", [(p["id"][:12], p["attributes"]["customerPrice"]) for p in pts if float(p["attributes"]["customerPrice"]) <= 120000][:15])
best = min((p for p in pts if float(p["attributes"]["customerPrice"]) > 0), key=lambda p: abs(float(p["attributes"]["customerPrice"]) - TARGET))
print("CHOSEN", best["id"], best["attributes"]["customerPrice"])
if os.environ.get("APPLY") == "1":
    body = {"data": {"type": "appPriceSchedules", "relationships": {
        "app": {"data": {"type": "apps", "id": APP_ID}},
        "baseTerritory": {"data": {"type": "territories", "id": TERR}},
        "manualPrices": {"data": [{"type": "appPrices", "id": "${p1}"}]}}},
        "included": [{"type": "appPrices", "id": "${p1}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": best["id"]}}}}]}
    print("APPLY ->", call("POST", "/v1/appPriceSchedules", body) is not None)
