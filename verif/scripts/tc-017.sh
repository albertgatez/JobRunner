#!/usr/bin/env bash
# TC-017 — Cancelaciones concurrentes del mismo Job (RF-26, RNF-27).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-017.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-017; SOCK="/tmp/jobrunner-tc017.sock"
OUT="$RESULTS_DIR/tc-017-output.txt"
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

echo "== TC-017 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start_tc paso1 2 || exit 2

echo "== Paso 1: pruebas unitarias [TC-017]"
"$BUILD_DIR/jobrunner_tests" "[TC-017]" | tee "$RESULTS_DIR/ctest-tc017.txt" | tail -4
check "pruebas unitarias [TC-017] en verde" test "${PIPESTATUS[0]}" -eq 0

echo "== Paso 2: dos cancel simultáneos sobre el mismo Job"
ID=$(submit_id sleep 30); echo "job: $ID"
check "el job arrancó (RUNNING)" test "$(field "$ID" state)" = "RUNNING"

OUT1="$RESULTS_DIR/tc-017-cancel1.json"; OUT2="$RESULTS_DIR/tc-017-cancel2.json"
( cli cancel "$ID" >"$OUT1" 2>&1; echo $? >"$OUT1.rc" ) &
P1=$!
( cli cancel "$ID" >"$OUT2" 2>&1; echo $? >"$OUT2.rc" ) &
P2=$!
wait "$P1" "$P2"   # PIDs explícitos: un "wait" a secas también esperaría al servidor en segundo plano
R1=$(cat "$OUT1"); RC1=$(cat "$OUT1.rc")
R2=$(cat "$OUT2"); RC2=$(cat "$OUT2.rc")
echo "cancel A: $R1 (rc=$RC1)"
echo "cancel B: $R2 (rc=$RC2)"
check "la primera respuesta es ok:true" rcheck "$R1" "d['ok'] is True"
check "la segunda respuesta es ok:true" rcheck "$R2" "d['ok'] is True"
check "ambos clientes salieron con rc=0" test "$RC1" -eq 0 -a "$RC2" -eq 0
check "el Job termina en un único estado consistente: CANCELED" test "$(field "$ID" state)" = "CANCELED"

finish_tc TC-017 6
