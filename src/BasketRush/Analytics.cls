Class BasketRush.Analytics
{
ClassMethod Publish() As %Status
{
    set sc=..Refresh()
    if $system.Status.IsOK(sc) set sc=..InstallKPIs()
    if $system.Status.IsOK(sc) set sc=..InstallDashboard()
    quit sc
}

ClassMethod SupplierRows() As %SQL.StatementResult
{
    set sql="SELECT supplier.uid, supplier.name, SUM(CASE WHEN s.deliveredDateTime IS NOT NULL AND s.requestedTimeOfArrival IS NOT NULL AND CAST(s.deliveredDateTime AS DATE) <= CAST(s.requestedTimeOfArrival AS DATE) THEN 1 ELSE 0 END), SUM(CASE WHEN s.deliveredDateTime IS NOT NULL AND s.requestedTimeOfArrival IS NOT NULL THEN 1 ELSE 0 END), SUM(CASE WHEN s.uid IS NOT NULL AND s.deliveredDateTime IS NULL THEN 1 ELSE 0 END), MAX(t.TargetPct), SUM(CASE WHEN s.deliveredDateTime IS NULL AND s.requestedTimeOfArrival < ? THEN 1 ELSE 0 END) FROM SC_Data.Supplier supplier LEFT JOIN BasketRush.SupplierTarget t ON t.SupplierId = supplier.uid LEFT JOIN SC_Data.SupplyShipment s ON s.supplierId = supplier.uid AND EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l JOIN SC_Data.PurchaseOrder p ON p.uid = l.purchaseOrderId AND p.supplierId = s.supplierId WHERE l.supplyShipmentId = s.uid) GROUP BY supplier.uid, supplier.name ORDER BY supplier.name"
    quit ..Query(sql,##class(BasketRush.Inventory).#DEFAULTDATE_" 00:00:00")
}

ClassMethod SupplierDetail(supplier As %String, pending As %Boolean = 0) As %SQL.StatementResult
{
    set sql="SELECT s.uid, s.deliveredDateTime, s.requestedTimeOfArrival, l.purchaseOrderId, l.productId, p.name, l.quantityShipped FROM SC_Data.SupplyShipment s JOIN SC_Data.SupplyShipmentLine l ON s.uid = l.supplyShipmentId JOIN SC_Data.PurchaseOrder o ON o.uid = l.purchaseOrderId AND s.supplierId = o.supplierId LEFT JOIN SC_Data.Product p ON p.uid = l.productId WHERE s.supplierId = ? AND "
    if pending {
        quit ..Query(sql_"s.deliveredDateTime IS NULL AND s.requestedTimeOfArrival < ? ORDER BY s.requestedTimeOfArrival, s.uid, l.uid",supplier,##class(BasketRush.Inventory).#DEFAULTDATE_" 00:00:00")
    }
    set sql=sql_"CAST(s.deliveredDateTime AS DATE) > CAST(s.requestedTimeOfArrival AS DATE) ORDER BY s.deliveredDateTime DESC, s.uid, l.uid"
    quit ..Query(sql,supplier)
}

ClassMethod Query(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
    set rows=##class(%SQL.Statement).%ExecDirect(,sql,args...)
    if rows.%SQLCODE<0 throw ##class(%Exception.SQL).CreateFromSQLCODE(rows.%SQLCODE,rows.%Message)
    quit rows
}

ClassMethod Refresh() As %Status
{
    set date=##class(BasketRush.Inventory).#DEFAULTDATE
    set day=##class(BasketRush.Inventory).DateNumber(date)
    set upper=$zdate(day+22,3)_" 00:00:00"
    set orders=[].%FromJSON(##class(BasketRush.Fulfillment).Read("LOC-WARE-001",date,upper))
    set overdue=0, shortage=0
    for index=0:1:orders.%Size()-1 {
        set item=orders.%Get(index)
        if item.status="overdue" set overdue=overdue+1
        if item.hasShortage set shortage=shortage+1
    }
    set inventory=..Query("SELECT SUM(CASE WHEN expirationDate >= ? AND expirationDate < ? THEN 1 ELSE 0 END), SUM(CASE WHEN expirationDate < ? THEN 1 ELSE 0 END), COUNT(*) FROM SC_Data.ProductInventory WHERE siteLocationId = 'LOC-WARE-001'",$zdate(day+1,3)_" 00:00:00",upper,$zdate(day+1,3)_" 00:00:00")
    do inventory.%Next()
    set targets=[].%FromJSON(##class(BasketRush.SupplierTarget).ReadTargets())
    set onTime=0, delivered=0, inTransit=0
    set sc=1
    tstart
    try {
        do ..Query("DELETE FROM BasketRush.SupplierTarget")
        for i=0:1:targets.%Size()-1 {
            set target=targets.%Get(i)
            do ..Query("INSERT INTO BasketRush.SupplierTarget (SupplierId, TargetPct) VALUES (?,?)",target.supplier,target.targetPct)
        }
        set suppliers=..SupplierRows()
        do ..Query("DELETE FROM BasketRush.Metric")
        do ..Save("Orders","Overdue",overdue)
        do ..Save("Orders","Shortage",shortage)
        do ..Save("Inventory","Expiring",inventory.%GetData(1))
        do ..Save("Inventory","Expired",inventory.%GetData(2))
        do ..Save("Inventory","BatchCount",inventory.%GetData(3))
        while suppliers.%Next() {
            set code=suppliers.%GetData(1), area=suppliers.%GetData(2)
            if suppliers.%GetData(4)>0 {
                set rate=$justify(100*suppliers.%GetData(3)/suppliers.%GetData(4),0,1)
                do ..Save(area,"Rate"_code,rate)
            }
            do ..Save(area,"OnTime"_code,suppliers.%GetData(3))
            do ..Save(area,"Delivered"_code,suppliers.%GetData(4))
            do ..Save(area,"InTransit"_code,suppliers.%GetData(5))
            set onTime=onTime+suppliers.%GetData(3), delivered=delivered+suppliers.%GetData(4), inTransit=inTransit+suppliers.%GetData(5)
        }
        do ..Save("Suppliers","OnTime",onTime)
        do ..Save("Suppliers","Delivered",delivered)
        do ..Save("Suppliers","InTransit",inTransit)
        tcommit
    } catch ex {
        trollback 1
        set sc=ex.AsStatus()
    }
    if $system.Status.IsError(sc) quit sc
    quit ##class(%DeepSee.Utils).%BuildCube("BasketRushOperations",0,0)
}

ClassMethod Save(area As %String, key As %String, value As %Numeric) [ Private ]
{
    do ..Query("INSERT INTO BasketRush.Metric (Area, MetricKey, MetricValue) VALUES (?,?,?)",area,key,value)
}

ClassMethod InstallKPIs() As %Status
{
    for key="Overdue","Shortage","Expiring","OnTime","Delivered" set labels(key)=key
    set rows=..Query("SELECT MetricKey, Area FROM BasketRush.Metric WHERE MetricKey LIKE 'Rate%'")
    while rows.%Next() {
        set labels(rows.%GetData(1))=rows.%GetData(2)_" on time (%)"
    }
    set key="",name=""
    for  {
        set key=$order(labels(key)) quit:key=""
        set name="BasketRush"_$translate(key,"-","")
        set member="[Metric].[H1].[MetricName].&["_key_"]"
        set spec={"namespace":"SC","cube":"BasketRushOperations","kpiMeasure":"Total","valueType":"raw","kpiConditions":[(member)]}
        set definition={"name":(name),"label":(labels(key)),"type":"DeepSee","status":"Active","deepseeKpiSpec":(spec)}
        if $isobject(##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(name)) {
            set result=##class(SC.Core.API.KPI.KpiApiImpl).UpdateKpiDefinition(name,definition)
        } else {
            set result=##class(SC.Core.API.KPI.KpiApiImpl).CreateKpiDefinition(definition)
        }
        if '$isobject(##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(name)) quit
    }
    if key'="" quit $system.Status.Error(5001,"KPI installation failed: "_name)
    quit 1
}

ClassMethod InstallDashboard() As %Status
{
    set name="BasketRush.dashboard"
    set dashboard=##class(%DeepSee.Dashboard.Utils).%OpenDashboard(name,.sc)
    if '$isobject(dashboard) {
        set dashboard=##class(%DeepSee.Dashboard.Definition).%New()
        set dashboard.fullName=name
    }
    set dashboard.title="BasketRush Warehouse Briefing"
    set dashboard.description="Warehouse operations and fulfillment risks"
    do dashboard.widgets.Clear()
    set widget=##class(%DeepSee.Dashboard.Widget).%New()
    set widget.name="WarehouseBriefing",widget.title="Warehouse Briefing"
    set widget.type="portlet",widget.subtype="BasketRush.BriefingPortlet",widget.subtypeClass="BasketRush.BriefingPortlet"
    set widget.width=1200,widget.height=850,widget.left=0,widget.top=0
    do dashboard.widgets.Insert(widget)
    quit dashboard.%Save()
}

ClassMethod Read() As %DynamicObject
{
    set rows=..Query("SELECT MetricKey, MetricValue FROM BasketRush.Metric")
    set metrics={}
    while rows.%Next() {
        do metrics.%Set(rows.%GetData(1),+rows.%GetData(2),"number")
    }
    quit metrics
}

ClassMethod ReadCube() As %DynamicObject
{
    set r=##class(%DeepSee.ResultSet).%New()
    set sc=r.%PrepareMDX("SELECT {[Measures].[Total]} ON 0, [Metric].[H1].[MetricName].Members ON 1 FROM [BasketRushOperations]")
    if $system.Status.IsOK(sc) set sc=r.%Execute()
    if $system.Status.IsError(sc) throw ##class(%Exception.StatusException).CreateFromStatus(sc)
    set metrics={}
    for row=1:1:r.%GetRowCount() {
        do r.%GetOrdinalLabel(.label,2,row)
        do metrics.%Set(label(1),+r.%GetOrdinalValue(1,row),"number")
    }
    quit metrics
}
}
