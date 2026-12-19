#!/usr/bin/env python3
"""Validate the contest CSV files and stage the native SCO import."""
import argparse
import csv
from datetime import datetime
from decimal import Decimal, InvalidOperation
import json
from pathlib import Path
import subprocess
import tempfile
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DATA = ROOT / "dataset"

# Plain fields keep their source name. Source:target maps renamed fields.
# Prefixes @, # and ! parse timestamps, numbers and flags.
ORDER = "ID:uid Status:orderStatus @PlacedDate:orderPlacedDate ShipTo:shipToLocationId #OrderValue ValueCurrency:orderCurrency @RequestShipDate:requestedShipDate @RequestedDeliveryDate"
LINES = "ID:uid lineNumber ProductId #Quantity UoM:unitOfMeasure Status #Value Currency:valueCurrency"
SHIP = "ID:uid Status CarrierID OriginId:originLocationId DestinationId:destinationLocationId @ShipDate:actualShipDate @ETA:estimatedTimeOfArrival @DeliveryDate:deliveredDateTime @RequestedDeliveryDate:requestedTimeOfArrival @CommittedDeliveryDate:committedTimeOfArrival TransportMode LatestCoordinate"
SHIP_LINES = "ID:uid lineNumber ProductId #Quantity:quantityShipped UoM:unitOfMeasure"
TABLES = [
    ("locations", "Location", "ID:uid Name Type Status Street City State:stateProvince Country Zip:postalCode Coordinates"),
    ("products", "Product", "ID:uid Name Type Brand:productBrand Category:productCategory Family:productFamily"),
    ("suppliers", "Supplier", "ID:uid Name Type Status PrimaryLocation:primaryLocationId"),
    ("customers", "Customer", "ID:uid Name Type Status PrimaryLocation:primaryLocationId"),
    ("carriers", "Carrier", "ID:uid Name Type Status"),
    ("BOM", "BOM", "bomid:uid ProductId ItemId Parent_Item_Id:parentItemId #Quantity Unit_of_Measure:unitOfMeasure !Is_Alternate:isAlternate SubstituteFor"),
    ("productInventory", "ProductInventory", "id:uid LocationId:siteLocationId ProductId #Quantity UoM:quantityUom @ExpirationDate"),
    ("inventoryThresholds", "InventoryThreshold", "id:uid LocationId:siteLocationId ProductId #UpperThreshold:quantityUpperThreshold #LowerThreshold:quantityLowerThreshold"),
    ("demandPlan", "DemandPlan", "ID:uid Product:productId Location:locationId @StartDate #PeriodLength:timeFrameDays #Quantity QuantityUOM"),
    ("purchaseOrders", "PurchaseOrder", ORDER + " SupplierId"),
    ("salesOrders", "SalesOrder", ORDER + " CustomerId @CommittedShipDate @CommittedDeliveryDate"),
    ("purchaseOrderLines", "PurchaseOrderLine", LINES + " OrderId:purchaseOrderId"),
    ("salesOrderLines", "SalesOrderLine", LINES + " OrderId:salesOrderId"),
    ("supplyShipments", "SupplyShipment", SHIP + " SupplierId"),
    ("salesShipments", "SalesShipment", SHIP + " CustomerId"),
    ("supplyShipmentLines", "SupplyShipmentLine", SHIP_LINES + " ShipmentId:supplyShipmentId OrderId:purchaseOrderId OrderLineId:purchaseOrderLineId OrderLineNumber:purchaseOrderLineNumber"),
    ("salesShipmentLines", "SalesShipmentLine", SHIP_LINES + " ShipmentId:salesShipmentId OrderId:salesOrderId OrderLineId:salesOrderLineId OrderLineNumber:salesOrderLineNumber"),
]

REFERENCES = {
    "productid": "Product", "itemid": "Product", "parentitemid": "Product",
    "substitutefor": "Product", "supplierid": "Supplier", "customerid": "Customer",
    "carrierid": "Carrier", "primarylocationid": "Location", "sitelocationid": "Location",
    "locationid": "Location", "shiptolocationid": "Location",
    "originlocationid": "Location", "destinationlocationid": "Location",
    "purchaseorderid": "PurchaseOrder", "salesorderid": "SalesOrder",
    "purchaseorderlineid": "PurchaseOrderLine", "salesorderlineid": "SalesOrderLine",
    "supplyshipmentid": "SupplyShipment", "salesshipmentid": "SalesShipment",
}
OPTIONAL_REFERENCES = {"parentitemid", "substitutefor"}


def parse_value(kind, value):
    if not value:
        return None
    if kind == "@":
        return datetime.fromisoformat(value).isoformat(sep=" ", timespec="seconds")
    if kind == "#":
        number = Decimal(value)
        if not number.is_finite():
            raise ValueError("expected a finite number")
        return format(number, "f")
    if kind == "!":
        return {"YES": "1", "NO": "0"}[value.upper()]
    return value


def load_dataset(directory):
    dataset = []
    identifiers = {}
    for filename, entity, mapping in TABLES:
        path = directory / (filename + ".csv")
        columns = []
        for spec in mapping.split():
            kind = spec[0] if spec[0] in "@#!" else ""
            source, _, target = spec.removeprefix(kind).partition(":")
            columns.append((source.replace("_", " "), target or source, kind))
        rows = {}
        with path.open(newline="", encoding="utf-8-sig") as stream:
            reader = csv.DictReader(stream, strict=True)
            missing = {source for source, _, _ in columns} - set(reader.fieldnames or [])
            if missing:
                raise ValueError(f"{path.name}: missing columns {', '.join(sorted(missing))}")
            for line, row in enumerate(reader, 2):
                try:
                    if None in row or None in row.values():
                        raise ValueError("column count does not match the header")
                    values = [parse_value(kind, row[source].strip()) for source, _, kind in columns]
                    uid = values[0]
                    if not uid or uid in rows:
                        raise ValueError(f"empty or duplicate source ID {uid!r}")
                    for (_, target, _), value in zip(columns, values):
                        field = target.lower()
                        parent = REFERENCES.get(field)
                        if parent and (value or field not in OPTIONAL_REFERENCES):
                            if value not in identifiers[parent]:
                                raise ValueError(f"{target} {value!r} not found in {parent}")
                    rows[uid] = values
                except (InvalidOperation, KeyError, ValueError) as error:
                    raise ValueError(f"{path.name}:{line}: {error}") from error
        identifiers[entity] = rows
        dataset.append((entity, [target for _, target, _ in columns], list(rows.values())))
    return dataset


def run_import(dataset):
    remote = "/tmp/basketrush-" + uuid4().hex
    compose = ["docker", "compose"]
    subprocess.run(compose + ["exec", "-T", "sco", "mkdir", remote], cwd=ROOT, check=True)
    try:
        with tempfile.TemporaryDirectory() as working:
            staging = Path(working)
            stage_import(dataset, staging)
            subprocess.run(compose + ["cp", f"{staging}/.", f"sco:{remote}/"], cwd=ROOT, check=True)
            run = (
                f'set sc=##class(BasketRush.DatasetImport).Run("{remote}")\n'
                'if $system.Status.IsOK(sc) { write "BASKETRUSH_IMPORT_OK",! } else { do $system.Status.DisplayError(sc) }\n'
                'halt\n'
            )
            result = subprocess.run(
                compose + ["exec", "-T", "sco", "iris", "session", "IRIS", "-U", "SC"],
                cwd=ROOT, input=run, text=True, capture_output=True, check=True,
            )
            print(result.stdout, end="")
            if not any(line.strip() == "BASKETRUSH_IMPORT_OK" for line in result.stdout.splitlines()):
                raise RuntimeError(result.stderr or "SCO import failed")
    finally:
        subprocess.run(compose + ["exec", "-T", "sco", "rm", "-r", remote], cwd=ROOT)


def stage_import(dataset, staging):
    staging.mkdir(parents=True, exist_ok=True)
    for entity, columns, rows in dataset:
        with (staging / f"{entity}.jsonl").open("w") as output:
            print(json.dumps(columns), file=output)
            for row in rows:
                print(json.dumps(row), file=output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset", type=Path, nargs="?", default=DEFAULT_DATA)
    parser.add_argument("--check", action="store_true", help="validate the CSV files without connecting to SCO")
    parser.add_argument("--stage", type=Path, help="write JSONL files to this directory for the SCO startup script")
    options = parser.parse_args()
    try:
        dataset = load_dataset(options.dataset)
        for entity, _, rows in dataset:
            print(f"{entity}: {len(rows)}", flush=True)
        print(f"{len(dataset)} tables, {sum(len(rows) for _, _, rows in dataset):,} records validated", flush=True)
        if options.stage:
            stage_import(dataset, options.stage)
            print("Contest data staged for automatic SCO initialization.", flush=True)
        elif not options.check:
            run_import(dataset)
    except (OSError, ValueError, RuntimeError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
