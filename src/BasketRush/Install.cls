Class BasketRush.Install
{
ClassMethod Run() As %Status
{
    set status=1
    try {
        do ..ConfigureSecurity()
        if '$data(^BasketRushInstallation("contest-data")) {
            do ..Check(##class(BasketRush.DatasetImport).Run("/opt/basketrush/import"))
            set ^BasketRushInstallation("contest-data")=1
        }
        do ..Check(##class(BasketRush.Analytics).Publish())
        if $system.Util.GetEnviron("BASKETRUSH_WEATHER_ENABLED")'="0" {
            do ..Check(##class(BasketRush.Weather).Install())
        }
    } catch ex {
        set status=ex.AsStatus()
    }
    quit status
}

ClassMethod Check(status As %Status) [ Private ]
{
    if $system.Status.IsError(status) throw ##class(%Exception.StatusException).CreateFromStatus(status)
}

ClassMethod ConfigureSecurity() [ Private ]
{
    new $namespace
    zn "%SYS"
    set role="BasketRushRead"
    if '##class(Security.Roles).Exists(role) {
        do ..Check(##class(Security.Roles).Create(role,"Read-only BasketRush dashboard","%DB_SC:R",""))
    }
    set role="BasketRushWorkbenchNative"
    if '##class(Security.Roles).Exists(role) {
        do ..Check(##class(Security.Roles).Create(role,"Workbench native cube inspection","%Native_ClassExecution:U",""))
    }
    set user="BasketRushWorkbench",roles="SC_SC_Developer,SC_SC_API_CRUD,SC_SC_Dictionary_Select,SC_SC_KPI_Select,SC_SC_SAM_Select,"_role
    set password=$system.Util.GetEnviron("BASKETRUSH_WORKBENCH_PASSWORD")
    if password="" throw ##class(%Exception.General).%New("Workbench credential missing")
    if ##class(Security.Users).Exists(user) {
        set changes("Roles")=roles,changes("Password")=password,changes("ChangePassword")=0
        do ..Check(##class(Security.Users).Modify(user,.changes))
    } else {
        do ..Check(##class(Security.Users).Create(user,roles,password,"BasketRush Workbench","SC","","",0,1))
    }
    set app="/api/v1",properties("NameSpace")="SC",properties("DispatchClass")="BasketRush.API"
    set properties("AutheEnabled")=64,properties("Enabled")=1,properties("ServeFiles")=0,properties("MatchRoles")=":BasketRushRead"
    if ##class(Security.Applications).Exists(app) {
        do ..Check(##class(Security.Applications).Modify(app,.properties))
    } else {
        do ..Check(##class(Security.Applications).Create(app,.properties))
    }
    zn "SC"
    set tables="Product,Location,ProductInventory,BOM,SalesOrder,SalesOrderLine,SalesShipment,SalesShipmentLine,Customer,Supplier,PurchaseOrder,PurchaseOrderLine,SupplyShipment,SupplyShipmentLine,Issue"
    for index=1:1:$length(tables,",") {
        do ..Grant("SC_Data."_$piece(tables,",",index),"BasketRushRead")
    }
    do ..Grant("BasketRush.Metric, BasketRush.WeatherReading, BasketRush.SupplierTarget","BasketRushRead")
    do ..Grant("SC_Core.Version",user)
}

ClassMethod Grant(tables As %String, grantee As %String) [ Private ]
{
    set result=##class(%SQL.Statement).%ExecDirect(,"GRANT SELECT ON "_tables_" TO "_grantee)
    if result.%SQLCODE<0 throw ##class(%Exception.SQL).CreateFromSQLCODE(result.%SQLCODE,result.%Message)
}
}
