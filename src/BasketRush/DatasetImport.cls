Class BasketRush.DatasetImport
{
ClassMethod Run(directory As %String) As %Status
{
    set tables = "Location,Product,Supplier,Customer,Carrier,BOM,ProductInventory,InventoryThreshold,DemandPlan,PurchaseOrder,SalesOrder,PurchaseOrderLine,SalesOrderLine,SupplyShipment,SalesShipment,SupplyShipmentLine,SalesShipmentLine"
    lock +^BasketRushImport:10
    if '$test quit $system.Status.Error(5001,"Another BasketRush import is running")
    tstart
    try {
        for index=1:1:$length(tables,",") {
            set entity = $piece(tables,",",index)
            do ..LoadTable(entity,directory_"/"_entity_".jsonl")
        }
        tcommit
        set status = 1
    } catch exception {
        trollback 1
        set status = exception.AsStatus()
    }
    lock -^BasketRushImport
    quit status
}

ClassMethod LoadTable(entity As %String, path As %String) [ Language = python, Private ]
{
    import iris
    import json

    table = "SC_Data." + entity
    with open(path, encoding="utf-8") as source:
        columns = json.loads(next(source))
        insert_columns = ", ".join(columns)
        statements = {}
        existing = {row[0] for row in iris.sql.exec(f"SELECT uid FROM {table}")}
        inserted = updated = 0
        for line_number, line in enumerate(source, 2):
            values = json.loads(line)
            try:
                is_update = values[0] in existing
                fields = values[1:] if is_update else values
                nulls = tuple(value is None for value in fields)
                key = (is_update, nulls)
                if key not in statements:
                    markers = ["NULL" if missing else "?" for missing in nulls]
                    if is_update:
                        assignments = ", ".join(
                            f"{column} = {marker}" for column, marker in zip(columns[1:], markers)
                        )
                        sql = f"UPDATE {table} SET {assignments} WHERE uid = ?"
                    else:
                        sql = f"INSERT INTO {table} ({insert_columns}) VALUES ({', '.join(markers)})"
                    statements[key] = iris.sql.prepare(sql)
                args = [value for value in fields if value is not None]
                if is_update:
                    statements[key].execute(*args, values[0])
                    updated += 1
                else:
                    statements[key].execute(*args)
                    inserted += 1
            except Exception as error:
                raise RuntimeError(f"{entity} row {line_number}, source ID {values[0]}: {error}") from error
        print(f"{entity}: inserted {inserted}, updated {updated}")
}
}
