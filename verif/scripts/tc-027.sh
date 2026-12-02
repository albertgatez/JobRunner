#!/usr/bin/env bash
# TC-027 — Solicitudes que exceden límites se rechazan y se registran (RF-23).
# Límites probados: capacidad de la cola, tamaño máximo de trama (1 MiB) y
# redes permitidas para TCP (--allow-network).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-027.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-027; SOCK="/tmp/jobrunner-tc027.sock"
TCP_PORT=19027
OUT="$RESULTS_DIR/tc-027-output.txt"
LOG="$RESULTS_DIR/tc-027-server.log"
exec > >(tee "$OUT") 2>&1

DATA_DIR=$(mktemp -d)
cleanup() { kill -9 "$SERVER_PID" 2>/dev/null; rm -rf "$DATA_DIR"; rm -f "$SOCK"; }
trap cleanup EXIT

echo "== TC-027 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
# Un cupo de ejecución y TCP abierto solo para 10.0.0.0/8: 127.0.0.1 queda fuera.
rm -f "$SOCK"
"$SERVER_BIN" "$SOCK" 1 --data-dir "$DATA_DIR" \
    --tcp-port "$TCP_PORT" --tcp-bind 127.0.0.1 --allow-network 10.0.0.0/8 >"$LOG" 2>&1 &
SERVER_PID=$!
for _ in $(seq 1 50); do [ -S "$SOCK" ] && break; sleep 0.1; done

echo "== Paso 1: límite de la cola (1 en ejecución + 10 en cola)"
for i in $(seq 1 11); do submit_id sleep "3$i" >/dev/null; done
R=$(cli submit sleep 99) || true; echo "solicitud 12: $R"
check "la solicitud 12 se rechaza por cola llena" rcheck "$R" "d['ok'] is False and 'cola llena' in d['error']"
check "el rechazo por cola llena queda en la bitácora" grep -q "solicitud rechazada: cola llena" "$LOG"

echo "== Paso 2: límite de tamaño de trama (1 MiB)"
python3 - "$SOCK" <<'PY'
import socket, struct, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.settimeout(3); s.connect(sys.argv[1])
s.sendall(struct.pack(">I", (1 << 20) + 1))
try: closed = s.recv(1) == b""
except socket.timeout: closed = False
print("el servidor cerró la conexión:", closed); sys.exit(0 if closed else 1)
PY
FRAME_RC=$?
sleep 0.3
check "la trama de más de 1 MiB se rechaza cerrando la conexión" test "$FRAME_RC" -eq 0
check "el servidor sigue vivo tras la trama gigante" bash -c "kill -0 $SERVER_PID"
check "el rechazo por tamaño de trama queda en la bitácora" grep -qiE "trama|frame|tamano|tamaño" "$LOG"

echo "== Paso 3: conexión TCP desde una red no permitida"
RT=$(timeout 5 "$CLI_BIN" "127.0.0.1:$TCP_PORT" health 2>&1); RCT=$?
echo "cliente TCP (rc=$RCT): $RT"
sleep 0.3
check "la conexión TCP desde 127.0.0.1 no obtiene respuesta válida" test "$RCT" -ne 0
check "el rechazo por red no permitida queda en la bitácora con el origen" \
    grep -q "conexion TCP rechazada (fuera de la allowlist): tcp:127.0.0.1:" "$LOG"

echo "--- bitácora ---"; cat "$LOG"
finish_tc TC-027 7
