#!/usr/bin/env bash
# Demo RNF-26: dos espacios de red aislados unidos por un enlace veth, como dos
# equipos de la misma LAN (servidor 10.99.0.1, cliente permitido 10.99.0.2,
# cliente no permitido 10.99.0.3). No necesita root: se ejecuta dentro de un
# espacio de nombres de usuario.
# Uso (desde la raíz, con el proyecto compilado en build/):
#   mkdir -p verif/results/<run-id>
#   unshare -rnm --fork bash verif/scripts/demo-rnf26-netns.sh "$PWD" verif/results/<run-id> "$PWD/build"
set -u
REPO="$1"; OUT="$2"; BIN="$3"
cd "$REPO"
D=$(mktemp -d); SOCK="$D/srv.sock"; LOG="$OUT/servidor.log"
ip link set lo up
unshare -n sleep 300 & CLI_NS=$!          # segundo espacio de red: el "equipo cliente"
sleep 0.3
ip link add veth-srv type veth peer name veth-cli
ip link set veth-cli netns "$CLI_NS"
ip addr add 10.99.0.1/24 dev veth-srv; ip link set veth-srv up
nsenter -t "$CLI_NS" -n --preserve-credentials sh -c 'ip link set lo up; ip addr add 10.99.0.2/24 dev veth-cli; ip link set veth-cli up'
# Una tercera IP en el lado del cliente, fuera de la allowlist, para probar el rechazo.
nsenter -t "$CLI_NS" -n --preserve-credentials ip addr add 10.99.0.3/24 dev veth-cli
cli() { nsenter -t "$CLI_NS" -n --preserve-credentials "$BIN/jobrunner-cli" "$@"; }

{
echo "== Demo RNF-26 — $(date -Iseconds) — commit $(git rev-parse --short HEAD)"
echo "== Red del equipo servidor (espacio de red 1)"; ip -4 -br addr
echo "== Red del equipo cliente (espacio de red 2)"; nsenter -t "$CLI_NS" -n --preserve-credentials ip -4 -br addr
echo "== Conectividad cliente -> servidor"; nsenter -t "$CLI_NS" -n --preserve-credentials ping -c1 -W1 10.99.0.1 | grep -E "transmitted"

echo; echo "== Servidor: --tcp-port 9000 --tcp-bind 10.99.0.1 --allow-network 10.99.0.2"
"$BIN/jobrunner-server" "$SOCK" 2 --data-dir "$D" --tcp-port 9000 --tcp-bind 10.99.0.1 --allow-network 10.99.0.2 >"$LOG" 2>&1 &
SRV=$!; sleep 0.7
ss -ltn "sport = :9000"

echo; echo "== Cliente remoto (10.99.0.2): submit, status, health, cancel"
cli 10.99.0.1:9000 submit echo hola-desde-10.99.0.2 | tr -d '\n '; echo "  (rc=$?)"
sleep 0.4
cli 10.99.0.1:9000 status 1 | python3 -c 'import sys,json; j=json.load(sys.stdin)["job"]; print("status 1:", j["state"], "stdout=", repr(j["stdout"]))'
cli 10.99.0.1:9000 submit sleep 60 | tr -d '\n '; echo
sleep 0.3
cli 10.99.0.1:9000 health | tr -d '\n '; echo
cli 10.99.0.1:9000 cancel 2 | tr -d '\n '; echo "  (rc=$?)"
cli 10.99.0.1:9000 status 2 | python3 -c 'import sys,json; print("status 2:", json.load(sys.stdin)["job"]["state"])'

echo; echo "== El mismo Job visto por un cliente local (socket Unix del servidor)"
"$BIN/jobrunner-cli" "$SOCK" list | python3 -c 'import sys,json; print([(j["id"], j["state"]) for j in json.load(sys.stdin)["jobs"]])'

echo; echo "== Cliente desde una IP fuera de la allowlist (10.99.0.3)"
nsenter -t "$CLI_NS" -n --preserve-credentials python3 - <<'PY'
import socket, struct, json
s = socket.socket(); s.settimeout(3); s.bind(("10.99.0.3", 0)); s.connect(("10.99.0.1", 9000))
body = json.dumps({"op": "health", "version": 1}).encode()
s.sendall(struct.pack(">I", len(body)) + body)
try: data = s.recv(4)
except Exception as e: data = repr(e).encode()
print("respuesta recibida:", data if data else "ninguna (el servidor cerró la conexión)")
PY

echo; echo "== El servidor no escucha en 127.0.0.1:9000 (bind solo en 10.99.0.1)"
timeout 3 "$BIN/jobrunner-cli" 127.0.0.1:9000 health 2>&1 | head -1

kill "$SRV"; wait "$SRV"
echo; echo "== Bitácora del servidor"; cat "$LOG"
} 2>&1 | tee "$OUT/demo-rnf26.txt"
kill "$CLI_NS" 2>/dev/null; rm -rf "$D"
