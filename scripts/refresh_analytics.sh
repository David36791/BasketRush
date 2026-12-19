#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
result=$(docker compose exec -T sco iris session IRIS -U SC <<'COS'
try { set sc=##class(BasketRush.Analytics).Publish() if $system.Status.IsOK(sc) { set sc=##class(BasketRush.Weather).Install() } } catch ex { set sc=ex.AsStatus() }
if $system.Status.IsOK(sc) { write "BASKETRUSH_ANALYTICS_OK",! } else { do $system.Status.DisplayError(sc) }
halt
COS
)
printf '%s\n' "$result"
grep -qx BASKETRUSH_ANALYTICS_OK <<< "$result"
