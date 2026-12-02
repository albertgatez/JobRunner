# INC-06 — Finales de línea mezclados en el repositorio

- Fecha: 2026-10-29
- Síntomas: `git add --renormalize .` marcó 10 archivos como modificados, con 1035 líneas cambiadas sin diferencias de contenido.
- Evidencia recolectada (antes de modificar): `git diff --cached --stat` y `git ls-files --eol`. En `80cf42d` siguen 9 archivos con CRLF, entre ellos `src/domain/job_manager.hpp` y `.gitignore`.
- Hipótesis:
  1. Los archivos locales tenían CRLF. **Descartada:** no se encontró ninguno.
  2. Estaban versionados con CRLF. **Confirmada.**
- Causa raíz: el repositorio no define una política de finales de línea y el equipo trabaja entre Windows y Linux.
- Corrección / mitigación / aceptación de riesgo:
  - La normalización de octubre se revirtió, y en un solo equipo se configuró `core.autocrlf=input` y `core.eol=lf`, lo que no protegía a los demás.
  - **Corrección (2026-12-01):** se agregó un `.gitattributes` en la raíz con `* text=auto eol=lf`. Así, todo archivo de texto se guarda con LF sin importar el sistema ni la configuración de quien hace el commit. Los `.sh` se fuerzan a LF y los `.png` y `.xlsx` se marcan como binarios.
  - En `424027f` quedaban 6 archivos con CRLF en el índice (`.gitignore`, `src/domain/job_manager.hpp`, dos entradas del registro de IA, `Indicaciones/Seguimiento del proyecto & Github.md` y `project-management/Dependencias_y_Riesgos.md`). Se convirtieron a LF. Se comprobó en un clon que `git add --renormalize .` cambia exactamente esos 6 archivos y que, ignorando los finales de línea, no hay ninguna diferencia de contenido.
- Prueba de regresión añadida: `git ls-files --eol | awk '$1=="i/crlf"'` no debe listar ningún archivo. Evidencia antes y después en `verif/results/run-2026-12-01-06/inc-06-finales-de-linea.txt`. Al subir el cambio, hacerlo en un commit propio (`git add --renormalize .`) para que el diff de esos 6 archivos no se mezcle con cambios de contenido.
- Estado: CERRADO (2026-12-01)
