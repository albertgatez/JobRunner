#!/usr/bin/env bash
# TC-032 — Compilar sin advertencias bajo las opciones acordadas (RNF-19).
# Compila desde cero en un directorio temporal con -Werror además de las
# opciones del CMakeLists.txt.
# Uso (desde la raíz): verif/scripts/tc-032.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-032
OUT="$RESULTS_DIR/tc-032-output.txt"
BLOG="$RESULTS_DIR/tc-032-build.log"
exec > >(tee "$OUT") 2>&1

TMP_BUILD=$(mktemp -d)
trap 'rm -rf "$TMP_BUILD"' EXIT

echo "== TC-032 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
echo "== Paso 1: opciones acordadas en CMakeLists.txt"
grep -n "add_compile_options" CMakeLists.txt
check "CMakeLists.txt activa -Wall -Wextra -Wpedantic" \
    grep -qE "add_compile_options\(.*-Wall.*-Wextra.*-Wpedantic" CMakeLists.txt

echo "== Paso 2: build limpio con -Werror"
( cmake -S . -B "$TMP_BUILD" -DCMAKE_CXX_FLAGS=-Werror && cmake --build "$TMP_BUILD" -j4 ) >"$BLOG" 2>&1
RC=$?
NW=$(grep -c "warning:" "$BLOG")
echo "código del build: $RC; advertencias: $NW (ver tc-032-build.log)"
check "el build desde cero con -Werror termina sin errores" test "$RC" -eq 0
check "el build no emite ninguna advertencia" test "$NW" -eq 0
check "se generaron jobrunner-server, jobrunner-cli y jobrunner_tests" \
    test -x "$TMP_BUILD/jobrunner-server" -a -x "$TMP_BUILD/jobrunner-cli" -a -x "$TMP_BUILD/jobrunner_tests"

finish_tc TC-032 4
