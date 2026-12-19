Class BasketRush.Inventory
{
Parameter DEFAULTDATE = "2026-12-11";

ClassMethod DateNumber(value As %String) As %Integer
{
    if value'?4N1"-"2N1"-"2N quit -1
    set day=$zdateh(value,3,,,,,,,-1)
    quit day
}

ClassMethod Exists(product As %String, location As %String) As %Boolean
{
    set query="SELECT TOP 1 1 FROM SC_Data.Product p CROSS JOIN SC_Data.Location l WHERE p.uid = ? AND l.uid = ?"
    set rows=##class(%SQL.Statement).%ExecDirect(,query,product,location)
    if rows.%SQLCODE<0 throw ##class(%Exception.SQL).CreateFromSQLCODE(rows.%SQLCODE,rows.%Message)
    quit rows.%Next()
}

ClassMethod Lots(product As %String, location As %String, cutoff As %String) As %SQL.StatementResult
{
    set query="SELECT uid, quantity, quantityUom, expirationDate FROM SC_Data.ProductInventory WHERE productId = ? AND siteLocationId = ? AND quantity > 0 AND expirationDate >= ? ORDER BY expirationDate, uid"
    set rows=##class(%SQL.Statement).%ExecDirect(,query,product,location,cutoff)
    if rows.%SQLCODE<0 throw ##class(%Exception.SQL).CreateFromSQLCODE(rows.%SQLCODE,rows.%Message)
    quit rows
}

ClassMethod Expiring(location As %String, fromDate As %String, untilDate As %String) As %SQL.StatementResult
{
    set query="SELECT i.uid, i.productId, p.name, i.quantity, i.quantityUom, i.expirationDate FROM SC_Data.ProductInventory i LEFT JOIN SC_Data.Product p ON p.uid = i.productId WHERE i.siteLocationId = ? AND i.expirationDate >= ? AND i.expirationDate < ? ORDER BY i.expirationDate, i.uid"
    set rows=##class(%SQL.Statement).%ExecDirect(,query,location,fromDate,untilDate)
    if rows.%SQLCODE<0 throw ##class(%Exception.SQL).CreateFromSQLCODE(rows.%SQLCODE,rows.%Message)
    quit rows
}
}
