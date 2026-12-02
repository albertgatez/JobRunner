#!/usr/bin/env bash
# TC-024 — Liberación de recursos bajo carga (RNF-33).
# Dos lotes idénticos de 100 Jobs + 200 conexiones abiertas y cerradas de golpe.
# Mide memoria (VmRSS), descriptores abiertos y procesos hijos del servidor
# antes, entre y después de los lotes, y al final revisa que el cierre no deje
# socket ni procesos.
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-024.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-024; SOCK="/tmp/jobrunner-tc024.sock"
OUT="$RESULTS_DIR/tc-024-output.txt"
MED="$RESULTS_DIR/tc-024-mediciones.txt"
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

# Margen de crecimiento de memoria entre el lote 1 y el lote 2. SQLite usa
# hasta ~2 MiB de caché de páginas por defecto (cache_size = -2000 KiB), así
# que un crecimiento menor a 3 MiB en régimen estable no indica una fuga.
MAX_RSS_GROWTH_KB=3072

echo "== TC-024 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start_tc paso1 3 || exit 2
sleep 0.3

# snap <etiqueta>: guarda "etiqueta rss_kb fds hijos" y lo imprime.
snap() {
    local rss fds kids
    rss=$(awk '/^VmRSS/{print $2}' "/proc/$SERVER_PID/status")
    fds=$(ls "/proc/$SERVER_PID/fd" | wc -l)
    kids=$(ps --ppid "$SERVER_PID" -o pid= | wc -l)
    echo "$1 rss_kb=$rss fds=$fds hijos=$kids" | tee -a "$MED" >&2
    echo "$rss $fds $kids"
}

# lote <n>: 100 Jobs (reintenta si la cola está llena) y 200 conexiones abruptas.
lote() {
    local i R
    for i in $(seq 1 100); do
        while :; do
            R=$(cli submit sh -c "echo lote$1-$i; echo err$1-$i >&2" 2>/dev/null) || true
            rcheck "$R" "d['ok'] is True" && break
            sleep 0.2
        done
    done
    python3 - "$SOCK" <<'PY'
import socket, struct, sys
socks = []
for i in range(200):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.connect(sys.argv[1])
    if i % 2 == 0:
        s.sendall(struct.pack(">I", 100) + b'{"op":"li')   # trama a medias
    socks.append(s)
for s in socks: s.close()
PY
    for i in $(seq 1 300); do
        lcheck "all(j['state'] in ('SUCCEEDED','FAILED','CANCELED') for j in jobs)" && return 0
        sleep 0.2
    done
    return 1
}

echo "== Paso 1: medición inicial"
read -r RSS0 FD0 K0 < <(snap inicial)

echo "== Paso 2: lote 1 (100 Jobs + 200 conexiones abruptas)"
lote 1; sleep 0.5
read -r RSS1 FD1 K1 < <(snap tras-lote-1)
check "tras el lote 1, el servidor tiene los mismos descriptores que al inicio ($FD0 -> $FD1)" test "$FD1" -eq "$FD0"
check "tras el lote 1, no quedan procesos hijos ($K1)" test "$K1" -eq 0

echo "== Paso 3: lote 2 idéntico (régimen estable)"
lote 2; sleep 0.5
read -r RSS2 FD2 K2 < <(snap tras-lote-2)
GROWTH=$((RSS2 - RSS1))
echo "memoria: inicial=${RSS0} KiB, lote 1=${RSS1} KiB, lote 2=${RSS2} KiB (crecimiento entre lotes: ${GROWTH} KiB)"
check "tras el lote 2, los descriptores vuelven al valor inicial ($FD0 -> $FD2)" test "$FD2" -eq "$FD0"
check "tras el lote 2, no quedan procesos hijos ($K2)" test "$K2" -eq 0
check "la memoria no crece más de ${MAX_RSS_GROWTH_KB} KiB entre lotes idénticos (${GROWTH} KiB)" test "$GROWTH" -le "$MAX_RSS_GROWTH_KB"
check "no hay procesos zombie hijos del servidor" bash -c "! ps --ppid $SERVER_PID -o stat= | grep -q Z"
check "los 200 Jobs terminaron SUCCEEDED" lcheck "len(jobs)==200 and all(j['state']=='SUCCEEDED' for j in jobs)"
check "el servidor sigue vivo y atiende tras las conexiones abruptas" bash -c "kill -0 $SERVER_PID && timeout 5 '$CLI_BIN' '$SOCK' health >/dev/null"

echo "== Paso 4: cierre controlado"
stop_tc
check "el servidor cierra con código 0 ($SERVER_RC)" test "$SERVER_RC" -eq 0
check "el socket se eliminó al cerrar" test ! -e "$SOCK"
# El patrón [l]ote evita que pgrep se encuentre a sí mismo en esta línea.
check "no queda ningún proceso de los Jobs" bash -c "! pgrep -f 'echo [l]ote' >/dev/null"

finish_tc TC-024 11
