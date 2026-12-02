#!/usr/bin/env bash
# TC-028 — 500 registros de Jobs sin pérdida de metadatos, también tras reiniciar (RNF-06).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-028.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-028; SOCK="/tmp/jobrunner-tc028.sock"
OUT="$RESULTS_DIR/tc-028-output.txt"
N=500
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

echo "== TC-028 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"

echo "== Paso 1: prueba Catch2 [RNF-06] (500 registros en SqliteJobStore)"
"$BUILD_DIR/jobrunner_tests" "[RNF-06]" >"$RESULTS_DIR/ctest-tc028.txt" 2>&1
check "la prueba Catch2 [RNF-06] pasa" grep -q "All tests passed" "$RESULTS_DIR/ctest-tc028.txt"

echo "== Paso 2: $N Jobs reales por el CLI (20 cupos; reintenta si la cola está llena)"
start_tc paso2 20 || exit 2
REJ=0
for i in $(seq 1 $N); do
    while :; do
        R=$(cli submit echo "rnf06-$i" 2>/dev/null) || true
        rcheck "$R" "d['ok'] is True" && break
        REJ=$((REJ+1)); sleep 0.1
    done
done
echo "Jobs enviados: $N (reintentos por cola llena: $REJ)"
for _ in $(seq 1 300); do
    lcheck "len(jobs)==$N and all(j['state'] in ('SUCCEEDED','FAILED','CANCELED') for j in jobs)" && break
    sleep 0.2
done
stop_tc
check "el servidor cerró con código 0" test "$SERVER_RC" -eq 0

echo "== Paso 3: reiniciar sobre la misma base y validar cada registro"
start_tc paso3 20 || exit 2
cli list >"$RESULTS_DIR/tc-028-list.json"
python3 - "$RESULTS_DIR/tc-028-list.json" "$N" <<'PY' | tee "$RESULTS_DIR/tc-028-validacion.txt"
import json, sys
jobs = json.load(open(sys.argv[1]))["jobs"]; n = int(sys.argv[2])
problemas = []
ids = sorted(j["id"] for j in jobs)
if ids != list(range(1, n + 1)): problemas.append(f"ids no son 1..{n}")
for j in jobs:
    i = j["id"]; esperado = f"rnf06-{i}"
    if j.get("command") != "echo" or j.get("args") != [esperado]: problemas.append(f"job {i}: comando/args")
    if j.get("state") != "SUCCEEDED" or j.get("exit_code") != 0: problemas.append(f"job {i}: estado/codigo")
    if j.get("stdout") != esperado + "\n" or j.get("stderr") != "": problemas.append(f"job {i}: salida")
    t = [j.get("received_at"), j.get("started_at"), j.get("finished_at")]
    if None in t or not (t[0] <= t[1] <= t[2]): problemas.append(f"job {i}: tiempos")
print(f"registros: {len(jobs)}; con problemas: {len(problemas)}")
for p in problemas[:20]: print("  ", p)
sys.exit(0 if len(jobs) == n and not problemas else 1)
PY
VAL_RC=${PIPESTATUS[0]}
check "tras reiniciar hay $N registros" lcheck "len(jobs)==$N"
check "los $N registros conservan id, comando, argumentos, estado, código, salida y tiempos" test "$VAL_RC" -eq 0
T0=$(date +%s%N); cli status 250 >/dev/null; T1=$(date +%s%N); TS=$(( (T1 - T0) / 1000000 ))
echo "status 250 con $N registros: ${TS} ms"
check "status responde en menos de 1000 ms con $N registros (${TS} ms)" test "$TS" -lt 1000

finish_tc TC-028 5
