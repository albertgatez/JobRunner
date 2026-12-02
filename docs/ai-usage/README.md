# Registro de uso de IA

> Política del cliente: el uso de IA está permitido; el resultado generado por
> IA **no es evidencia de competencia**; "lo recomendó la IA" no es una
> justificación técnica. Todo integrante debe poder explicar, revisar,
> modificar, probar y defender cualquier artefacto.
>
> Todo uso relevante de IA se registra aquí con una entrada nueva en
> `entries/`. Las entradas son representativas y deben incluir al menos un
> caso **aceptado tras verificación**, uno **modificado por deficiencia** y
> uno **rechazado con razón técnica**.

## Formato por entrada (`entries/<fecha>-<tema>.md`)

```markdown
# Uso de IA — <fecha> — <tema>

- Instrumento/herramienta: <ej. claude, opencode, copilot>
- Objetivo: <qué se intentaba lograr>
- Resultado recibido: <qué produjo la IA>
- Revisión realizada: <qué se inspeccionó y con qué criterio (tests, lectura, comparación ADR)>
- Cambios aplicados: <qué se corrigió / adaptó>
- Prueba añadida / verificación: <cómo se verificó lo aceptado>
- Aprendizaje: <qué dejó el ejercicio / confirmación o desviación técnica>
- Resultado: ACEPTADO tras verificación | MODIFICADO por deficiencia | RECHAZADO
```

## Entradas

| Fecha | Tema | Resultado |
| --- | --- | --- |
| 2026-10-02 | [Archivo de instrucciones](entries/2026-10-02-instructions-file.md) | ACEPTADO tras verificación |
| 2026-10-02 | [Arquitectura inicial](entries/arquitectura%20inicial.md) | MODIFICADO |
| 2026-10-02 | [Verificación del Avance 1](entries/verificación%20Avance01.md) | MODIFICADO |
| 2026-12-01 | [Corrección de SIGPIPE en las conexiones (DEF-01)](entries/2026-12-01-def01-sigpipe.md) | ACEPTADO tras verificación |
| 2026-12-01 | [Ignorar SIGPIPE en todo el proceso](entries/2026-12-01-sigpipe-sig-ign-rechazado.md) | RECHAZADO |
| 2026-12-01 | [`exit_code` de un Job terminado por señal (DEF-02)](entries/2026-12-01-def02-exit-code.md) | MODIFICADO por deficiencia |
| 2026-12-01 | [Casos TC-024 a TC-034](entries/2026-12-01-tc024-tc034.md) | MODIFICADO por deficiencia |
| 2026-12-01 | [Correcciones de DEF-03, DEF-04 e INC-03 con pruebas de regresión](entries/2026-12-01-def03-def04-inc03.md) | ACEPTADO tras verificación |