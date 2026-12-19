Class BasketRush.SupplierTarget Extends %Persistent
{
Property SupplierId As %String [ Required ];
Property TargetPct As %Integer(MINVAL = 0, MAXVAL = 100) [ Required ];
Index BySupplier On SupplierId [ Unique ];

ClassMethod ReadTargets() As %String [ Language = python ]
{
    import json
    with open("/opt/basketrush/supplier-targets.json", encoding="utf-8") as source:
        targets = json.load(source)
    for row in targets:
        if not row["supplier"] or type(row["targetPct"]) is not int or not 0 <= row["targetPct"] <= 100:
            raise ValueError("Invalid supplier service target")
    return json.dumps(targets)
}
}
