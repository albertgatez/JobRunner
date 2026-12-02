#!/usr/bin/env bash
# TC-033 — Las pruebas automatizadas se ejecutan con un único comando documentado (RNF-20).
# Uso (desde la raíz, con el proyecto ya compilado en BUILD_DIR): BUILD_DIR=build verif/scripts/tc-033.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-033
OUT="$RESULTS_DIR/tc-033-output.txt"
CLOG="$RESULTS_DIR/tc-033-ctest.txt"
exec > >(tee "$OUT") 2>&1

echo "== TC-033 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
echo "== Paso 1: el comando está documentado en el README"
grep -n "ctest --test-dir build" README.md
check "README.md documenta 'ctest --test-dir build'" grep -q "ctest --test-dir build" README.md

echo "== Paso 2: ejecutar ese único comando"
ctest --test-dir "$BUILD_DIR" --output-on-failure >"$CLOG" 2>&1
RC=$?
tail -3 "$CLOG"
TOTAL=$(grep -oE "out of [0-9]+" "$CLOG" | awk '{print $3}')
check "el comando termina con código 0 ($RC)" test "$RC" -eq 0
check "pasan el 100% de las pruebas (${TOTAL:-0} en total)" grep -q "100% tests passed" "$CLOG"
check "el comando ejecuta todas las pruebas Catch2 (más de 100)" test "${TOTAL:-0}" -gt 100

finish_tc TC-033 4
