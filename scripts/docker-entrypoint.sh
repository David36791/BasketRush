#!/usr/bin/env bash
set -Eeuo pipefail

ready_file=/tmp/basketrush-ready
credential_file=/workbench-credentials/password
if [[ -f "$ready_file" ]]; then unlink "$ready_file"; fi
if [[ ! -s "$credential_file" ]]; then
    (umask 077; python3 -c 'import secrets; print("Br!" + secrets.token_hex(24))' > "$credential_file.new")
    mv "$credential_file.new" "$credential_file"
fi
export BASKETRUSH_WORKBENCH_PASSWORD
BASKETRUSH_WORKBENCH_PASSWORD=$(<"$credential_file")

/iris-main &
iris_pid=$!
shutdown() {
    kill -TERM "$iris_pid" 2>/dev/null || true
    wait "$iris_pid" || true
}
trap shutdown EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

for attempt in $(seq 1 180); do
    if ! kill -0 "$iris_pid" 2>/dev/null; then
        echo "IRIS stopped during startup." >&2
        exit 1
    fi
    if iris qlist 2>/dev/null | grep -q '\^running,'; then
        break
    fi
    if [[ "$attempt" == 180 ]]; then
        echo "IRIS did not become ready within six minutes." >&2
        exit 1
    fi
    sleep 2
done

chmod u+w /usr/irissys/csp/SC
iris session IRIS -U SC < /opt/basketrush/iris.script | tee /tmp/basketrush-initialize.log
grep -qx BASKETRUSH_INITIALIZED /tmp/basketrush-initialize.log
touch "$ready_file"
wait "$iris_pid"
