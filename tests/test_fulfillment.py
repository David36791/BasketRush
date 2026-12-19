"""Exercise the embedded allocation implementation with a small SCO query fixture."""
import json
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

SOURCE = Path(__file__).resolve().parents[1] / "src/BasketRush/Fulfillment.cls"


class AllocationTest(unittest.TestCase):
    def test_unbuildable_order_keeps_parts_free_and_later_orders_share_stock(self):
        source = SOURCE.read_text().split("\n{\n", 2)[2].split("\n}\n", 1)[0]
        scope = {}
        exec("def read(location, asOf, cutoff):\n" + source, scope)
        read = scope["read"]
        orders = [
            ("A", "Shop A", "2026-12-12", None, "A-10", "P1", 1, "Each"),
            ("B", "Shop B", "2026-12-13", None, "B-10", "P2", 9, "Each"),
            ("C", "Shop C", "2026-12-14", None, "C-10", "P2", 6, "Each"),
        ]
        queries = [
            [("P1", "Gift A"), ("P2", "Gift B"), ("PART", "Cookie")],
            [("first", "PART", 8, "Each", "2027-01-02"),
             ("second", "PART", 2, "Each", "2027-02-01")],
            [("P1", "PART", 1, "Each", None), ("P1", "MISSING", 1, "Each", None),
             ("P2", "PART", 1, "EACH", None)],
            [("PO-10", "S1", "PO", "PART", "SUP", 4, None, "2026-12-10", "Each"),
             ("PO-10", "S2", "PO", "PART", "SUP", 6, "2026-12-15", None, "Each")],
            [("PO-10", "PO", "PART", "SUP", 10, "Each", "2026-12-18")],
            [("B-10", 2, None)],
            orders,
        ]
        sql = Mock(side_effect=queries)
        with patch.dict(sys.modules, {"iris": SimpleNamespace(sql=SimpleNamespace(exec=sql))}):
            result = {row["id"]: row["lines"][0] for row in json.loads(read(
                "LOC-WARE-001", "2026-12-11", "2027-01-02 00:00:00",
            ))}
        self.assertEqual(result["A"]["ready"], 0)
        self.assertEqual(result["B"]["ready"], 7)
        self.assertEqual(result["C"]["ready"], 3)
        self.assertEqual(result["C"]["components"][0]["short"], 3)
        self.assertEqual([lot["quantity"] for lot in result["C"]["components"][0]["lots"]], [1, 2])
        self.assertEqual(result["C"]["components"][0]["replenishment"], [{
            "date": "2026-12-15", "quantity": 6, "status": "in_transit",
            "purchaseOrder": "PO", "supplier": "SUP", "shipment": "S2",
        }])


if __name__ == "__main__":
    unittest.main(verbosity=2)
