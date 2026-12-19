#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
result=$(docker compose exec -T sco iris session IRIS -U SC <<'COS'
set %request=##class(%CSP.Request).%New()
set cube=##class(BasketRush.Analytics).ReadCube()
write "CUBE:",cube.BatchCount,",",cube.Expiring,",",cube.Expired,",",cube.OnTime,",",cube.Delivered,!
set d=##class(%DeepSee.Dashboard.Utils).%OpenDashboard("BasketRush.dashboard",.sc)
write "DASHBOARD:",d.widgets.GetAt(1).subtypeClass,!
for key="Overdue","Shortage","Expiring","OnTime","Delivered","RateSUP0001","RateSUP0002","RateSUP0003","RateSUP0004","RateSUP0005","RateSUP0006" { set k=##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName("BasketRush"_key),mdx=##class(SC.Core.API.KPI.KpiApiImpl).ConstructKpiValueMdx(k,0,"",""),r=##class(%DeepSee.ResultSet).%New(),sc=r.%PrepareMDX(mdx),sc=r.%Execute() write key,"=",r.%GetOrdinalValue(1),! }
halt
COS
)
printf '%s\n' "$result"
for expected in 'CUBE:120,54,8,1381,1667' 'DASHBOARD:BasketRush.BriefingPortlet' 'Overdue=2' 'Shortage=325' 'Expiring=54' 'OnTime=1381' 'Delivered=1667' 'RateSUP0001=94.4' 'RateSUP0002=63.7' 'RateSUP0003=89.5' 'RateSUP0004=92.7' 'RateSUP0005=59.6' 'RateSUP0006=97.4'; do
    grep -Fxq "$expected" <<< "$result"
done
