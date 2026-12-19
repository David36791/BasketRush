Class BasketRush.Metric Extends %Persistent
{
Property Area As %String;
Property MetricKey As %String;
Property MetricValue As %Numeric(SCALE = 1);
Index MetricIndex On MetricKey [ Unique ];
}
