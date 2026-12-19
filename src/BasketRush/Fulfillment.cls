Class BasketRush.Fulfillment
{
ClassMethod Read(location As %String, asOf As %String, cutoff As %String) As %String [ Language = python ]
{
    from collections import defaultdict
    from decimal import Decimal
    import iris
    import json

    def query(sql, *args):
        try:
            return list(iris.sql.exec(sql, *args))
        except Exception as error:
            raise RuntimeError(f"Fulfillment query failed: {error}") from error

    def day(value):
        return str(value)[:10] if value else None

    zero = Decimal(0)
    def number(value):
        return Decimal(str(value)) if value is not None else zero

    def numeric(value):
        return int(value) if value == value.to_integral_value() else float(value)

    def unit(value):
        return "each" if str(value).lower() in ("each", "each.") else str(value).lower()

    names = dict(query("SELECT uid, name FROM SC_Data.Product"))
    lots = defaultdict(list)
    for uid, product, quantity, uom, expiration in query(
        "SELECT uid, productId, quantity, quantityUom, expirationDate FROM SC_Data.ProductInventory "
        "WHERE siteLocationId = ? AND quantity > 0 AND expirationDate >= ? ORDER BY expirationDate, uid",
        location, cutoff,
    ):
        lots[(product, unit(uom))].append([uid, number(quantity), day(expiration)])

    recipes = defaultdict(lambda: defaultdict(Decimal))
    unsupported = set()
    for product, part, quantity, uom, parent in query(
        "SELECT productId, itemId, quantity, unitOfMeasure, parentItemId "
        "FROM SC_Data.BOM WHERE COALESCE(isAlternate, 0) = 0"
    ):
        if parent or unit(uom) != "each" or number(quantity) <= 0:
            unsupported.add(product)
            continue
        recipes[product][(part, unit(uom))] += number(quantity)

    receipts = defaultdict(Decimal)
    transit_by_line = defaultdict(Decimal)
    incoming = defaultdict(list)
    for line_id, shipment, order, product, supplier, quantity, eta, delivered, uom in query(
        "SELECT l.purchaseOrderLineId, s.uid, l.purchaseOrderId, l.productId, p.supplierId, "
        "l.quantityShipped, s.estimatedTimeOfArrival, s.deliveredDateTime, l.unitOfMeasure "
        "FROM SC_Data.SupplyShipmentLine l JOIN SC_Data.SupplyShipment s ON s.uid = l.supplyShipmentId "
        "JOIN SC_Data.PurchaseOrder p ON p.uid = l.purchaseOrderId "
        "WHERE s.destinationLocationId = ? AND s.status IN ('Shipped','Delivered') AND l.quantityShipped > 0",
        location,
    ):
        qty = number(quantity)
        if delivered and day(delivered) <= asOf:
            receipts[line_id] += qty
        else:
            transit_by_line[line_id] += qty
            incoming[(product, unit(uom))].append((day(eta), qty, "in_transit", order, supplier, shipment))

    for line_id, order, product, supplier, quantity, uom, date in query(
        "SELECT l.uid, p.uid, l.productId, p.supplierId, l.quantity, l.unitOfMeasure, p.requestedDeliveryDate "
        "FROM SC_Data.PurchaseOrderLine l JOIN SC_Data.PurchaseOrder p ON p.uid = l.purchaseOrderId "
        "WHERE p.shipToLocationId = ? AND p.orderStatus IN ('Open','PartialShip') AND l.status = 'Active'",
        location,
    ):
        remaining = number(quantity) - transit_by_line[line_id] - receipts[line_id]
        if remaining > 0:
            incoming[(product, unit(uom))].append((day(date), remaining, "planned", order, supplier, None))
    for shipments in incoming.values():
        shipments.sort(key=lambda row: (row[0] is None, row[0] or "", row[3], row[5] or ""))

    dispatched = defaultdict(Decimal)
    delivered_quantity = defaultdict(Decimal)
    for line, quantity, delivered in query(
        "SELECT l.salesOrderLineId, l.quantityShipped, s.deliveredDateTime "
        "FROM SC_Data.SalesShipmentLine l JOIN SC_Data.SalesShipment s ON s.uid = l.salesShipmentId "
        "WHERE s.originLocationId = ? AND s.status IN ('Shipped','Delivered') AND s.actualShipDate < ?",
        location, asOf + " 23:59:59.999",
    ):
        dispatched[line] += number(quantity)
        if delivered and day(delivered) <= asOf:
            delivered_quantity[line] += number(quantity)

    orders = {}
    for order, customer, requested, committed, line, product, quantity, uom in query(
        "SELECT o.uid, c.name, o.requestedDeliveryDate, o.committedDeliveryDate, "
        "l.uid, l.productId, l.quantity, l.unitOfMeasure FROM SC_Data.SalesOrder o "
        "JOIN SC_Data.SalesOrderLine l ON l.salesOrderId = o.uid "
        "LEFT JOIN SC_Data.Customer c ON c.uid = o.customerId "
        "WHERE o.orderStatus IN ('Open','PartialShip','FullShip') AND l.status = 'Active' "
        "ORDER BY o.requestedDeliveryDate, o.uid, CAST(l.lineNumber AS INTEGER), l.uid"
    ):
        remaining = max(number(quantity) - dispatched[line], zero)
        undelivered = max(number(quantity) - delivered_quantity[line], zero)
        if not undelivered:
            continue
        entry = orders.setdefault(order, {
            "id": order, "customer": customer, "requested": day(requested),
            "committed": day(committed), "lines": [], "waitingToShip": 0,
            "hasShortage": False, "needsReview": False,
        })
        row = {"id": line, "product": product, "name": names.get(product, product),
               "remaining": numeric(remaining), "ready": 0, "components": []}
        entry["lines"].append(row)
        if not remaining:
            continue
        entry["waitingToShip"] += numeric(remaining)
        recipe = recipes.get(product)
        if product in unsupported or not recipe or unit(uom) != "each":
            entry["needsReview"] = True
            row["dataIssue"] = "Missing or unsupported bill of materials or unit"
            continue
        available = {key: sum((lot[1] for lot in lots[key]), zero) for key in recipe}
        ready = min(remaining, *(available[key] // recipe[key] for key in recipe))
        row["ready"] = numeric(ready)
        entry["hasShortage"] |= ready < remaining
        for key, per_basket in sorted(recipe.items()):
            needed, to_allocate = remaining * per_basket, ready * per_basket
            short = max(needed - available[key], zero)
            allocated = []
            for lot in lots[key]:
                take = min(to_allocate, lot[1])
                if take > 0:
                    lot[1] -= take
                    to_allocate -= take
                    allocated.append({"id": lot[0], "quantity": numeric(take), "expires": lot[2]})
                if to_allocate == 0:
                    break
            covered = zero
            coverage_date = None
            replenishment = []
            if short:
                for eta, qty, status, purchase, supplier, shipment in incoming[key]:
                    replenishment.append({"date": eta, "quantity": numeric(qty), "status": status,
                                          "purchaseOrder": purchase, "supplier": supplier, "shipment": shipment})
                    if eta and eta >= asOf:
                        covered += qty
                    if covered >= short:
                        coverage_date = eta
                        break
            component, component_uom = key
            row["components"].append({
                "id": component, "name": names.get(component, component), "uom": component_uom,
                "needed": numeric(needed), "available": numeric(available[key]), "short": numeric(short),
                "lots": allocated, "replenishment": replenishment, "coverageDate": coverage_date,
            })

    def priority(order):
        if order["waitingToShip"] and order["requested"] and order["requested"] < asOf:
            return ("overdue", 0)
        if order["hasShortage"]:
            return ("shortage", 1)
        if order["needsReview"]:
            return ("review", 2)
        if order["waitingToShip"]:
            return ("ready", 3)
        return ("in_transit", 4)

    ordered = sorted(orders.values(), key=lambda order: (priority(order)[1], order["requested"] or "9999-12-31", order["id"]))
    for order in ordered:
        order["status"] = priority(order)[0]
    return json.dumps(ordered, separators=(",", ":"))
}
}
