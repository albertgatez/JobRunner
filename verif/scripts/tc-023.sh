#!/usr/bin/env bash
# TC-023 — Versión de protocolo y rechazo de mensajes incompatibles (RNF-32).
# Usa raw_frame() de common.sh: cada caso es una conexión nueva, así que no
# hay preocupaciones de persistencia de conexión como en TC-018/TC-019.
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-023.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-023; SOCK="/tmp/jobrunner-tc023.sock"
OUT="$RESULTS_DIR/tc-023-output.txt"
exec > >(tee "$OUT") 2>&1
trap cleanup_tc EXIT

echo "== TC-023 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
start_tc paso1 2 || exit 2

echo "== Caso 1: solicitud sin \"version\""
R1=$(raw_frame '{"op":"health"}'); echo "$R1"
check "sin version: se rechaza explícitamente, sin procesar health" \
    rcheck "$R1" "d['ok'] is False and 'version' in d.get('error','').lower()"

echo "== Caso 2: solicitud con version incorrecta (99)"
R2=$(raw_frame '{"op":"health","version":99}'); echo "$R2"
check "version incorrecta: se rechaza explícitamente, sin procesar health" \
    rcheck "$R2" "d['ok'] is False and 'version' in d.get('error','').lower()"

echo "== Caso 3 (control): solicitud con version correcta (1)"
R3=$(raw_frame '{"op":"health","version":1}'); echo "$R3"
check "version correcta: se procesa con normalidad (health real)" \
    rcheck "$R3" "d['ok'] is True and 'running' in d"

echo "== Bitácora: cada rechazo queda registrado"
check "se registró el rechazo del caso 1 (sin version)" \
    test "$(grep -c "solicitud rechazada: version de protocolo no soportada" "$LOG")" -ge 2

finish_tc TC-023 4
