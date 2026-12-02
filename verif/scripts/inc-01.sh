#!/usr/bin/env bash
# INC-01 — Prueba de regresión: un Job que termina mientras el servidor está
# suspendido queda zombie, y al reanudar el servidor lo recoge y lo marca
# SUCCEEDED (RF-29, RNF-30).
# Uso (desde la raíz): BUILD_DIR=build bash verif/scripts/inc-01.sh
source "$(dirname "$0")/common.sh"
TC_NAME=inc-01; SOCK="/tmp/jobrunner-inc01.sock"
OUT="$RESULTS_DIR/inc-01-output.txt"
exec > >(tee "$OUT") 2>&1
trap 'kill -CONT "$SERVER_PID" 2>/dev/null; cleanup_tc' EXIT

state_of() { ps -o stat= -p "$1" 2>/dev/null | tr -d ' '; }

echo "== INC-01 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start_tc paso1 3 || exit 2

echo "== Paso 1: un Job corto en ejecución"
ID=$(submit_id sleep 1); sleep 0.3
JP=$(job_pid "sleep 1")
echo "job=$ID pid=$JP estado=$(state_of "$JP")"
check "el Job está RUNNING con su proceso vivo" bash -c "[ '$(field "$ID" state)' = RUNNING ] && kill -0 $JP"

echo "== Paso 2: suspender el servidor (SIGSTOP) mientras el Job termina"
kill -STOP "$SERVER_PID"; sleep 1.5
SST=$(state_of "$SERVER_PID"); JST=$(state_of "$JP")
echo "servidor: $SST | Job: $JST"
check "con el servidor suspendido, el Job terminado queda zombie (Z)" bash -c "[[ '$JST' == Z* ]]"

echo "== Paso 3: reanudar el servidor (SIGCONT)"
kill -CONT "$SERVER_PID"; sleep 0.5
check "al reanudar, el servidor recoge al zombie (el proceso ya no existe)" pid_gone "$JP" 2
check "el Job queda SUCCEEDED con exit_code 0" jcheck "$ID" "j['state']=='SUCCEEDED' and j.get('exit_code')==0"
check "el servidor sigue atendiendo" server_alive

# Informativo (INC-01, "Pendiente relacionado"): finished_at marca cuándo se
# recogió al hijo, no cuándo terminó; con la suspensión, la duración aparente
# es mayor que la real (1 s).
python3 - "$(cli status "$ID")" <<'PY'
import json, sys
from datetime import datetime
j = json.loads(sys.argv[1])["job"]
p = lambda s: datetime.strptime(s, "%Y-%m-%dT%H:%M:%S.%fZ")
print(f"duración registrada de sleep 1: {(p(j['finished_at']) - p(j['started_at'])).total_seconds():.2f} s (informativo)")
PY

finish_tc INC-01 5
