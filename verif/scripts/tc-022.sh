#!/usr/bin/env bash
# TC-022 — Actualizaciones persistentes atómicas y recuperación tras caída
# (RNF-28, RNF-31). Parte A: atomicidad del mutador, cubierta a nivel
# unitario por Catch2 [sqlite][TC-022]. Parte B: recuperación tras kill -9
# con Jobs en distintos estados, ya verificada en el paso 3 de tc-007.sh.
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-022.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-022
OUT="$RESULTS_DIR/tc-022-output.txt"
TC007_OUT="$RESULTS_DIR/tc-022-tc-007-output.txt"
exec > >(tee "$OUT") 2>&1

echo "== TC-022 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"

echo "== Parte A: atomicidad del mutador (unitario)"
"$BUILD_DIR/jobrunner_tests" "[TC-022]" | tee "$RESULTS_DIR/ctest-tc022.txt" | tail -4
check "pruebas unitarias [sqlite][TC-022] en verde (la fila no queda a medio escribir)" \
    test "${PIPESTATUS[0]}" -eq 0

echo "== Parte B: recuperación tras kill -9 (tc-007.sh)"
bash "$(dirname "$0")/tc-007.sh" >"$TC007_OUT" 2>&1
TC007_RC=$?
echo "tc-007.sh terminó con código $TC007_RC (ver $TC007_OUT)"

check "la base no quedó dañada por la caída abrupta (integrity_check)" \
    grep -q "\[OK\]   la base no quedó dañada por la caída (RNF-11, RNF-28)" "$TC007_OUT"
check "los Jobs QUEUED al momento de la caída se reencolan al reiniciar" \
    grep -q "\[OK\]   el Job en cola se reencoló y se ejecuta (RNF-31)" "$TC007_OUT"
check "los Jobs que estaban RUNNING se marcan interrumpidos, nunca como RUNNING fantasma" \
    grep -q "\[OK\]   los 3 Jobs interrumpidos pasan a FAILED con diagnóstico y finished_at (RF-13, RNF-10)" "$TC007_OUT"
check "tras la recuperación, solo el Job reencolado aparece RUNNING" \
    grep -q "\[OK\]   solo el Job reencolado aparece RUNNING" "$TC007_OUT"

finish_tc TC-022 5
