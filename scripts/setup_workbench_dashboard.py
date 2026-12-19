#!/usr/bin/env python3
"""Add the BasketRush KPI tiles to an existing SCO Workbench dashboard."""

import argparse
import json
from urllib.request import Request, urlopen


TILES = (
    ("Overdue", "Overdue orders"),
    ("Shortage", "Orders with component shortages"),
    ("Expiring", "Lots expiring within 21 days"),
    ("OutdoorHumidity", "Harrisburg outdoor humidity (%)"),
    ("OnTime", "On-time supplier shipments"),
    ("Delivered", "Delivered supplier shipments"),
)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="http://127.0.0.1:3000")
    base = parser.parse_args().url.rstrip("/")
    with urlopen(base + "/config.json", timeout=10) as response:
        token = json.load(response)["apiToken"]

    def api(path, method="GET", body=None):
        request = Request(
            base + "/api/dashboard/" + path,
            data=json.dumps(body).encode() if body is not None else None,
            headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"},
            method=method,
        )
        with urlopen(request, timeout=20) as response:
            return json.load(response)

    config = api("layout")["config"]
    tiles = config["tiles"]
    current_ids = {tile["id"] for tile in tiles}
    available = {kpi["name"] for kpi in api("kpis")["kpis"]}
    missing = {"BasketRush" + key for key, _ in TILES} - available
    if missing:
        parser.exit(1, "KPI definitions missing from Workbench: " + ", ".join(sorted(missing)) + "\n")

    additions = [
        {
            "id": "basketrush-" + key.lower(),
            "kind": "chart",
            "title": title,
            "layout": {"w": 1, "h": 1},
            "selection": {"source": "kpi", "kpi": "BasketRush" + key, "chartType": "solidgauge"},
        }
        for key, title in TILES
        if "basketrush-" + key.lower() not in current_ids
    ]
    if additions:
        api("layout", "PUT", {"config": {**config, "tiles": tiles + additions}})
    print(f"Added {len(additions)} BasketRush dashboard tiles.")


if __name__ == "__main__":
    main()
