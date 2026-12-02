# INC-05 — `make` fallaba por espacios en el `Makefile`

- Fecha: 2026-10-29
- Síntomas: `make` terminaba con `Makefile:31: *** missing separator.  Stop.`
- Evidencia recolectada (antes de modificar): `make -n` y `git show HEAD:Makefile | sed -n 31p | cat -A` en `ec9e92c`, que muestra espacios al inicio de la línea.
- Hipótesis:
  1. Las reglas usaban espacios en vez de tabuladores. **Confirmada.**
  2. Lo causaron cambios locales de finales de línea. **Descartada:** ya estaba así en el commit.
- Causa raíz: `make` exige un tabulador al inicio de cada comando de una regla.
- Corrección / mitigación / aceptación de riesgo: `403e652` cambió los espacios por tabuladores. Comprobado en el diff, sin ejecutar `make`.
- Verificación en `main` (2026-12-01): al ejecutar `make` sobre `424027f`, los tabuladores ya estaban bien, pero apareció **otro fallo**: el enlace de `jobrunner-server` terminaba con `undefined reference to jobrunner::TcpListener::...` (`rc=2`). El acceso remoto agregó `src/network/tcp_listener.cpp`, y se registró en `CMakeLists.txt` pero no en `SHARED_SRCS` del `Makefile`. Se agregó; `make` compila los dos binarios (`rc=0`) y el servidor generado acepta Jobs por socket Unix y por TCP. La prueba de regresión de INC-01 se ejecutó con esos binarios.
- Prueba de regresión añadida: ejecutar `rm -rf build && make` desde un clon limpio y comprobar que genera `build/jobrunner-cli` y `build/jobrunner-server`. Evidencia antes y después en `verif/results/run-2026-12-01-06/inc-05-make.txt`.
- Lección: el `Makefile` y `CMakeLists.txt` mantienen listas de fuentes por separado; un archivo nuevo en `src/` debe agregarse a los dos. CMake es la construcción oficial (ADR-001) y la que verifican TC-014 y TC-032.
- Estado: CERRADO (2026-12-01)
