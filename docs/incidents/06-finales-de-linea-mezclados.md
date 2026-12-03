# INC-06 — Finales de línea mezclados en el repositorio

- Fecha: 2026-10-29
- Síntomas: `git add --renormalize .` marcó 10 archivos como modificados, con 1035 líneas cambiadas sin diferencias de contenido.
- Evidencia recolectada (antes de modificar): `git diff --cached --stat` y `git ls-files --eol`. En `80cf42d` siguen 9 archivos con CRLF, entre ellos `src/domain/job_manager.hpp` y `.gitignore`.
- Hipótesis:
  1. Los archivos locales tenían CRLF. **Descartada:** no se encontró ninguno.
  2. Estaban versionados con CRLF. **Confirmada.**
- Causa raíz: el repositorio no define una política de finales de línea y el equipo trabaja entre Windows y Linux.
- Corrección / mitigación / aceptación de riesgo: la normalización se revirtió. El equipo trabajó con LF como estándar.
- Prueba de regresión añadida: ninguna. 
- Estado: Resuelto.
