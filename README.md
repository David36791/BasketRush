# BasketRush

**TL;DR** BasketRush is a warehouse briefing for CrunchCo. It prioritizes late or short orders, recommends eligible lots in expiry order, traces shortages to inbound purchases, compares supplier delivery performance, and raises outdoor humidity alerts. It runs on InterSystems Supply Chain Orchestrator Community Edition with the official Holiday Rush data.

## Demo and community articles

Watch Sam review overdue orders, trace shortages to supplier purchase orders, select eligible lots, and check humidity before deciding what to handle first. The English demonstration runs for 4 minutes 33 seconds. [Watch the demo](https://youtu.be/QxOmtEST4n8)

- [From Warehouse Shortages to Supplier Calls with SCO and Embedded Python](https://community.intersystems.com/post/warehouse-shortages-supplier-calls-sco-and-embedded-python)
- [Building an Expiration-Aware Lot Selection API on InterSystems IRIS and SCO](https://community.intersystems.com/post/building-expiration-aware-lot-selection-api-intersystems-iris-and-sco)

## One-command deployment

Use Docker Desktop 4.40 or newer, Docker Engine with Docker Compose 2.17 or newer, and BuildKit. No local Node.js, Java, Python, or IRIS installation is required. Clone this repository and start the services:

```sh
git clone https://github.com/David36791/BasketRush.git
cd BasketRush
docker compose up -d --build
docker compose ps -a
```

Wait until `sco` and `workbench` show `healthy`. The first build downloads the pinned SCO image, the pinned Workbench source, Node.js, and its dependencies. It usually takes several minutes. The first SCO initialization imports the bundled snapshot and starts the weather service. The `workbench-dashboard` container exits with code 0 after it creates the Workbench KPI tiles. Open the briefing after the health checks pass.

```text
http://127.0.0.1:52773/api/v1/dashboard
http://127.0.0.1:3000/workbench?view=dashboard
```

Compose builds BasketRush on the pinned SCO Community Edition image and builds SCO Workbench from a pinned upstream revision. It starts IRIS with persistent storage, loads the 17 bundled contest CSV files on first initialization, installs the application, builds the operations cube, registers twelve Business KPIs with weather enabled, starts weather collection and fills the Workbench dashboard. The humidity cube receives data after the first successful weather observation.

The first run needs internet access to pull the SCO image, build the Workbench from its pinned public Git commit, download Node.js packages, and query Open-Meteo. Later starts reuse the built images and persistent volumes. The included CSV files make the project independent of the separate contest starter repository.

- [BasketRush warehouse briefing](http://127.0.0.1:52773/api/v1/dashboard)
- [SCO Workbench Dashboard](http://127.0.0.1:3000/workbench?view=dashboard)
- [SCO Management Portal](http://127.0.0.1:52773/csp/sys/UtilHome.csp)

The interfaces bind to localhost by default. SCO generates a random password for the dedicated Workbench account and shares it with Workbench through a Docker volume.

Watch the first initialization with `docker compose logs -f sco`. If a port is already in use, set `BASKETRUSH_HTTP_PORT`, `BASKETRUSH_DB_PORT`, and `WORKBENCH_PORT` before starting Compose. The defaults are `52773`, `11972`, and `3000`. The Workbench dashboard initialization runs as a short-lived Compose service and adds six KPI tiles. Confirm it finished with `docker compose ps -a`.

Stop the services with `docker compose down`. The persistent SCO and Workbench volumes are retained. See the [deployment guide](DEPLOYMENT.md) to reuse storage from the earlier manual setup.

Run the acceptance checks with:

```sh
python3 tests/smoke.py
python3 tests/test_fulfillment.py
./tests/verify_analytics.sh
./scripts/test_weather.sh
```

## Monday morning decision

Open the [warehouse briefing](http://127.0.0.1:52773/api/v1/dashboard). The December 11 snapshot shows 23 shipments past due across six suppliers. **Shift priorities** recommends Cocoa Ridge Chocolatiers. Seven shipments are still missing, the highest count among suppliers below their simulated target. Click **Call Cocoa Ridge Chocolatiers** to see purchase orders and quantities, then contact the supplier to ask for revised arrival dates. Each row represents a shipment line, so several lines can share a shipment ID.

In **Supplier delivery**, select a supplier name for historical late deliveries or its **to review** button for outstanding shipments. A shipment becomes past due the day after its requested arrival date if delivery is still unrecorded. The six targets in [supplier-targets.json](supplier-targets.json) are synthetic planning assumptions. Each analytics refresh replaces the contents of the separate IRIS table [BasketRush.SupplierTarget](src/BasketRush/SupplierTarget.cls) from this file. To test a different call priority, lower Cocoa Ridge’s target to 89 and run `docker compose up -d --build sco`. Golden Oven Bakery moves to the top. Restore the original target and rebuild to reproduce the acceptance checks.

In Workbench, open **Business KPI** and search for `BasketRushRateSUP0005`. Prairie Crunch delivered 159 of 267 shipments on time (59.6%). The cube stores each percentage rounded to one decimal place. Call priority uses unrounded rates and skips suppliers without dated deliveries or a target.

Use **Delivery outlook** to switch between the next 7 and 14 days after the snapshot. Pick December 16 to see 34 orders, including eight with shortages. Use **Clear filters** for the full queue. Checkmarks in **Shift priorities** are local to this browser and snapshot. They track review only. **Reset checklist** clears them.

In **Inventory**, choose a product from the expiring list or enter an item ID and select **Find lot**. The packing date changes eligibility against the same inventory snapshot. **Weather** shows live conditions, thresholds and the latest available issue.

## Try the workflow

1. In **Orders**, filter by **Component shortage** and choose the first **Giftly Online** row marked **Shortage**. The detail shows the unshipped basket quantity, component requirements and available lots. Expand a component to see the batches or the purchase orders behind its replenishment.
2. In **Supplier delivery**, select **Prairie Crunch Snacks** to see late shipments and their linked purchase orders and components. The full dataset has 1,381 on-time shipments out of 1,667 delivered shipments with usable dates.
3. Request the first eligible Candy Canes lot directly from IRIS.

   ```sh
   curl 'http://127.0.0.1:52773/api/v1/inventory/next-expiring-lot?productId=PART001&locationId=LOC-WARE-001&asOf=2026-12-11'
   ```

   The sample response includes batch `179458b8-4e8d-4c9a-9d5d-e45fe68c8012`, quantity 10, and expiration date January 14, 2028. A known product with no qualifying batch returns `200` and `lot: null`.

## SCO components and business rules

- **Analytics Cube and Business KPI.** The `BasketRushOperations` Cube stores snapshot measures. The installer creates six supplier on-time percentage KPIs and five additional SCO Business KPI definitions for overdue orders, shortage orders, expiring lots, on-time shipments, and delivered shipments. The dashboard calculates the on-time percentage from the last two counts.
- **Workbench Cube Detail.** The Workbench backend uses the IRIS Native SDK to open a cube's details. Its IRIS service account needs Use access to `%Native_ClassExecution`. When granting access to an existing Workbench account, restart Workbench to reconnect with the updated roles.
- **Dashboard.** The deployable `BasketRush.dashboard` DeepSee definition contains a portlet for the warehouse briefing. The direct application URL provides the same order and supplier drilldowns. SCO Workbench stores its Dashboard layout separately. With Workbench running and connected to BasketRush, run `python3 scripts/setup_workbench_dashboard.py` to add the six live KPI tiles. Pass `--url` if Workbench uses a different local address. Re-running the command keeps the existing tiles.
- **Inventory.** The sample snapshot date is December 11, 2026. Eligible lots have positive inventory and expire after the 21-day cutoff, inclusive of the cutoff day in the excluded window. The REST date override changes the eligibility calculation for the imported snapshot.
- **Allocation.** The planner deducts dispatched units from the order quantity, expands single-level bills of materials, and allocates physical stock to complete baskets in requested delivery order. It applies the earliest eligible expiration first. The pool is simulated for the full active queue each time. The recommended quantities do not reserve stock in SCO.
- **Replenishment.** Coverage dates use the currently visible inbound quantities for each component. Dates are indicative because the planner does not reserve inbound stock across orders or model assembly and transit lead times. Undated or past-due replenishment remains visible for review.
- **Supplier performance.** The denominator is delivered shipments with both actual and requested arrival dates. Shipments count once even when linked to multiple purchase order lines. Dates are compared at calendar-day granularity.

## Outdoor humidity alerts

The `BasketRush Weather` Business Service in the SCO interoperability Production reads the Harrisburg warehouse coordinates from SCO. It polls [Open-Meteo](https://open-meteo.com/) every 15 minutes for outdoor relative humidity and stores the latest valid observation. The warehouse dashboard shows the live weather timestamp independently of the contest data snapshot. A reading older than two hours is marked stale.

The `BasketRushHumidity` Cube feeds the **Harrisburg outdoor relative humidity (%)** Business KPI. The service applies the threshold to the same observation and links each alert to `BasketRushOutdoorHumidity` in SCO Issue Management. The default is to open one issue at **80% or higher** and close it when humidity falls **below 75%**. A later increase can open a new issue. Edit `AlertAt` and `ClearAt` on the Business Service in the SCO Management Portal to change the thresholds.

In SCO Workbench, the humidity KPI appears under **Business KPI**, with alerts under **Issue Management**. The service is configured in the SCO Management Portal under **Interoperability → Configure → Production** in the `SC` namespace. Workbench's **Data Integration** list displays cases made with its integration wizard.

Run `./scripts/test_weather.sh` to replay high humidity, duplicate readings, recovery and a second alert in a separate SCO instance. The replay uses Open-Meteo-shaped fixtures and does not need a network weather request.

See the acceptance checks above to verify the warehouse workflow.

## Bonus Table

| Bonus Title | Proof | Added |
| --- | --- | :---: |
| Build Your Own Dataset | [Six simulated targets](supplier-targets.json) populate a [new IRIS table](src/BasketRush/SupplierTarget.cls) used to [prioritize supplier calls](#monday-morning-decision). | + |
| Business Intelligence Visualization | | |
| Embedded Python | [Fulfillment.Read](src/BasketRush/Fulfillment.cls) allocates lots to baskets in IRIS. [Acceptance checks](tests/test_fulfillment.py) cover the planner. | + |
| Docker Container Usage | [Compose](compose.yaml) and [launch instructions](#one-command-deployment) with a [warehouse walkthrough](#monday-morning-decision). | + |
| IPM Package Deployment | | |
| Online Demo | | |
| Implement an InterSystems Community Idea | | |
| Find a Bug in Supply Chain Orchestrator | | |
| Complete the Survey | | |
| First Article on Developer Community | [Warehouse shortages to supplier calls with SCO and Embedded Python](https://community.intersystems.com/post/warehouse-shortages-supplier-calls-sco-and-embedded-python) | + |
| Second Article on Developer Community | [Expiration-aware lot selection API on IRIS and SCO](https://community.intersystems.com/post/building-expiration-aware-lot-selection-api-intersystems-iris-and-sco) | + |
| Video | [Sam’s Monday Morning — 4:33 demonstration](https://youtu.be/QxOmtEST4n8) | + |
