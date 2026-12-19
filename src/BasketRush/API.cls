Class BasketRush.API Extends %CSP.REST
{
XData UrlMap
{
<Routes>
    <Route Url="/dashboard" Method="GET" Call="Dashboard"/>
    <Route Url="/dashboard.css" Method="GET" Call="Style"/>
    <Route Url="/dashboard.js" Method="GET" Call="Script"/>
    <Route Url="/metrics" Method="GET" Call="Metrics"/>
    <Route Url="/weather" Method="GET" Call="Weather"/>
    <Route Url="/suppliers" Method="GET" Call="Suppliers"/>
    <Route Url="/orders" Method="GET" Call="Orders"/>
    <Route Url="/inventory/expiring" Method="GET" Call="ExpiringInventory"/>
    <Route Url="/inventory/next-expiring-lot" Method="GET" Call="NextExpiringLot"/>
</Routes>
}

ClassMethod NextExpiringLot() As %Status
{
    set product=%request.Get("productId")
    set location=%request.Get("locationId","LOC-WARE-001")
    set asOf=%request.Get("asOf",##class(BasketRush.Inventory).#DEFAULTDATE)
    set day=##class(BasketRush.Inventory).DateNumber(asOf)
    if (product="")!(location="")!(day<0)!(asOf>"9999-12-10") quit ..Respond(400,{"error":"productId, locationId and a valid ISO asOf date are required"})
    if '##class(BasketRush.Inventory).Exists(product,location) quit ..Respond(404,{"error":"Unknown product or location"})
    set cutoff=$zdate(day+21,3)
    set rows=##class(BasketRush.Inventory).Lots(product,location,$zdate(day+22,3)_" 00:00:00")
    set response={"productId":(product),"locationId":(location),"asOf":(asOf),"cutoffDate":(cutoff),"lot":null}
    if rows.%Next() {
        set uid=rows.%GetData(1), quantity=rows.%GetData(2), uom=rows.%GetData(3), expiry=rows.%GetData(4)
        set response.lot={"id":(uid),"quantity":(quantity+0),"uom":(uom),"expirationDate":(expiry)}
    }
    quit ..Respond(200,response)
}

ClassMethod Orders() As %Status
{
    set asOf=##class(BasketRush.Inventory).#DEFAULTDATE
    set cutoff=$zdate(##class(BasketRush.Inventory).DateNumber(asOf)+22,3)_" 00:00:00"
    set json=##class(BasketRush.Fulfillment).Read("LOC-WARE-001",asOf,cutoff)
    set orders=[].%FromJSON(json)
    set summaries=[]
    set wanted=%request.Get("id"), found=""
    for index=0:1:orders.%Size()-1 {
        set order=orders.%Get(index)
        if wanted=order.id { set found=order quit }
        if wanted="" {
            do order.%Remove("lines")
            do summaries.%Push(order)
        }
    }
    if wanted'="" {
        if found="" quit ..Respond(404,{"error":"Order outside the active queue"})
        quit ..Respond(200,found)
    }
    quit ..Respond(200,{"asOf":(asOf),"orders":(summaries)})
}

ClassMethod Metrics() As %Status
{
    quit ..Respond(200,##class(BasketRush.Analytics).Read())
}

ClassMethod Weather() As %Status
{
    quit ..Respond(200,##class(BasketRush.Weather).Status())
}

ClassMethod ExpiringInventory() As %Status
{
    set asOf=##class(BasketRush.Inventory).#DEFAULTDATE
    set day=##class(BasketRush.Inventory).DateNumber(asOf)
    set cutoff=$zdate(day+21,3)
    set rows=##class(BasketRush.Inventory).Expiring("LOC-WARE-001",$zdate(day+1,3)_" 00:00:00",$zdate(day+22,3)_" 00:00:00")
    set lots=[]
    while rows.%Next() {
        set id=rows.%GetData(1), product=rows.%GetData(2), name=rows.%GetData(3)
        set quantity=+rows.%GetData(4), uom=rows.%GetData(5), expiry=rows.%GetData(6)
        do lots.%Push({"id":(id),"product":(product),"name":(name),"quantity":(quantity),"uom":(uom),"expirationDate":(expiry)})
    }
    quit ..Respond(200,{"asOf":(asOf),"cutoffDate":(cutoff),"lots":(lots)})
}

ClassMethod Suppliers() As %Status
{
    set uid=%request.Get("id")
    set data=[]
    if uid="" {
        set rows=##class(BasketRush.Analytics).SupplierRows()
        while rows.%Next() {
            set id=rows.%GetData(1), name=rows.%GetData(2)
            set onTime=+rows.%GetData(3), total=+rows.%GetData(4), transit=+rows.%GetData(5)
            set item={"id":(id),"name":(name),"onTime":(onTime),"delivered":(total),"inTransit":(transit),"targetPct":null,"pastDue":(+rows.%GetData(7))}
            if rows.%GetData(6)'="" set item.targetPct=+rows.%GetData(6)
            do data.%Push(item)
        }
    } else {
        set rows=##class(BasketRush.Analytics).SupplierDetail(uid,%request.Get("view")="pastDue")
        while rows.%Next() {
            set shipment=rows.%GetData(1), arrived=rows.%GetData(2), due=rows.%GetData(3)
            set order=rows.%GetData(4), product=rows.%GetData(5), name=rows.%GetData(6), quantity=+rows.%GetData(7)
            do data.%Push({"shipment":(shipment),"arrived":(arrived),"due":(due),"purchaseOrder":(order),"product":(product),"name":(name),"quantity":(quantity)})
        }
    }
    quit ..Respond(200,{"rows":(data)})
}

ClassMethod Dashboard() As %Status
{
    quit ..Asset("index.html","text/html; charset=utf-8")
}

ClassMethod Style() As %Status
{
    quit ..Asset("dashboard.css","text/css; charset=utf-8")
}

ClassMethod Script() As %Status
{
    quit ..Asset("dashboard.js","text/javascript; charset=utf-8")
}

ClassMethod Asset(file As %String, mime As %String) As %Status [ Private ]
{
    set stream=##class(%Stream.FileCharacter).%New()
    set status=stream.LinkToFile("/basketrush-web/"_file)
    if $system.Status.IsError(status) quit status
    set %response.ContentType=mime
    while 'stream.AtEnd { write stream.Read(32768) }
    quit 1
}

ClassMethod Respond(code As %Integer, payload As %DynamicObject) As %Status [ Private ]
{
    if code=400 set %response.Status="400 Bad Request"
    if code=404 set %response.Status="404 Not Found"
    set %response.ContentType="application/json"
    do payload.%ToJSON()
    quit 1
}
}
