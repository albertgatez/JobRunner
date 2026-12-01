#!/usr/bin/env bash
# TC-012 — Delimitación, validación y fragmentación de mensajes; desconexión del
# cliente (RF-21, RF-22, RNF-14, RNF-24). Junto con TC-019, evidencia de cierre del #67.
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-012.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-012; SOCK="/tmp/jobrunner-tc012.sock"
OUT="$RESULTS_DIR/tc-012-output.txt"
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

# Envía un frame byte a byte, con una pequeña pausa entre cada uno (RNF-24).
frag_frame() {
    python3 - "$SOCK" "$1" <<'PY'
import socket, struct, sys, time
sock_path, payload = sys.argv[1], sys.argv[2].encode()
s = socket.socket(socket.AF_UNIX); s.settimeout(5); s.connect(sock_path)
frame = struct.pack(">I", len(payload)) + payload
for b in frame:
    s.sendall(bytes([b]))
    time.sleep(0.001)
hdr = s.recv(4); n = struct.unpack(">I", hdr)[0]
data = b""
while len(data) < n: data += s.recv(n - len(data))
print(data.decode())
PY
}

# Declara un frame de más de kMaxFrameSize (1 MiB) y nunca manda el cuerpo.
# El servidor debe cerrar sin responder nada.
oversized_frame() {
    python3 - "$SOCK" <<'PY'
import socket, struct, sys
sock_path = sys.argv[1]
s = socket.socket(socket.AF_UNIX); s.settimeout(2); s.connect(sock_path)
s.sendall(struct.pack(">I", (1 << 20) + 1))  # kMaxFrameSize + 1
try:
    resp = s.recv(65536)
except socket.timeout:
    resp = b""
print(repr(resp))
PY
}

# Envía solo la mitad de un "submit" y cierra; luego, en OTRA conexión,
# confirma que el servidor sigue vivo y que no quedó ningún Job fantasma.
half_submit_then_list() {
    python3 - "$SOCK" <<'PY'
import socket, struct, sys, time
sock_path = sys.argv[1]
body = b'{"op":"submit","command":"sleep","args":["5"],"version":1}'
frame = struct.pack(">I", len(body)) + body
s = socket.socket(socket.AF_UNIX); s.settimeout(5); s.connect(sock_path)
s.sendall(frame[: 4 + len(body) // 2])
s.close()
time.sleep(0.5)
s2 = socket.socket(socket.AF_UNIX); s2.settimeout(5); s2.connect(sock_path)
body2 = b'{"op":"list","version":1}'
frame2 = struct.pack(">I", len(body2)) + body2
s2.sendall(frame2)
hdr = s2.recv(4); n = struct.unpack(">I", hdr)[0]
data = b""
while len(data) < n: data += s2.recv(n - len(data))
print(data.decode())
PY
}

echo "== TC-012 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start_tc paso1 2 || exit 2

echo "== Caso A: fragmentación byte a byte (RNF-24)"
RA=$(frag_frame '{"op":"list","version":1}'); echo "respuesta: $RA"
check "el servidor reensambla el frame fragmentado" rcheck "$RA" "d['ok'] is True"

echo "== Caso B: frame que declara más de 1 MiB (RNF-14)"
RB=$(oversized_frame); echo "respuesta cruda: $RB"
check "no hay respuesta (la conexión se cierra sin procesar)" test "$RB" = "b''"
check "el servidor sigue vivo tras el frame sobredimensionado" server_alive

echo "== Caso C: desconexión a medias de un submit (RF-21, RF-22)"
RC=$(half_submit_then_list); echo "list tras desconexión a medias: $RC"
check "el segundo cliente recibe una respuesta válida" rcheck "$RC" "d['ok'] is True"
check "no se creó ningún Job a partir de la solicitud truncada" rcheck "$RC" "len(d['jobs'])==0"
check "el servidor sigue vivo tras la desconexión a medias" server_alive

finish_tc TC-012 6
