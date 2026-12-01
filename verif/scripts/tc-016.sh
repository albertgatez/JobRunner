#!/usr/bin/env bash
# TC-016 — Cola llena: rechazo explícito al alcanzar el límite (RF-25, RNF-29).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-016.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-016; SOCK="/tmp/jobrunner-tc016.sock"
OUT="$RESULTS_DIR/tc-016-output.txt"
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

echo "== TC-016 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start_tc paso1 1 || exit 2

echo "== Paso 1: 11 jobs (1 corriendo + 10 en cola, max_queue_size por defecto) deben aceptarse"
declare -a IDS=()
for i in $(seq 1 11); do
    R=$(cli submit sleep 30); echo "job $i: $R"
    IDS+=("$(printf '%s' "$R" | python3 -c 'import sys,json; print(json.load(sys.stdin)["job_id"])')")
done
check "los 11 jobs se aceptaron con job_id consecutivo" test "${IDS[*]}" = "1 2 3 4 5 6 7 8 9 10 11"

echo "== Paso 2: el job 12 se rechaza por cola llena"
# jobrunner-cli sale con código 1 cuando ok:false; aquí el rechazo es el
# resultado ESPERADO, así que no debe abortar el script (|| true).
R12=$(cli submit sleep 30) || true
echo "job 12: $R12"
check "el job 12 se rechaza con el mensaje exacto de cola llena" \
    rcheck "$R12" "d=={'ok':False,'error':'cola llena (10 jobs en espera), intenta mas tarde','version':1}"
check "la bitácora registra el rechazo" grep -q "solicitud rechazada: cola llena" "$LOG"

echo "== Paso 3: list sigue mostrando solo 11 jobs"
RL=$(cli list); echo "list: $RL"
check "list no incluye el job rechazado" rcheck "$RL" "len(d['jobs'])==11"

echo "== Paso 4: otras operaciones (status) siguen funcionando con normalidad"
RS=$(cli status 1); echo "status 1: $RS"
check "status responde con normalidad tras el rechazo" rcheck "$RS" "d['ok'] is True and d['job']['id']==1"

finish_tc TC-016 5
