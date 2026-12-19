Class BasketRush.BasketRushHumidity Extends %DeepSee.CubeDefinition [ DependsOn = BasketRush.WeatherReading, ProcedureBlock ]
{
XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee" name="BasketRushHumidity" displayName="BasketRush Outdoor Humidity" sourceClass="BasketRush.WeatherReading" namedFactNums="false">
  <dimension name="Warehouse" type="data" hasAll="true">
    <hierarchy name="H1">
      <level name="Location" sourceProperty="LocationId" factNumber="2"/>
    </hierarchy>
  </dimension>
  <measure name="RelativeHumidity" sourceProperty="Humidity" aggregate="AVG" type="number"/>
</cube>
}
Parameter DOMAIN;
}
