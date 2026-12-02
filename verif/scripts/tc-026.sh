#!/usr/bin/env bash
# TC-026 — Bitácora con marca temporal e id de Job, y correlación solicitud → Job
# (RF-14, RNF-22).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-026.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-026; SOCK="/tmp/jobrunner-tc026.sock"
OUT="$RESULTS_DIR/tc-026-output.txt"
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

echo "== TC-026 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start_tc paso1 3 || exit 2

echo "== Paso 1: Jobs que terminan en cada estado"
OK=$(submit_id echo tc026-ok)
KO=$(submit_id sh -c 'exit 3')
CA=$(submit_id sleep 30)
sleep 0.3
cli cancel "$CA" >/dev/null
wait_terminal "$OK" 5; wait_terminal "$KO" 5; wait_state "$CA" CANCELED 3
echo "ids: SUCCEEDED=$OK FAILED=$KO CANCELED=$CA"

echo "== Paso 2: solicitud duplicada y solicitud rechazada"
# La deduplicación es por cliente: el reenvío tiene que ir por la misma
# conexión. Cada ejecución de jobrunner-cli abre una conexión nueva, así que
# aquí se envían las dos solicitudes desde un solo socket.
read -r D1 D2 < <(python3 - "$SOCK" <<'PY'
import json, socket, struct, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.settimeout(5); s.connect(sys.argv[1])
def call(req):
    body = json.dumps(req).encode(); s.sendall(struct.pack(">I", len(body)) + body)
    n = struct.unpack(">I", s.recv(4))[0]; data = b""
    while len(data) < n: data += s.recv(n - len(data))
    return data.decode()
req = {"op": "submit", "command": "sleep", "args": ["9"], "version": 1}
print(call(req), call(req))
PY
)
echo "primer envío: $D1"; echo "reenvío: $D2"
DUP=$(printf '%s' "$D1" | python3 -c 'import sys,json; print(json.load(sys.stdin)["job_id"])')
R=$(raw_frame '{"op":"list","version":99}'); echo "versión incorrecta: $R"
sleep 0.3
stop_tc
echo "--- bitácora ---"; cat "$LOG"; echo "----------------"

has() { grep -qE "$1" "$LOG"; }

echo "== Paso 3: formato de cada línea"
check "toda línea empieza con marca temporal y nivel" \
    bash -c "! grep -vE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2} \[(INFO|ERROR)\] ' '$LOG' | grep -q ."

echo "== Paso 4: cada Job deja su ciclo de vida con su id (RF-14)"
check "Job $OK: recibido, en ejecución y finalizado con su id" \
    bash -c "grep -q 'job=$OK job recibido: echo' '$LOG' && grep -q 'job=$OK job en ejecucion (pid' '$LOG' && grep -q 'job=$OK job finalizado (codigo 0)' '$LOG'"
check "Job $KO (FAILED): el código de salida 3 queda en la bitácora" has "job=$KO job finalizado \(codigo 3\)"
check "los eventos del Job $OK aparecen en orden (recibido < ejecución < finalizado)" bash -c "
    a=\$(grep -n 'job=$OK job recibido' '$LOG' | cut -d: -f1)
    b=\$(grep -n 'job=$OK job en ejecucion' '$LOG' | cut -d: -f1)
    c=\$(grep -n 'job=$OK job finalizado' '$LOG' | cut -d: -f1)
    [ \"\$a\" -lt \"\$b\" ] && [ \"\$b\" -lt \"\$c\" ]"
check "la cancelación del Job $CA queda registrada con su id" has "job=$CA .*cancel"

echo "== Paso 5: correlación solicitud → Job (RNF-22)"
check "el reenvío devuelve el mismo Job marcado como duplicado" \
    rcheck "$D2" "d['ok'] is True and d['was_duplicate'] is True and d['job_id']==$DUP"
check "la bitácora asocia el reenvío con el Job $DUP" has "job=$DUP solicitud duplicada detectada"
check "la solicitud rechazada queda registrada con su origen" has "solicitud rechazada: version de protocolo no soportada \(cliente: "

finish_tc TC-026 8
