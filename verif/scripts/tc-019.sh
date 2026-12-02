#!/usr/bin/env bash
# TC-019 — Consistencia de estado ante desconexión durante una solicitud, por
# TCP, después de que la solicitud ya se completó (RF-22, RF-28).
# Junto con TC-012 (desconexión a medias por Unix), es la evidencia de cierre
# del #67.
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-019.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-019; SOCK="/tmp/jobrunner-tc019.sock"
TCP_PORT=19019
OUT="$RESULTS_DIR/tc-019-output.txt"
exec > >(tee "$OUT") 2>&1

DATA_DIR=$(mktemp -d)
cleanup() { kill -9 "$SERVER_PID" 2>/dev/null; rm -rf "$DATA_DIR"; rm -f "$SOCK"; }
trap cleanup EXIT

start() {
    rm -f "$SOCK"
    "$SERVER_BIN" "$SOCK" 2 --data-dir "$DATA_DIR" \
        --tcp-port "$TCP_PORT" --tcp-bind 127.0.0.1 --allow-network 127.0.0.1 \
        >"$RESULTS_DIR/tc-019-server.log" 2>&1 &
    SERVER_PID=$!
    for _ in $(seq 1 50); do [ -S "$SOCK" ] && return 0; sleep 0.1; done
    echo "ERROR: el servidor no abrió el socket" >&2; exit 2
}

# Envía un submit completo por TCP, lee la respuesta, y cierra la conexión
# de inmediato (sin más solicitudes). Escribe la respuesta en el archivo dado.
submit_and_disconnect() {
    python3 - 127.0.0.1 "$TCP_PORT" "$1" <<'PY'
import socket, struct, sys
host, port, outfile = sys.argv[1], int(sys.argv[2]), sys.argv[3]
body = b'{"op":"submit","command":"sleep","args":["3"],"version":1}'
frame = struct.pack(">I", len(body)) + body
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM); s.settimeout(5); s.connect((host, port))
s.sendall(frame)
hdr = s.recv(4); n = struct.unpack(">I", hdr)[0]
data = b""
while len(data) < n: data += s.recv(n - len(data))
s.close()  # cierre abrupto justo después de leer la respuesta
open(outfile, "w").write(data.decode())
PY
}

echo "== TC-019 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start

echo "== Paso 1: submit completo por TCP, luego desconexión inmediata"
F1="$RESULTS_DIR/tc-019-submit.json"
submit_and_disconnect "$F1"
R1=$(cat "$F1"); echo "respuesta del submit: $R1"
ID=$(printf '%s' "$R1" | python3 -c 'import sys,json; print(json.load(sys.stdin)["job_id"])')
check "el submit se aceptó antes de desconectar" rcheck "$R1" "d['ok'] is True"
check "el servidor sigue vivo tras la desconexión abrupta del cliente" server_alive

echo "== Paso 2: el Job sigue su ciclo de vida completo aunque su cliente ya no esté"
wait_terminal "$ID" 5
echo "estado final: $(field "$ID" state)"
check "el Job llega a SUCCEEDED (RUNNING -> SUCCEEDED sin el cliente conectado)" test "$(field "$ID" state)" = "SUCCEEDED"

echo "== Paso 3: un cliente nuevo (otra conexión) consulta el resultado sin problema"
cli_tcp() { timeout 10 "$CLI_BIN" "127.0.0.1:$TCP_PORT" "$@"; }
RS=$(cli_tcp status "$ID"); echo "status por un cliente nuevo: $RS"
check "el cliente nuevo obtiene el estado final sin problema" rcheck "$RS" "d['ok'] is True and d['job']['state']=='SUCCEEDED'"

echo "== Paso 4: la bitácora registra el cierre sin error ni caída"
check "no hay ninguna traza de error o excepción tras la desconexión" \
    bash -c "! grep -qi 'excepcion\|exception\|terminate called\|segmentation' '$RESULTS_DIR/tc-019-server.log'"
check "el servidor sigue vivo al final de la prueba" server_alive

finish_tc TC-019 6
