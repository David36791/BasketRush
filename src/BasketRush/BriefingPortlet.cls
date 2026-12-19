Class BasketRush.BriefingPortlet Extends %DeepSee.Component.Portlet.abstractPortlet
{
ClassMethod %OnGetPortletName() As %String
{
    quit "BasketRush Warehouse Briefing"
}

Method %DrawHTML() As %Status
{
    &html<
        <p><a href="/api/v1/dashboard" target="_blank" rel="noopener">Open the BasketRush order queue and supplier drilldowns</a></p>
        <iframe src="/api/v1/dashboard" title="BasketRush Warehouse Briefing" style="width:100%;height:76vh;border:0"></iframe>
    >
    quit 1
}
}
