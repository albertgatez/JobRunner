# Datos de prueba

Los casos de JobRunner no usan archivos de datos fijos: cada script genera lo que necesita al ejecutarse.

- **Comandos de los Jobs:** van escritos en cada script (`echo`, `sleep`, `sh -c '...'`).
- **Tramas inválidas o sobredimensionadas:** las arma `raw_frame()` de `verif/scripts/common.sh` o el Python embebido en cada script.
- **Base de datos:** cada script crea un directorio temporal con `mktemp -d` y lo borra al terminar.

La sección "Datos de prueba" de cada `verif/test-cases/TC-0XX.md` describe los datos de ese caso. Si un caso futuro necesita archivos fijos, van en esta carpeta.
