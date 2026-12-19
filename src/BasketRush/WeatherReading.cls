Class BasketRush.WeatherReading Extends %Persistent
{
Property LocationId As %String(MAXLEN = 80) [ Required ];
Property ObservedAt As %String(MAXLEN = 20) [ Required ];
Property Humidity As %Numeric(SCALE = 2) [ Required ];
Property AlertAt As %Integer;
Property ClearAt As %Integer;
Property ActiveIssue As %String(MAXLEN = 80);
Property LatestIssue As %String(MAXLEN = 80);
Index LocationKey On LocationId [ Unique ];
}
