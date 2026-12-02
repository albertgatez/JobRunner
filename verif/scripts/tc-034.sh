#!/usr/bin/env bash
# TC-034 — Cada decisión de seguridad, consistencia o recuperación incluye
# análisis de riesgo y prueba asociada (RNF-34).
# Análisis automatizado de los ADR; no arranca el servidor.
# Uso (desde la raíz): verif/scripts/tc-034.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-034
OUT="$RESULTS_DIR/tc-034-output.txt"
TAB="$RESULTS_DIR/tc-034-analisis.txt"
exec > >(tee "$OUT") 2>&1

# ADR que modifican seguridad, consistencia o recuperación.
ADRS="ADR-003 ADR-004 ADR-005 ADR-006 ADR-007 ADR-008 ADR-009"
TEST_REF='TC-0[0-9]{2}|tests/[a-z_/]+\.cpp|verif/scripts/tc-0[0-9]{2}\.sh'

echo "== TC-034 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
SIN_RIESGO=""; SIN_PRUEBA=""
printf "%-9s %-8s %s\n" "ADR" "riesgos" "pruebas citadas" >"$TAB"
for a in $ADRS; do
    f=$(ls docs/decisions/$a-*.md)
    R=$(grep -ciE "riesgo" "$f")
    T=$(grep -oE "$TEST_REF" "$f" | sort -u | tr '\n' ' ')
    printf "%-9s %-8s %s\n" "$a" "$R" "${T:-(ninguna)}" >>"$TAB"
    [ "$R" -gt 0 ] || SIN_RIESGO="$SIN_RIESGO $a"
    [ -n "$T" ] || SIN_PRUEBA="$SIN_PRUEBA $a"
done
cat "$TAB"
echo "ADR sin análisis de riesgo:${SIN_RIESGO:- ninguno}"
echo "ADR sin prueba asociada:${SIN_PRUEBA:- ninguno}"

check "los 7 ADR de seguridad, consistencia o recuperación existen" \
    bash -c "for a in $ADRS; do ls docs/decisions/\$a-*.md >/dev/null 2>&1 || exit 1; done"
check "cada uno documenta riesgos" test -z "$SIN_RIESGO"
check "cada uno cita al menos una prueba (TC-0XX, tests/… o verif/scripts/…)" test -z "$SIN_PRUEBA"
check "los incidentes cerrados incluyen prueba de regresión" \
    bash -c "for f in \$(grep -l 'Estado: CERRADO' docs/incidents/0*.md); do grep -qiE 'Prueba de regresión añadida: *(ninguna|—|-)?\$' \$f && exit 1; done; exit 0"

finish_tc TC-034 4
