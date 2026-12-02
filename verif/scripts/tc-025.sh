#!/usr/bin/env bash
# TC-025 — Los Jobs corren en procesos separados sin bloquear nuevas solicitudes (RF-04).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-025.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-025; SOCK="/tmp/jobrunner-tc025.sock"
OUT="$RESULTS_DIR/tc-025-output.txt"
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

# ms <comando...>: ejecuta el comando y deja en MS los milisegundos que tardó.
ms() {
    local t0 t1
    t0=$(date +%s%N); "$@" >/dev/null 2>&1; t1=$(date +%s%N)
    MS=$(( (t1 - t0) / 1000000 ))
}

echo "== TC-025 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start_tc paso1 3 || exit 2

echo "== Paso 1: tres Jobs ocupan los tres cupos (uno consume CPU sin parar)"
B=$(submit_id sh -c 'while :; do :; done')
S1=$(submit_id sleep 20); S2=$(submit_id sleep 21)
sleep 0.5
echo "ids: cpu=$B sleep20=$S1 sleep21=$S2"
ps --ppid "$SERVER_PID" -o pid=,pgid=,ppid=,cmd= | tee "$RESULTS_DIR/tc-025-procesos.txt"
NKIDS=$(ps --ppid "$SERVER_PID" -o pid= | wc -l)
check "los 3 Jobs están RUNNING" lcheck "sum(j['state']=='RUNNING' for j in jobs)==3"
check "hay 3 procesos hijos distintos del servidor ($NKIDS)" test "$NKIDS" -eq 3
check "cada Job es líder de su propio grupo de procesos (pgid = pid)" \
    bash -c "ps --ppid $SERVER_PID -o pid=,pgid= | awk '\$1!=\$2{exit 1}'"

echo "== Paso 2: con los cupos llenos, el servidor sigue respondiendo de inmediato"
ms cli submit sleep 22; T_SUBMIT=$MS
Q=$(cli list QUEUED | python3 -c 'import sys,json; print(len(json.load(sys.stdin)["jobs"]))')
ms cli status "$S1"; T_STATUS=$MS
ms cli list;         T_LIST=$MS
ms cli health;       T_HEALTH=$MS
echo "tiempos con 3 Jobs corriendo: submit=${T_SUBMIT} ms, status=${T_STATUS} ms, list=${T_LIST} ms, health=${T_HEALTH} ms" \
    | tee "$RESULTS_DIR/tc-025-tiempos.txt"
check "un submit nuevo se acepta y queda QUEUED" test "$Q" -eq 1
check "submit, status, list y health responden en menos de 1000 ms" \
    bash -c "[ $T_SUBMIT -lt 1000 ] && [ $T_STATUS -lt 1000 ] && [ $T_LIST -lt 1000 ] && [ $T_HEALTH -lt 1000 ]"

echo "== Paso 3: cancelar el Job de CPU libera el cupo y el servidor sigue atendiendo"
cli cancel "$B" >/dev/null
check "el Job de CPU queda CANCELED" wait_state "$B" CANCELED 3
check "el Job en cola pasa a RUNNING al liberarse el cupo" lcheck "sum(j['state']=='RUNNING' for j in jobs)==3 and not any(j['state']=='QUEUED' for j in jobs)"
check "el servidor sigue vivo" server_alive

finish_tc TC-025 8
