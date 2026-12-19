Class BasketRush.BasketRushOperations Extends %DeepSee.CubeDefinition [ DependsOn = BasketRush.Metric, ProcedureBlock ]
{
XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee" name="BasketRushOperations" displayName="BasketRush Operations" sourceClass="BasketRush.Metric" namedFactNums="false">
  <dimension name="Area" type="data" hasAll="true">
    <hierarchy name="H1">
      <level name="AreaName" sourceProperty="Area" factNumber="2"/>
    </hierarchy>
  </dimension>
  <dimension name="Metric" type="data" hasAll="true">
    <hierarchy name="H1">
      <level name="MetricName" sourceProperty="MetricKey" factNumber="3"/>
    </hierarchy>
  </dimension>
  <measure name="Total" sourceProperty="MetricValue" aggregate="SUM" type="number"/>
</cube>
}
Parameter DOMAIN;
}
