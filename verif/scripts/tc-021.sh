#!/usr/bin/env bash
# TC-021 — Escalamiento a SIGKILL si un Job ignora la cancelación normal
# (RF-30). Ya se verifica íntegramente en el paso 6 de tc-005.sh. Este script
# corre tc-005.sh completo y confirma puntualmente las comprobaciones de ese
# paso.
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-021.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-021
OUT="$RESULTS_DIR/tc-021-output.txt"
TC005_OUT="$RESULTS_DIR/tc-021-tc-005-output.txt"
exec > >(tee "$OUT") 2>&1

echo "== TC-021 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
echo "== Ejecutando tc-005.sh (TC-021 es el paso 6 de ese script)"
bash "$(dirname "$0")/tc-005.sh" >"$TC005_OUT" 2>&1
TC005_RC=$?
echo "tc-005.sh terminó con código $TC005_RC (ver $TC005_OUT)"

check "se identificó el proceso del Job que ignora SIGTERM" \
    grep -q "\[OK\]   se identificó el proceso del Job$" "$TC005_OUT"
check "se reporta CANCELED de inmediato (sin esperar el escalamiento)" \
    grep -q "\[OK\]   se reporta CANCELED de inmediato$" "$TC005_OUT"
check "2 s después el grupo sigue vivo (ignoró SIGTERM)" \
    grep -q "\[OK\]   2 s después el grupo sigue vivo (ignoró SIGTERM)" "$TC005_OUT"
check "el escalamiento a SIGKILL ocurre entre 4 y 8 s después del cancel" \
    grep -q "\[OK\]   el escalamiento ocurrió entre 4 y 8 s después del cancel" "$TC005_OUT"
check "la bitácora registra el SIGKILL del Job" \
    grep -q "\[OK\]   la bitácora registra el SIGKILL del Job" "$TC005_OUT"
check "el Job termina en CANCELED, no en un estado intermedio" \
    grep -q "\[OK\]   el Job sigue CANCELED tras el SIGKILL$" "$TC005_OUT"

finish_tc TC-021 6
