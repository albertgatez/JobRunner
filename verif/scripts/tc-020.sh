#!/usr/bin/env bash
# TC-020 — Terminación inesperada del hijo (señal) y liberación sin huérfanos
# (RF-29, RNF-30).
# Este caso ya se verifica íntegramente en el paso 4 de tc-008.sh (un Job que
# se cae solo con SIGSEGV queda FAILED/exit_signal=11, sin huérfanos, y el
# servidor sigue vivo). En vez de duplicar esa lógica, este script corre
# tc-008.sh completo y confirma puntualmente las comprobaciones del paso 4.
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-020.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-020
OUT="$RESULTS_DIR/tc-020-output.txt"
TC008_OUT="$RESULTS_DIR/tc-020-tc-008-output.txt"
exec > >(tee "$OUT") 2>&1

echo "== TC-020 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
echo "== Ejecutando tc-008.sh (TC-020 es el paso 4 de ese script)"
bash "$(dirname "$0")/tc-008.sh" >"$TC008_OUT" 2>&1
TC008_RC=$?
echo "tc-008.sh terminó con código $TC008_RC (ver $TC008_OUT)"
echo "nota: tc-008.sh en conjunto cubre más que TC-020 (pasos 1-3 simulan fallos de"
echo "fork() con prlimit, lo que requiere ejecutarse como usuario no-root para que"
echo "RLIMIT_NPROC se respete; en un entorno root esos pasos pueden fallar sin que"
echo "eso afecte lo que TC-020 realmente verifica: el paso 4). Por eso aquí solo se"
echo "exige el paso 4, no el resultado global del script."

check "el Job SIGSEGV queda FAILED con exit_signal 11" \
    grep -q "\[OK\]   un Job que se cae solo (SIGSEGV) queda FAILED con exit_signal 11" "$TC008_OUT"
check "el servidor sigue vivo tras la terminación por señal" \
    grep -q "\[OK\]   el servidor sigue vivo$" "$TC008_OUT"
check "los demás Jobs no se vieron afectados" \
    grep -q "\[OK\]   A y B siguen RUNNING con el mismo proceso" "$TC008_OUT"

finish_tc TC-020 3
