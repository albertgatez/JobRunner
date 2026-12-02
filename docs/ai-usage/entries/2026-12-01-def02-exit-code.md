# Uso de IA — 2026-12-01 — `exit_code` de un Job terminado por señal (DEF-02)

- Instrumento/herramienta: Claude (Claude Code)
- Objetivo: Resolver la discrepancia que TC-006 imprimía sin evaluar: un Job terminado por una señal registraba `exit_code` = `-1`, y el manual de usuario dice `null`.
- Resultado recibido: En un primer análisis, la IA la clasificó como una decisión pendiente del equipo ("corregir el código o el manual") y la dejó anotada sin resolver.
- Revisión realizada: Al pedir la corrección, se revisó el modelo del Job en `src/domain/job.hpp`, cuyo comentario dice que `exit_code` solo se llena cuando el proceso sale normalmente. El manual coincide con ese diseño. El `-1` es el marcador interno que usa `PosixProcessLauncher` cuando `WIFEXITED` es falso, y `JobManager::on_child_exit()` lo guardaba sin distinguir. No era una decisión abierta: el código contradecía su propio diseño.
- Cambios aplicados: `JobManager::on_child_exit()` guarda `exit_code` solo si no hubo señal; si la hubo, guarda solo `exit_signal`. Se agregó la aserción a la prueba Catch2 existente (`[lifecycle][TC-003][TC-006]`) y una comprobación nueva en el paso 6 de `tc-006.sh` (17 → 18). Registrado como DEF-02.
- Prueba añadida / verificación: TC-006 pasa 18/18 con la comprobación nueva; la evidencia anterior (`run-2026-12-01-01`, `exit_code` = `-1`) quedó como historial.
- Aprendizaje: Antes de declarar algo como "decisión del equipo", hay que buscar si el diseño ya la tomó (comentarios del modelo, ADR, manual). El primer análisis de la IA fue deficiente por no revisar el modelo de datos.
- Resultado: MODIFICADO por deficiencia
