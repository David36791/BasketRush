Class BasketRush.WeatherService Extends Ens.BusinessService
{
Parameter ADAPTER = "BasketRush.WeatherAdapter";
Parameter SETTINGS = "AlertAt:Basic,ClearAt:Basic";

Property AlertAt As %Integer [ InitialExpression = 80 ];
Property ClearAt As %Integer [ InitialExpression = 75 ];

Method OnProcessInput(input As %RegisteredObject, Output output As %RegisteredObject, ByRef hint As %String) As %Status
{
    try {
        set coordinates=##class(BasketRush.Weather).Coordinates()
        set payload=..Fetch(coordinates)
        set status=##class(BasketRush.Weather).Ingest(payload,..AlertAt,..ClearAt)
    } catch ex {
        set status=ex.AsStatus()
    }
    quit status
}

ClassMethod Fetch(coordinates As %String) As %String [ Language = python ]
{
    from urllib.parse import urlencode
    from urllib.request import urlopen

    latitude, longitude = (float(value.strip()) for value in coordinates.split(","))
    if not (-90 <= latitude <= 90 and -180 <= longitude <= 180):
        raise ValueError("Warehouse coordinates are outside the valid range")
    params = urlencode({
        "latitude": latitude, "longitude": longitude,
        "current": "relative_humidity_2m", "timezone": "UTC",
    })
    with urlopen("https://api.open-meteo.com/v1/forecast?" + params, timeout=15) as response:
        return response.read(65536).decode("utf-8")
}
}
