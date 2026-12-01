#!/usr/bin/env bash
# TC-010 — Operación remota por TCP con la misma semántica que local (RF-18, RF-19).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-010.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-010; SOCK="/tmp/jobrunner-tc010.sock"
TCP_PORT=19010
TCP_EP="127.0.0.1:$TCP_PORT"
OUT="$RESULTS_DIR/tc-010-output.txt"
exec > >(tee "$OUT") 2>&1

DATA_DIR=$(mktemp -d)
cleanup() { kill -9 "$SERVER_PID" 2>/dev/null; rm -rf "$DATA_DIR"; rm -f "$SOCK"; }
trap cleanup EXIT

start() {
    rm -f "$SOCK"
    "$SERVER_BIN" "$SOCK" 2 --data-dir "$DATA_DIR" \
        --tcp-port "$TCP_PORT" --tcp-bind 127.0.0.1 --allow-network 127.0.0.1 \
        >"$RESULTS_DIR/tc-010-server.log" 2>&1 &
    SERVER_PID=$!
    for _ in $(seq 1 50); do [ -S "$SOCK" ] && return 0; sleep 0.1; done
    echo "ERROR: el servidor no abrió el socket" >&2; exit 2
}

cli_tcp() { timeout 10 "$CLI_BIN" "$TCP_EP" "$@"; }

echo "== TC-010 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start

echo "== Caso A: submit/status/list/cancel por TCP"
R=$(cli_tcp submit sleep 5); echo "submit: $R"
ID=$(echo "$R" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("job_id",""))')
check "submit por TCP devuelve job_id" test -n "$ID"
check "status por TCP ve el job" test "$(cli_tcp status "$ID" | python3 -c 'import sys,json; print(json.load(sys.stdin)["job"]["state"])')" != ""
RL=$(cli_tcp list); echo "list: $RL"
check "list por TCP incluye el job (respuesta directa)" rcheck "$RL" "any(j['id']==$ID for j in d['jobs'])"
RC=$(cli_tcp cancel "$ID"); echo "cancel: $RC"
check "cancel por TCP responde ok" rcheck "$RC" "d['ok'] is True"

echo "== Caso B: cliente Unix y cliente TCP simultáneos"
IDU=$(submit_id sleep 5)
IDT=$(cli_tcp submit sleep 5 | python3 -c 'import sys,json; print(json.load(sys.stdin)["job_id"])')
sleep 0.3
LU=$(cli list); LT=$(cli_tcp list)
echo "list por Unix: $LU"
echo "list por TCP:  $LT"
check "ambos transportes ven el job creado por Unix" rcheck "$LT" "any(j['id']==$IDU for j in d['jobs'])"
check "ambos transportes ven el job creado por TCP" rcheck "$LU" "any(j['id']==$IDT for j in d['jobs'])"

finish_tc TC-010 6
