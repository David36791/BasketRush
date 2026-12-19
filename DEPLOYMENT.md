# BasketRush Deployment Guide

## Quick start

Install Docker Desktop, or Docker Engine with BuildKit and Docker Compose 2.17 or newer. The initial build needs access to the InterSystems container registry, Docker Hub, GitHub, nodejs.org, npm, and Ubuntu package repositories.

Clone the repository and start the application.

```bash
git clone https://github.com/David36791/BasketRush.git
cd BasketRush
docker compose up -d --build
```

The first run pulls SCO Community Edition and builds Workbench from a pinned public Git commit. The SCO image includes the IRIS classes, web assets, and contest CSV files. Its entrypoint starts IRIS and runs `scripts/iris.script`, which validates and imports the data, loads the classes, builds the analytics cubes, registers Business KPIs, and installs the weather service and DeepSee dashboard. Once Workbench is healthy, `workbench-dashboard` creates six KPI tiles.

Check startup progress with `docker compose ps -a`. Both `sco` and `workbench` should become healthy. The short-lived `workbench-dashboard` service should finish with exit code 0.

For subsequent starts, use `docker compose up -d`. Docker volumes retain IRIS data, the Workbench layout, and service account credentials. An installation marker in IRIS prevents repeated imports of the initialized sample dataset.

## Application URLs

| Service | Local URL |
| --- | --- |
| BasketRush warehouse briefing | [Open briefing](http://127.0.0.1:52773/api/v1/dashboard) |
| SCO Workbench dashboard | [Open Workbench](http://127.0.0.1:3000/workbench?view=dashboard) |
| SCO Management Portal | [Open management portal](http://127.0.0.1:52773/csp/sys/UtilHome.csp) |

Use the Workbench sidebar to open Cube, Business KPI, Dashboard, and Issue Management. In the SCO Management Portal, select the `SC` namespace and navigate to **Interoperability → Configure → Production** to find the `BasketRush Weather` service.

## Credentials and networking

- SCO creates the dedicated `BasketRushWorkbench` account at startup. A Docker volume supplies its randomly generated password to Workbench, which connects to SCO over the Compose network.
- Published ports bind to localhost. Set `BASKETRUSH_HTTP_PORT`, `BASKETRUSH_DB_PORT`, and `WORKBENCH_PORT` to change the host ports. Their defaults are `52773`, `11972`, and `3000`.
- For a remote demonstration, an SSH tunnel can forward the default web ports.

  ```bash
  ssh -N -L 52773:127.0.0.1:52773 -L 3000:127.0.0.1:3000 user@server
  ```

- Live humidity observations require outbound access from SCO to `api.open-meteo.com:443`. If requests fail, the service records errors in the Production logs. The dashboard retains the latest successful reading and marks it stale after two hours.

## Verify the deployment

Inspect container status and initialization logs.

```bash
docker compose ps -a
docker compose logs --tail=100 sco
docker compose logs --tail=50 workbench-dashboard
```

The SCO log should contain `BASKETRUSH_INITIALIZED`. On a fresh Workbench database, dashboard initialization should report `BasketRush Workbench dashboard ready. Added 6 tiles.` Repeated runs add any missing tiles to an existing dashboard.

The acceptance checks require Python 3 and a Bash-compatible shell on the host.

```bash
python3 tests/smoke.py
python3 tests/test_fulfillment.py
./tests/verify_analytics.sh
./scripts/test_weather.sh
```

## Routine operations

Restart the containers.

```bash
docker compose restart
```

Stop the application and retain its persistent volumes.

```bash
docker compose down
```

Rebuild after changing BasketRush source files.

```bash
docker compose up -d --build
```

Startup reloads the classes and refreshes the analytics objects in an initialized instance. To update the sample tables by their source IDs, run `python3 scripts/import_dataset.py`, followed by `./scripts/refresh_analytics.sh`.

## Migrate an earlier manual deployment

An earlier local installation may store IRIS data in `.local/iris` and the Workbench layout in the `basketrush-workbench-data` volume. Back up both stores before migration. To reuse them, add the following settings to a local `.env` file in the project root.

```dotenv
BASKETRUSH_DATA_DIR=./.local/iris
BASKETRUSH_WORKBENCH_VOLUME=basketrush-workbench-data
```

Stop the old containers that occupy the application's ports. If the previous Workbench container is named `basketrush-workbench`, stop it with `docker stop basketrush-workbench`. Then run `docker compose up -d`.

Compose mounts the existing IRIS directory and attaches the new Workbench service to the existing layout volume. The first startup against an unmarked database updates the official sample records by source ID.

## Initialization files

- `Dockerfile` builds the application image from the specified SCO Community Edition version.
- `scripts/docker-entrypoint.sh` waits for IRIS readiness, runs initialization, and propagates the IRIS process exit status to Docker.
- `scripts/iris.script` loads the ObjectScript classes and calls `BasketRush.Install` to configure the service account and REST application, import the 17 CSV tables, build analytics objects, and start the weather service.
- `compose.yaml` defines SCO, Workbench, the dashboard initialization service, and persistent volumes.

Workbench uses `docker/Workbench.Dockerfile` and the upstream Git commit specified in `compose.yaml`. To upgrade it, update the commit and run `docker compose up -d --build`.

## Troubleshooting

| Symptom | Check or resolution |
| --- | --- |
| SCO initialization fails | Inspect `docker compose logs sco` for the first ObjectScript compilation or CSV validation error. Correct the cause and run `docker compose up -d` again. |
| Contest CSV files cannot be parsed | The files are bundled in `dataset/`. Run `python3 scripts/import_dataset.py --check` to validate them before startup. |
| Cube Detail reports `%Native_ClassExecution required` | Verify that initialization created and assigned the `BasketRushWorkbenchNative` role, then run `docker compose restart workbench`. |
| Workbench dashboard is empty | Inspect the `workbench-dashboard` service logs. Initialization fills in missing tiles after Workbench passes its health check. |
| Issue Management has no humidity alert | An alert opens at humidity of 80% or higher and closes below 75%. Check `/api/v1/weather` for the latest reading and inspect the `BasketRush Weather` Production logs. |
| A host port is already allocated | Choose available host ports using the variables listed under Credentials and networking, then restart Compose and use the corresponding URLs. |
