Class BasketRush.Weather
{
Parameter LOCATION = "LOC-WARE-001";
Parameter KPI = "BasketRushOutdoorHumidity";
Parameter HOST = "BasketRush Weather";

ClassMethod Coordinates() As %String
{
    set result=##class(%SQL.Statement).%ExecDirect(,"SELECT coordinates FROM SC_Data.Location WHERE uid = ?",..#LOCATION)
    if 'result.%Next() throw ##class(%Exception.General).%New("Harrisburg warehouse is missing from SCO")
    quit result.%GetData(1)
}

ClassMethod Ingest(payload As %String, alertAt As %Integer, clearAt As %Integer) As %Status
{
    if (clearAt<0)!(alertAt>100)!(clearAt'<alertAt) quit $system.Status.Error(5001,"Require 0 <= ClearAt < AlertAt <= 100")
    set parsed=##class(%DynamicObject).%FromJSON(payload)
    set current=parsed.%Get("current")
    if '$isobject(current) quit $system.Status.Error(5001,"Open-Meteo has no current reading")
    set time=current.%Get("time"), humidity=current.%Get("relative_humidity_2m")
    if (parsed.%Get("utc_offset_seconds",-1)'=0)!(time'?4N1"-"2N1"-"2N1"T"2N1":"2N) quit $system.Status.Error(5001,"Expected an Open-Meteo UTC reading")
    if (current.%GetTypeOf("relative_humidity_2m")'="number")!(humidity<0)!(humidity>100) quit $system.Status.Error(5001,"Expected relative humidity from 0 to 100")
    set observed=$zdatetimeh($translate(time,"T"," ")_":00",3,,,,,,,,-1)
    if observed=-1 quit $system.Status.Error(5001,"Invalid weather observation time")
    set age=..SecondsSince(observed)
    if age<-900 quit $system.Status.Error(5001,"Weather observation is in the future")
    if age>7200 quit $system.Status.Error(5001,"Weather observation is older than two hours")
    lock +^BasketRushWeather:10
    if '$test quit $system.Status.Error(5001,"Weather update is busy")
    set status=1
    tstart
    try {
        set reading=..GetReading()
        if '$isobject(reading) {
            set reading=##class(BasketRush.WeatherReading).%New()
            set reading.LocationId=..#LOCATION
        }
        if time]reading.ObservedAt {
            do ..Apply(reading,time,humidity,alertAt,clearAt)
            set status=reading.%Save()
            if $system.Status.IsError(status) throw ##class(%Exception.StatusException).CreateFromStatus(status)
        }
        tcommit
        set status=##class(%DeepSee.Utils).%BuildCube("BasketRushHumidity",0,0)
    } catch ex {
        if $tlevel trollback 1
        set status=ex.AsStatus()
    }
    lock -^BasketRushWeather
    quit status
}

ClassMethod GetReading() As BasketRush.WeatherReading [ Private ]
{
    set result=##class(%SQL.Statement).%ExecDirect(,"SELECT ID FROM BasketRush.WeatherReading WHERE LocationId = ?",..#LOCATION)
    if result.%SQLCODE<0 throw ##class(%Exception.SQL).CreateFromSQLCODE(result.%SQLCODE,result.%Message)
    if 'result.%Next() quit ""
    quit ##class(BasketRush.WeatherReading).%OpenId(result.%GetData(1))
}

ClassMethod Apply(reading As BasketRush.WeatherReading, time As %String, humidity As %Numeric, alertAt As %Integer, clearAt As %Integer) [ Private ]
{
    set issue=""
    if reading.ActiveIssue'="" {
        set issue=##class(SC.Data.Issue).%OpenId(reading.ActiveIssue)
        if '$isobject(issue) throw ##class(%Exception.General).%New("Active humidity issue could not be opened")
        if humidity<clearAt {
            if issue.status'="closed" {
                set issue.status="closed", issue.closeTime=$zdatetime($zts,3,1)
                set issue.resolutionNote="Outdoor relative humidity fell below "_clearAt_"%."
                set status=issue.%Save()
                if $system.Status.IsError(status) throw ##class(%Exception.StatusException).CreateFromStatus(status)
            }
            set reading.ActiveIssue=""
        }
    }
    if (reading.ActiveIssue=""),(humidity'<alertAt) {
        set issue=##class(SC.Data.Issue).%New()
        set issue.uid="BR-HUMIDITY-"_..#LOCATION_"-"_time
        set issue.description="High outdoor humidity at Harrisburg warehouse ("_humidity_"%)"
        set issue.issueCategory="Warehouse Weather", issue.status="open", issue.severity=2, issue.urgency=2
        set issue.impactedObjectType="Location", issue.impactedObjectId=..#LOCATION
        set issue.source="Open-Meteo", issue.processName=..#HOST
        set issue.triggerType="KPI", issue.triggerObjectId=..#KPI
        set data={"observedAt":(time_"Z"),"relativeHumidity":(humidity),"alertAt":(alertAt),"clearBelow":(clearAt)}
        set issue.issueData=data.%ToJSON()
        set status=issue.%Save()
        if $system.Status.IsError(status) throw ##class(%Exception.StatusException).CreateFromStatus(status)
        set reading.ActiveIssue=issue.%Id(), reading.LatestIssue=issue.%Id()
    }
    set reading.ObservedAt=time, reading.Humidity=humidity, reading.AlertAt=alertAt, reading.ClearAt=clearAt
}

ClassMethod Install() As %Status
{
    set label="Harrisburg outdoor relative humidity (%)", name=..#KPI
    set spec={"namespace":"SC","cube":"BasketRushHumidity","kpiMeasure":"RelativeHumidity","valueType":"raw","kpiConditions":["[Warehouse].[H1].[Location].&[LOC-WARE-001]"]}
    set definition={"name":(name),"label":(label),"type":"DeepSee","status":"Active","deepseeKpiSpec":(spec)}
    if $isobject(##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(name)) {
        do ##class(SC.Core.API.KPI.KpiApiImpl).UpdateKpiDefinition(name,definition)
    } else {
        do ##class(SC.Core.API.KPI.KpiApiImpl).CreateKpiDefinition(definition)
    }
    if '$isobject(##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(name)) quit $system.Status.Error(5001,"Unable to install humidity KPI")
    set production=##class(Ens.Director).GetActiveProductionName()
    if production="" set production="SC.Core.BP.SCDefaultProduction"
    set config=##class(Ens.Config.Production).%OpenId(production)
    if '$isobject(config) quit $system.Status.Error(5001,"SCO production missing")
    set host=config.FindItemByConfigName(..#HOST)
    if '$isobject(host) {
        set host=##class(Ens.Config.Item).%New()
        set host.Name=..#HOST, host.ClassName="BasketRush.WeatherService", host.Enabled=1, host.PoolSize=1
        set setting=##class(Ens.Config.Setting).%New()
        set setting.Name="CallInterval", setting.Value=900, setting.Target="Adapter"
        do host.Settings.Insert(setting)
        do config.Items.Insert(host)
        set status=config.%Save()
    }
    if $system.Status.IsError($get(status,1)) quit status
    if '##class(Ens.Director).IsProductionRunning() quit ##class(Ens.Director).StartProduction(production)
    quit ##class(Ens.Director).UpdateProduction()
}

ClassMethod Status() As %DynamicObject
{
    set result=##class(%SQL.Statement).%ExecDirect(,"SELECT r.ObservedAt,r.Humidity,r.AlertAt,r.ClearAt,i.uid,i.status,i.issueData FROM BasketRush.WeatherReading r LEFT JOIN SC_Data.Issue i ON i.ID = r.LatestIssue WHERE r.LocationId = ?",..#LOCATION)
    if result.%SQLCODE<0 throw ##class(%Exception.SQL).CreateFromSQLCODE(result.%SQLCODE,result.%Message)
    set location=..#LOCATION
    set response={"location":(location),"source":"Open-Meteo","freshness":"unavailable","issue":null}
    if result.%Next() {
        set observed=result.%GetData(1)
        set response.observedAt=observed_"Z"
        set response.humidity=+result.%GetData(2)
        set response.alertAt=+result.%GetData(3)
        set response.clearBelow=+result.%GetData(4)
        set age=..SecondsSince($zdatetimeh($translate(observed,"T"," ")_":00",3))
        set response.freshness=$select(age>7200:"stale",1:"current")
        set uid=result.%GetData(5)
        if uid'="" {
            set issueStatus=result.%GetData(6)
            set details=##class(%DynamicObject).%FromJSON(result.%GetData(7))
            set response.issue={"id":(uid),"status":(issueStatus),"observation":(details)}
        }
    }
    quit response
}

ClassMethod SecondsSince(observed As %String) As %Integer [ Private ]
{
    set now=$zts
    quit (86400*($piece(now,",",1)-$piece(observed,",",1)))+$piece(now,",",2)-$piece(observed,",",2)
}
}
