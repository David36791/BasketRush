#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME=basketrush-weather-test
export BASKETRUSH_HTTP_PORT=52776 BASKETRUSH_DB_PORT=11974 BASKETRUSH_DATA_DIR=./.local/weather-test
export BASKETRUSH_WEATHER_ENABLED=0 BASKETRUSH_WORKBENCH_VOLUME=basketrush-weather-test_workbench-data
export BASKETRUSH_TEST_URL=http://127.0.0.1:52776/api/v1
mkdir -p .local
mkdir "$BASKETRUSH_DATA_DIR"
trap 'docker compose down -t 5 --volumes >/dev/null; rm -rf -- "$BASKETRUSH_DATA_DIR"' EXIT
docker compose up -d --wait sco
python3 tests/test_weather.py
