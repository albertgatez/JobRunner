#!/usr/bin/env bash
# TC-018 — Solicitudes duplicadas o reenviadas (RF-27).
# La deduplicación se detecta por command+args+client_origin (el origen, por
# Unix socket, es "pid:<pid real>" vía SO_PEERCRED), así que las dos
# solicitudes deben viajar por LA MISMA conexión: no sirven dos invocaciones
# separadas del CLI, cada una abre su propio socket y por lo tanto su propio
# origen.
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-018.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-018; SOCK="/tmp/jobrunner-tc018.sock"
OUT="$RESULTS_DIR/tc-018-output.txt"
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

# Envía el mismo "submit" dos veces por la MISMA conexión Unix y escribe
# cada respuesta (una sola línea de JSON) en el archivo indicado.
resend_same_conn() {
    python3 - "$SOCK" "$1" "$2" <<'PY'
import socket, struct, sys
sock_path, f1, f2 = sys.argv[1], sys.argv[2], sys.argv[3]
body = b'{"op":"submit","command":"sleep","args":["10"],"version":1}'
frame = struct.pack(">I", len(body)) + body

def read_reply(s):
    hdr = s.recv(4); n = struct.unpack(">I", hdr)[0]
    data = b""
    while len(data) < n: data += s.recv(n - len(data))
    return data.decode()

s = socket.socket(socket.AF_UNIX); s.settimeout(5); s.connect(sock_path)
s.sendall(frame)
r1 = read_reply(s)
s.sendall(frame)
r2 = read_reply(s)
open(f1, "w").write(r1)
open(f2, "w").write(r2)
PY
}

echo "== TC-018 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start_tc paso1 2 || exit 2

echo "== Paso 1: pruebas unitarias [TC-018]"
"$BUILD_DIR/jobrunner_tests" "[TC-018]" | tee "$RESULTS_DIR/ctest-tc018.txt" | tail -4
check "pruebas unitarias [submit][TC-018] en verde" test "${PIPESTATUS[0]}" -eq 0

echo "== Paso 2: reenvío inmediato del mismo comando por la misma conexión"
F1="$RESULTS_DIR/tc-018-r1.json"; F2="$RESULTS_DIR/tc-018-r2.json"
resend_same_conn "$F1" "$F2"
R1=$(cat "$F1"); R2=$(cat "$F2")
echo "primera solicitud: $R1"
echo "reenvio inmediato: $R2"
check "la primera solicitud se acepta y no es duplicada" rcheck "$R1" "d['ok'] is True and d['was_duplicate'] is False"
check "el reenvío recibe el mismo job_id, marcado was_duplicate:true" \
    rcheck "$R2" "d['ok'] is True and d['was_duplicate'] is True and d['job_id']==$(printf '%s' "$R1" | python3 -c 'import sys,json; print(json.load(sys.stdin)["job_id"])')"

echo "== Paso 3: list no muestra un segundo Job generado por el reenvío"
RL=$(cli list); echo "list: $RL"
check "list muestra un único job" rcheck "$RL" "len(d['jobs'])==1"
check "la bitácora registra la deduplicación" grep -q "solicitud duplicada detectada" "$LOG"

finish_tc TC-018 5
