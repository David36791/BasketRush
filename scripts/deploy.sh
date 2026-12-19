#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
docker compose exec -T --user root sco chmod u+w /usr/irissys/csp/SC
stage=$(docker compose exec -T sco mktemp -d)
trap 'docker compose exec -T sco rm -r "$stage" >/dev/null' EXIT
docker compose cp src/BasketRush/. "sco:$stage/"
docker compose cp supplier-targets.json sco:/opt/basketrush/supplier-targets.json
result=$(docker compose exec -T sco iris session IRIS -U SC <<COS
set sc=\$system.OBJ.LoadDir("$stage","ck",,1)
if \$system.Status.IsOK(sc) { write "BASKETRUSH_DEPLOY_OK",! } else { do \$system.Status.DisplayError(sc) }
halt
COS
)
printf '%s\n' "$result"
grep -qx BASKETRUSH_DEPLOY_OK <<< "$result"
result=$(docker compose exec -T sco iris session IRIS -U %SYS <<'COS'
set role="BasketRushRead", sc=1
if ##class(Security.Roles).Exists(role)=0 { set sc=##class(Security.Roles).Create(role,"BasketRush local sample data","%DB_SC:R","") }
if $system.Status.IsError(sc) { do $system.Status.DisplayError(sc) halt }
set app="/api/v1", p("NameSpace")="SC", p("DispatchClass")="BasketRush.API", p("AutheEnabled")=64, p("Enabled")=1, p("ServeFiles")=0, p("MatchRoles")=":"_role
if ##class(Security.Applications).Exists(app) { set sc=##class(Security.Applications).Modify(app,.p) } else { set sc=##class(Security.Applications).Create(app,.p) }
if $system.Status.IsOK(sc) { write "BASKETRUSH_API_OK",! } else { do $system.Status.DisplayError(sc) }
halt
COS
)
printf '%s\n' "$result"
grep -qx BASKETRUSH_API_OK <<< "$result"
docker compose cp supplier-targets.json sco:/opt/basketrush/supplier-targets.json
result=$(docker compose exec -T sco iris session IRIS -U SC <<'COS'
set tables="Product,Location,ProductInventory,BOM,SalesOrder,SalesOrderLine,SalesShipment,SalesShipmentLine,Customer,Supplier,PurchaseOrder,PurchaseOrderLine,SupplyShipment,SupplyShipmentLine,Issue"
set status=1
for k=1:1:$length(tables,",") { set r=##class(%SQL.Statement).%ExecDirect(,"GRANT SELECT ON SC_Data."_$piece(tables,",",k)_" TO BasketRushRead") if r.%SQLCODE<0 { set status=0 write r.%Message,! } }
set r=##class(%SQL.Statement).%ExecDirect(,"GRANT SELECT ON BasketRush.Metric, BasketRush.WeatherReading, BasketRush.SupplierTarget TO BasketRushRead")
if status,r.%SQLCODE>=0 { write "BASKETRUSH_GRANTS_OK",! } else { write r.%Message,! }
halt
COS
)
printf '%s\n' "$result"
grep -qx BASKETRUSH_GRANTS_OK <<< "$result"
