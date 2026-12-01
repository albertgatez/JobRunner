#!/usr/bin/env bash
# TC-013 — Configuración del servidor y resumen de salud (RF-16, RF-24).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-013.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-013; SOCK="/tmp/jobrunner-tc013.sock"
TCP_PORT=19013
OUT="$RESULTS_DIR/tc-013-output.txt"
exec > >(tee "$OUT") 2>&1

DATA_DIR="$RESULTS_DIR/tc-013-data"
rm -rf "$DATA_DIR"
cleanup() { kill -9 "$SERVER_PID" 2>/dev/null; rm -f "$SOCK"; }
trap cleanup EXIT

start() {
    rm -f "$SOCK"
    "$SERVER_BIN" "$SOCK" 1 --data-dir "$DATA_DIR" \
        --tcp-port "$TCP_PORT" --tcp-bind 127.0.0.1 --allow-network 127.0.0.1 \
        >"$RESULTS_DIR/tc-013-server.log" 2>&1 &
    SERVER_PID=$!
    for _ in $(seq 1 50); do [ -S "$SOCK" ] && return 0; sleep 0.1; done
    echo "ERROR: el servidor no abrió el socket" >&2; exit 2
}

cli_tcp() { timeout 10 "$CLI_BIN" "127.0.0.1:$TCP_PORT" "$@"; }

echo "== TC-013 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"

echo "== Caso A: configuración (RF-16)"
start
check "respeta --data-dir (el archivo jobrunner.db existe ahí)" test -f "$DATA_DIR/jobrunner.db"
check "respeta --tcp-bind/--tcp-port" grep -q "acceso remoto TCP habilitado en 127.0.0.1:$TCP_PORT" "$RESULTS_DIR/tc-013-server.log"

A=$(submit_id sleep 10); B=$(submit_id sleep 11)
sleep 0.3
check "respeta el límite de concurrencia (1 RUNNING, 1 QUEUED)" \
    test "$(field "$A" state) $(field "$B" state)" = "RUNNING QUEUED"

echo "== Caso B: resumen de salud (RF-24)"
H1=$(cli health); echo "health: $H1"
check "health refleja 1 corriendo y 1 en cola" rcheck "$H1" "d['running']==1 and d['queued']==1 and d['recent_failures']==0"

# Libera el único cupo para que el siguiente job se dispache de inmediato
# (si quedara en cola detrás de A, el fallo tardaría los 10s de A en verse).
cli cancel "$A" >/dev/null; cli cancel "$B" >/dev/null
FID=$(submit_id comando-que-no-existe-xyz)
wait_terminal "$FID" 5
H2=$(cli health); echo "health tras fallo: $H2"
check "recent_failures aumentó en 1" rcheck "$H2" "d['recent_failures']==1"

H3=$(cli_tcp health); echo "health por TCP: $H3"
check "health responde igual por TCP" rcheck "$H3" "d['recent_failures']==1"

finish_tc TC-013 6
