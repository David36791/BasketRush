"""Live acceptance tests against a BasketRush instance with the contest CSVs."""
import json
import os
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import urlopen
import unittest

BASE = os.environ.get("BASKETRUSH_TEST_URL", "http://127.0.0.1:52773/api/v1")


def request(route, **parameters):
    url = f"{BASE}/{route}"
    if parameters:
        url += "?" + urlencode(parameters)
    try:
        with urlopen(url, timeout=20) as response:
            return response.status, json.load(response)
    except HTTPError as error:
        with error:
            return error.code, error.read()


class BasketRushTest(unittest.TestCase):
    def test_inventory_route(self):
        route = "inventory/next-expiring-lot"
        code, result = request(route, productId="PART001")
        self.assertEqual(code, 200)
        self.assertEqual(result["cutoffDate"], "2027-01-01")
        self.assertEqual(result["lot"], {
            "id": "179458b8-4e8d-4c9a-9d5d-e45fe68c8012",
            "quantity": 10, "uom": "Each", "expirationDate": "2028-01-14 14:42:00",
        })
        self.assertEqual(request(route, productId="PART001", asOf="2026-02-30")[0], 400)
        self.assertEqual(request(route)[0], 400)
        self.assertEqual(request(route, productId="unknown")[0], 404)
        self.assertEqual(request(route, productId="PROD001")[1]["lot"], None)
        code, adjusted = request(route, productId="PART001", asOf="2027-12-24")
        self.assertEqual(code, 200)
        self.assertEqual(adjusted["cutoffDate"], "2028-01-14")
        self.assertNotEqual(adjusted["lot"]["id"], result["lot"]["id"])

    def test_queue_and_trace(self):
        code, queue = request("orders")
        self.assertEqual(code, 200)
        self.assertEqual(queue["asOf"], "2026-12-11")
        self.assertEqual(queue["orders"][0]["status"], "overdue")
        flagged = next(row for row in queue["orders"] if row["status"] == "shortage")
        code, order = request("orders", id=flagged["id"])
        self.assertEqual(code, 200)
        self.assertEqual(order["id"], flagged["id"])
        components = [part for line in order["lines"] for part in line["components"]]
        self.assertTrue(any(part["short"] > 0 for part in components))
        self.assertTrue(any(inbound["purchaseOrder"] and inbound["supplier"]
                            for part in components for inbound in part["replenishment"]))
        self.assertTrue(all(lot["expires"] > "2027-01-01"
                            for part in components for lot in part["lots"]))
        self.assertEqual(request("orders", id="unknown")[0], 404)

    def test_supplier_reconciliation(self):
        code, result = request("suppliers")
        self.assertEqual(code, 200)
        self.assertEqual(len(result["rows"]), 6)
        self.assertEqual(tuple(sum(r[k] for r in result["rows"])
                               for k in ("onTime", "delivered", "inTransit")), (1381, 1667, 110))
        code, details = request("suppliers", id="SUP-0001")
        self.assertEqual(code, 200)
        self.assertEqual(len({r["shipment"] for r in details["rows"]}), 17)
        self.assertTrue(all(r["arrived"][:10] > r["due"][:10] for r in details["rows"]))

    def test_supplier_call_list(self):
        suppliers = request("suppliers")[1]["rows"]
        metrics = request("metrics")[1]
        self.assertEqual(sum(row["pastDue"] for row in suppliers), 23)
        for row in suppliers:
            self.assertEqual(metrics["Rate" + row["id"]], round(100 * row["onTime"] / row["delivered"], 1))
            pending = request("suppliers", id=row["id"], view="pastDue")[1]["rows"]
            self.assertEqual(len({line["shipment"] for line in pending}), row["pastDue"])
            self.assertTrue(all(not line["arrived"] and line["due"][:10] < "2026-12-11"
                                and line["purchaseOrder"] for line in pending))
        cocoa = next(row for row in suppliers if row["id"] == "SUP-0003")
        self.assertEqual((cocoa["targetPct"], cocoa["pastDue"]), (92, 7))

    def test_dashboard_metrics(self):
        code, metrics = request("metrics")
        self.assertEqual(code, 200)
        self.assertEqual({key: metrics[key] for key in (
            "Overdue", "Expiring", "Expired", "BatchCount", "OnTime", "Delivered",
        )}, {
            "Overdue": 2, "Expiring": 54, "Expired": 8, "BatchCount": 120,
            "OnTime": 1381, "Delivered": 1667,
        })
        _, queue = request("orders")
        self.assertEqual(metrics["Shortage"], sum(x["hasShortage"] for x in queue["orders"]))
        with urlopen(f"{BASE}/dashboard", timeout=10) as response:
            self.assertIn(b"Warehouse briefing", response.read())

    def test_expiring_lot_drilldown_matches_dashboard_count(self):
        code, detail = request("inventory/expiring")
        self.assertEqual(code, 200)
        self.assertEqual(detail["asOf"], "2026-12-11")
        self.assertEqual(detail["cutoffDate"], "2027-01-01")
        _, metrics = request("metrics")
        self.assertEqual(len(detail["lots"]), metrics["Expiring"])
        expires = [lot["expirationDate"] for lot in detail["lots"]]
        self.assertEqual(expires, sorted(expires))
        self.assertTrue(all(detail["asOf"] < date[:10] <= detail["cutoffDate"] for date in expires))


if __name__ == "__main__":
    unittest.main(verbosity=2)
