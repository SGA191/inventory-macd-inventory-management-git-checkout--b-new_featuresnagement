"""
Tests for the restocking endpoints: recommendations for a budget, order submission and
the list of submitted orders.

Expected values come from server/data/restock_catalog.json joined to demand_forecasts.json:
shortage = forecasted demand - stock on hand, and only increasing / stable items qualify.
In priority order: GSK-203 (180), WDG-001 (175), FLT-405 (100), VLV-506 (21), SNR-420 (12),
CTL-330 (6), BRG-102 (4). Covering every shortage costs 12,291.25, so the slider maximum is 13,000.
"""
from datetime import datetime

import pytest

# Same list object that main.py appends submitted orders to
from mock_data import restock_orders

BASE = "/api/restocking"
FULL_COST = 12291.25
ELIGIBLE_SKUS = {"GSK-203", "WDG-001", "FLT-405", "VLV-506", "SNR-420", "CTL-330", "BRG-102"}
TREND_RANK = {"increasing": 0, "stable": 1}


@pytest.fixture(autouse=True)
def clean_restock_orders():
    """Submitted orders live in memory, so isolate every test from the others."""
    restock_orders.clear()
    yield
    restock_orders.clear()


def order_payload(items, budget=5000):
    return {"budget": budget, "items": [{"sku": sku, "quantity": qty} for sku, qty in items]}


class TestRecommendations:
    def test_zero_budget_recommends_nothing(self, client):
        data = client.get(f"{BASE}/recommendations", params={"budget": 0}).json()
        assert data["items"] == []
        assert data["spent"] == 0
        assert data["remaining"] == 0
        assert data["lead_time_days"] == 0

    def test_budget_defaults_to_zero(self, client):
        data = client.get(f"{BASE}/recommendations").json()
        assert data["items"] == []

    @pytest.mark.parametrize("budget", [100, 500, 1000, 2500, 5000, 12291.25, 50000])
    def test_spend_never_exceeds_budget(self, client, budget):
        data = client.get(f"{BASE}/recommendations", params={"budget": budget}).json()
        assert data["spent"] <= budget
        assert data["spent"] + data["remaining"] == pytest.approx(budget)
        assert sum(i["line_total"] for i in data["items"]) == pytest.approx(data["spent"])
        for item in data["items"]:
            assert 0 < item["recommended_quantity"] <= item["shortage"]
            assert item["line_total"] == pytest.approx(item["recommended_quantity"] * item["unit_cost"])

    def test_ranked_by_trend_then_shortage(self, client):
        items = client.get(f"{BASE}/recommendations", params={"budget": 50000}).json()["items"]
        keys = [(TREND_RANK[i["trend"]], -i["shortage"]) for i in items]
        assert keys == sorted(keys)

    def test_only_items_with_a_shortage_and_no_decline_are_recommended(self, client):
        skus = {i["sku"] for i in client.get(f"{BASE}/recommendations", params={"budget": 50000}).json()["items"]}
        assert skus == ELIGIBLE_SKUS
        assert "MTR-304" not in skus  # decreasing trend
        assert "PSU-501" not in skus  # stock already covers the forecast

    def test_boundary_item_is_partially_funded(self, client):
        # 5000: GSK-203 in full (2295.00), then WDG-001 gets the 2705.00 left = 108 of its 175 units
        items = client.get(f"{BASE}/recommendations", params={"budget": 5000}).json()["items"]
        assert [i["sku"] for i in items] == ["GSK-203", "WDG-001"]
        assert items[0]["fully_funded"] is True
        assert items[1]["fully_funded"] is False
        assert items[1]["recommended_quantity"] == 108

    def test_slider_maximum_covers_every_shortage(self, client):
        data = client.get(f"{BASE}/recommendations", params={"budget": 0}).json()
        assert data["max_budget"] == 13000
        assert data["max_budget"] % 1000 == 0
        assert data["max_budget"] >= FULL_COST

        full = client.get(f"{BASE}/recommendations", params={"budget": data["max_budget"]}).json()
        assert {i["sku"] for i in full["items"]} == ELIGIBLE_SKUS
        assert all(i["fully_funded"] for i in full["items"])
        assert full["spent"] == pytest.approx(FULL_COST)

    def test_lead_time_is_the_slowest_item(self, client):
        data = client.get(f"{BASE}/recommendations", params={"budget": 50000}).json()
        assert data["lead_time_days"] == max(i["lead_time_days"] for i in data["items"]) == 12

    def test_negative_budget_is_rejected(self, client):
        assert client.get(f"{BASE}/recommendations", params={"budget": -1}).status_code == 422


class TestSubmitOrder:
    def test_valid_order_is_created(self, client):
        response = client.post(f"{BASE}/orders", json=order_payload([("WDG-001", 100), ("FLT-405", 50)]))
        assert response.status_code == 201
        order = response.json()
        assert order["status"] == "Submitted"
        assert order["order_number"].startswith("RST-")
        assert order["total_cost"] == pytest.approx(100 * 24.99 + 50 * 8.25)
        assert order["lead_time_days"] == 7  # WDG-001 (7 days) is slower than FLT-405 (4 days)
        created = datetime.fromisoformat(order["created_at"])
        expected = datetime.fromisoformat(order["expected_delivery"])
        assert (expected - created).days == 7
        assert [i["sku"] for i in order["items"]] == ["WDG-001", "FLT-405"]

    def test_server_ignores_client_supplied_prices(self, client):
        payload = {"budget": 5000, "items": [{"sku": "FLT-405", "quantity": 10, "unit_cost": 0.01}]}
        order = client.post(f"{BASE}/orders", json=payload).json()
        assert order["total_cost"] == pytest.approx(82.5)
        assert order["items"][0]["unit_cost"] == 8.25

    @pytest.mark.parametrize("budget,items", [
        (100, [("WDG-001", 100)]),                       # total 2499 is over budget
        (5000, [("NOPE-1", 1)]),                         # unknown SKU
        (99999, [("MTR-304", 1)]),                       # decreasing trend: not eligible
        (99999, [("PSU-501", 1)]),                       # no shortage: not eligible
        (99999, [("WDG-001", 176)]),                     # more than the 175-unit shortage
        (5000, [("FLT-405", 1), ("FLT-405", 1)]),        # duplicate SKU
    ])
    def test_invalid_orders_are_rejected(self, client, budget, items):
        response = client.post(f"{BASE}/orders", json=order_payload(items, budget))
        assert response.status_code == 400
        assert "detail" in response.json()

    @pytest.mark.parametrize("payload", [
        {"budget": 5000, "items": [{"sku": "FLT-405", "quantity": 0}]},
        {"budget": 5000, "items": []},
        {"budget": -1, "items": [{"sku": "FLT-405", "quantity": 1}]},
        {"budget": 5000},
    ])
    def test_malformed_orders_fail_validation(self, client, payload):
        assert client.post(f"{BASE}/orders", json=payload).status_code == 422

    def test_rejected_orders_are_not_stored(self, client):
        client.post(f"{BASE}/orders", json=order_payload([("NOPE-1", 1)]))
        assert client.get(f"{BASE}/orders").json() == []


class TestSubmittedOrders:
    def test_empty_when_nothing_submitted(self, client):
        response = client.get(f"{BASE}/orders")
        assert response.status_code == 200
        assert response.json() == []

    def test_submitted_orders_are_listed_newest_first(self, client):
        client.post(f"{BASE}/orders", json=order_payload([("FLT-405", 10)]))
        client.post(f"{BASE}/orders", json=order_payload([("WDG-001", 10)]))
        orders = client.get(f"{BASE}/orders").json()
        assert len(orders) == 2
        assert orders[0]["order_number"].endswith("-0002")
        assert orders[1]["order_number"].endswith("-0001")
        assert orders[0]["items"][0]["sku"] == "WDG-001"
