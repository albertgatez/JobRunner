#!/usr/bin/env bash
# TC-015 — Ayuda CLI, errores accionables, e instalación por un tercero (RF-17, RNF-21, RNF-23).
# Lo que se puede automatizar en un solo equipo: ayuda de ambos binarios y
# código de salida/mensaje accionable ante una opción inválida. El paso de
# "demo con un tercero" (RNF-23) queda fuera de este script por naturaleza
# (requiere a otra persona) y se documenta como paso manual en el .md.
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-015.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-015
OUT="$RESULTS_DIR/tc-015-output.txt"
exec > >(tee "$OUT") 2>&1

echo "== TC-015 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"

echo "== Paso 1: ayuda de ambos binarios"
"$SERVER_BIN" --help >"$RESULTS_DIR/tc-015-server-help.txt" 2>&1; RC_S=$?
"$CLI_BIN" >"$RESULTS_DIR/tc-015-cli-help.txt" 2>&1; RC_C=$?
check "jobrunner-server --help termina con código 0" test "$RC_S" -eq 0
check "jobrunner-cli sin argumentos muestra ayuda (código != 0)" test "$RC_C" -ne 0
check "la ayuda del servidor documenta --allow-network" grep -q -- "--allow-network" "$RESULTS_DIR/tc-015-server-help.txt"
check "la ayuda del servidor documenta --tcp-port" grep -q -- "--tcp-port" "$RESULTS_DIR/tc-015-server-help.txt"
check "la ayuda del servidor documenta --tcp-bind" grep -q -- "--tcp-bind" "$RESULTS_DIR/tc-015-server-help.txt"
check "la ayuda del servidor documenta --data-dir" grep -q -- "--data-dir" "$RESULTS_DIR/tc-015-server-help.txt"

echo "== Paso 2: opción desconocida -> error accionable"
R=$("$SERVER_BIN" --opcion-invalida 2>&1); RC=$?
echo "$R"
check "una opción inválida termina con código != 0" test "$RC" -ne 0
check "el mensaje señala la opción inválida" bash -c "echo \"\$0\" | grep -qi 'opcion-invalida\|opción inválida\|desconocid\|unknown'" "$R"
check "el mensaje remite a --help" bash -c "echo \"\$0\" | grep -qi -- '--help'" "$R"

echo "== Paso 3 (manual, no automatizable aquí): demo con un tercero (RNF-23)"
echo "Pendiente: pedir a alguien ajeno a #64-71 que, solo con el README y --help,"
echo "compile, inicie el servidor, envíe un submit y consulte su status."

finish_tc TC-015 9
