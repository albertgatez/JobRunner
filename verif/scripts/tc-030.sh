#!/usr/bin/env bash
# TC-030 — Mínimo privilegio y modelo de amenazas documentado (RNF-16).
# Uso (desde la raíz, como usuario normal): BUILD_DIR=build verif/scripts/tc-030.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-030; SOCK="/tmp/jobrunner-tc030.sock"
TCP_PORT=19030
OUT="$RESULTS_DIR/tc-030-output.txt"
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

echo "== TC-030 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"

echo "== Paso 1: el servidor corre como usuario normal y sin TCP por defecto"
start_tc paso1 3 || exit 2
sleep 0.3
SUSER=$(ps -o user= -p "$SERVER_PID" | tr -d ' ')
echo "usuario del servidor: $SUSER"
check "el servidor no corre como root" test "$SUSER" != "root"
check "los binarios no tienen bit setuid ni setgid" \
    bash -c "! stat -c '%A' '$SERVER_BIN' '$CLI_BIN' | grep -q '[sS]'"
check "sin --tcp-port, el servidor no escucha en ningún puerto TCP" \
    bash -c "! ss -ltnp 2>/dev/null | grep -q 'pid=$SERVER_PID,'"

echo "== Paso 2: permisos del socket y de la base"
ls -l "$SOCK" "$DATA_DIR" | tee "$RESULTS_DIR/tc-030-permisos.txt"
check "otros usuarios no pueden escribir en el socket (no pueden conectarse)" \
    bash -c "[ \"\$(stat -c '%A' '$SOCK' | cut -c9)\" = '-' ]"
check "la base no es escribible por otros usuarios" \
    bash -c "[ \"\$(stat -c '%A' '$DATA_DIR/jobrunner.db' | cut -c9)\" = '-' ]"

echo "== Paso 3: el Job corre con el mismo usuario y sin descriptores del servidor"
J=$(submit_id sleep 30); sleep 0.5
JP=$(job_pid "sleep 30")
JUID=$(ps -o uid= -p "$JP" | tr -d ' '); SUID=$(ps -o uid= -p "$SERVER_PID" | tr -d ' ')
ls -l "/proc/$JP/fd" | tee "$RESULTS_DIR/tc-030-fds-del-job.txt"
NSOCK=$(ls -l "/proc/$JP/fd" | grep -c 'socket:')
echo "uid del Job=$JUID uid del servidor=$SUID; sockets heredados por el Job: $NSOCK"
check "el Job corre con el mismo uid que el servidor (sin escalar privilegios)" test "$JUID" = "$SUID"
check "el Job no hereda sockets del servidor ($NSOCK)" test "$NSOCK" -eq 0
cli cancel "$J" >/dev/null
stop_tc

echo "== Paso 4: con --tcp-port y sin --tcp-bind, solo escucha en 127.0.0.1"
rm -f "$SOCK"
"$SERVER_BIN" "$SOCK" 1 --data-dir "$DATA_DIR" --tcp-port "$TCP_PORT" \
    >"$RESULTS_DIR/tc-030-paso4-server.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 1 50); do [ -S "$SOCK" ] && break; sleep 0.1; done
sleep 0.3
ss -ltn "sport = :$TCP_PORT" | tee "$RESULTS_DIR/tc-030-ss.txt"
check "el puerto TCP escucha en 127.0.0.1 y no en 0.0.0.0" \
    bash -c "grep -q '127.0.0.1:$TCP_PORT' '$RESULTS_DIR/tc-030-ss.txt' && ! grep -q '0.0.0.0:$TCP_PORT' '$RESULTS_DIR/tc-030-ss.txt'"
stop_tc

echo "== Paso 5: el modelo de amenazas está documentado"
TM=docs/modelo-de-amenazas.md
check "docs/modelo-de-amenazas.md documenta qué se protege y qué queda fuera de alcance" \
    bash -c "[ -f $TM ] && grep -qi 'qué se protege' $TM && grep -qi 'fuera de alcance' $TM"

finish_tc TC-030 9
