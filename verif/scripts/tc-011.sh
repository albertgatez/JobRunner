#!/usr/bin/env bash
# TC-011 — Restricción de acceso remoto por red permitida (RF-20, RNF-12, RNF-13).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-011.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-011
SOCK_A="/tmp/jobrunner-tc011a.sock"; SOCK_B="/tmp/jobrunner-tc011b.sock"
PORT_A=19011; PORT_B=19012
OUT="$RESULTS_DIR/tc-011-output.txt"
exec > >(tee "$OUT") 2>&1

DATA_A=$(mktemp -d); DATA_B=$(mktemp -d)
cleanup() {
    kill -9 "$PID_A" "$PID_B" 2>/dev/null
    rm -rf "$DATA_A" "$DATA_B"
    rm -f "$SOCK_A" "$SOCK_B"
}
trap cleanup EXIT

start_a() {  # sin --allow-network: lista vacía por defecto (debe rechazar)
    rm -f "$SOCK_A"
    "$SERVER_BIN" "$SOCK_A" 2 --data-dir "$DATA_A" --tcp-port "$PORT_A" --tcp-bind 127.0.0.1 \
        >"$RESULTS_DIR/tc-011-caso-a-server.log" 2>&1 &
    PID_A=$!
    for _ in $(seq 1 50); do [ -S "$SOCK_A" ] && return 0; sleep 0.1; done
    echo "ERROR: servidor A no abrió el socket" >&2; exit 2
}

start_b() {  # con --allow-network 127.0.0.1 (debe aceptar)
    rm -f "$SOCK_B"
    "$SERVER_BIN" "$SOCK_B" 2 --data-dir "$DATA_B" --tcp-port "$PORT_B" --tcp-bind 127.0.0.1 \
        --allow-network 127.0.0.1 >"$RESULTS_DIR/tc-011-caso-b-server.log" 2>&1 &
    PID_B=$!
    for _ in $(seq 1 50); do [ -S "$SOCK_B" ] && return 0; sleep 0.1; done
    echo "ERROR: servidor B no abrió el socket" >&2; exit 2
}

echo "== TC-011 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"

echo "== Caso A: sin --allow-network (debe rechazar toda conexión TCP)"
start_a
RA=$(timeout 2 "$CLI_BIN" "127.0.0.1:$PORT_A" health 2>&1); RCA=$?
echo "respuesta: $RA (rc=$RCA)"
check "el cliente no recibe respuesta (rc != 0)" test "$RCA" -ne 0
check "el log advierte que --tcp-port está activo sin ninguna red permitida" \
    grep -q "ninguna conexion remota sera aceptada" "$RESULTS_DIR/tc-011-caso-a-server.log"
check "el log registra el rechazo con IP:puerto" \
    grep -q "conexion TCP rechazada (fuera de la allowlist): tcp:127.0.0.1:" "$RESULTS_DIR/tc-011-caso-a-server.log"
kill -9 "$PID_A" 2>/dev/null

echo "== Caso B: con --allow-network 127.0.0.1 (debe aceptar)"
start_b
RB=$(timeout 2 "$CLI_BIN" "127.0.0.1:$PORT_B" health 2>&1); RCB=$?
echo "respuesta: $RB (rc=$RCB)"
check "el cliente recibe respuesta (rc = 0)" test "$RCB" -eq 0
check "la respuesta es un health válido" rcheck "$RB" "d['ok'] is True and 'running' in d"
kill -9 "$PID_B" 2>/dev/null

echo "== Inspección: bind por defecto (RNF-12)"
MAIN_CPP="$(git rev-parse --show-toplevel)/src/server/main.cpp"
check "ServerOptions::tcp_bind por defecto es 127.0.0.1, nunca 0.0.0.0" \
    bash -c "grep 'tcp_bind =' '$MAIN_CPP' | grep -q '127.0.0.1'"

finish_tc TC-011 6
