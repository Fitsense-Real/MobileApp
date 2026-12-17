# 13 · Integración con el Backend definitivo y preparación de QA Android

Fecha: 28/11/2026. Orden final de Mobile: integración con el Backend definitivo y validación Android.

| | |
|---|---|
| Mobile `generation` de partida | `2eb09200722ca175d83f9ccd7a7d69f92cacf407` (#37 fusionada; CI `verify` en verde) |
| `main` | `3a4e26d1fed5170c6790cd05c9129f58ce88b4d0`, sin cambios |
| Backend `generation` | `a961b4a80b3348c6c7160e1d8478827aa4a3c54c` (#104 Neon por omisión, #105 protección de migraciones) |
| Backend #101, #102 y #103 | **Sin fusionar** el 28/11/2026. Se probaron como candidato local: `a961b4a` más las tres PR (fusión limpia, `c8e1f0b`) |
| Bases | PostgreSQL local, nuevas y aisladas en cada fase. Neon bloqueado en el contenedor de pruebas y sin `DB_PASSWORD` |
| Datos | Solo cuentas `@audit.local`, documentos **sintéticos**, IA apagada (motor de reglas) o un proveedor **simulado** local. Nunca Replicate |

**El SHA definitivo del Backend todavía no existe:** faltan #101–#103. Cuando se fusionen, hay que repetir la fase
con ese SHA. `fase_a.sh <etiqueta> <carpeta del Backend> si` hace todo con un solo comando, también en
[`evidencia/integracion_final/`](evidencia/integracion_final/).

## 1. Integración (16 puntos de la orden)

| # | Punto | `a961b4a` | Candidato | Cómo se comprobó |
|---|---|---|---|---|
| 1 | Registro y consentimientos | ✓ | ✓ | Contrato en vivo 11/11; app web: casillas desmarcadas, el nombre abre el documento sin marcarla, cuenta creada |
| 2 | Inicio de sesión | ✓ | ✓ | Repositorios de la app y app web |
| 3 | Sesión persistente | ✓ | ✓ | El token guardado sigue valiendo al reabrir; en la web, recargar no pide credenciales |
| 4 | Perfil | ✓ | ✓ | Se crea una vez y se lee igual; app web: los 5 pasos |
| 5 | Generación inicial | ✓ | ✓ | `COMPLETED`; en la web, una sola petición de generación |
| 6 | Generación asíncrona | ✓ | ✓ | Operación consultada hasta terminar; repetirla devuelve el mismo plan (sin duplicados) |
| 7 | Adaptación | — | ✓ | Cierre semanal **real** (reloj del Backend adelantado al lunes 07/12; cierre a las 03:00 de Lima): plan nuevo y adaptación legibles en la app |
| 8 | Registro de ejercicios | ✓ | ✓ | D-M1 en vivo; app web: «Marcar varios» y finalizar |
| 9 | Sesiones parciales | ✓ | ✓ | 7 de 8 ejercicios → 87,5 %; ejercicio por tiempo 150/270 s → 55,56 % |
| 10 | Dolor | ✓ | ✓ | O20 en vivo y O20/V65 4/4 |
| 11 | Historial | ✓ | ✓ | `/users/me/plans`, `/plan/adaptations` y limitaciones (P2); Progreso se abre en la web |
| 12 | Adherencia | — | ✓ | Métrica de la semana cerrada: 37,5 % ponderada (1 de 3 sesiones completas, 1 omitida). Sin cambios en las fórmulas |
| 13 | Retirada del estudio | ✓ | ✓ | Sin planes nuevos (tampoco en el cierre semanal); sin plan → 422 `PARTICIPACION_NO_VIGENTE`; retirada **durante** la generación: no se publica y la IA simulada recibe **una** sola llamada |
| 14 | Recuperación de contraseña | ⚠ | ✓ | Ver §3 |
| 15 | Cierre de sesión | ✓ | ✓ | El teléfono se desvincula (1 → 0); en la web, **0** respuestas 401 tras cerrar sesión |
| 16 | Cambio de cuenta | ✓ | ✓ | Cada token ve solo su plan (el ajeno → 404); en la web, la otra cuenta no ve el correo ni los pendientes de la primera |

Evidencia: [`en-vivo-a961b4a.txt`](evidencia/integracion_final/en-vivo-a961b4a.txt),
[`en-vivo-candidato-101-103.txt`](evidencia/integracion_final/en-vivo-candidato-101-103.txt),
[`app-web-a961b4a.txt`](evidencia/integracion_final/app-web-a961b4a.txt),
[`app-web-candidato-101-103.txt`](evidencia/integracion_final/app-web-candidato-101-103.txt),
[`adaptacion-semanal-candidato.txt`](evidencia/integracion_final/adaptacion-semanal-candidato.txt) y
[`retirada-durante-generacion-candidato.txt`](evidencia/integracion_final/retirada-durante-generacion-candidato.txt).

Las pruebas en vivo usan los repositorios **reales** de la app. Archivos: `consentimientos`, `timed_exercise` (D-M1),
`pain_o20`, `push_backend`, `push_generation` y `retirada_durante_generacion`, además de:

- `integracion_final_live_test`, arnés temporal: sesión, perfil, generación, P2, cambio de cuenta, cierre de sesión,
  retirada, errores, recuperación y adaptación;
- una copia temporal de `o20_validacion` que registra sus cuentas como la app (con versiones).

El archivo original de `o20_validacion` es anterior a la opción A y, con la exigencia encendida, el Backend lo rechaza
con 422, como corresponde ([diferencia](evidencia/integracion_final/o20_validacion_opcion_a.diff.txt)). La app web es
la compilación release de `generation` (árbol idéntico a `2eb0920`).

## 2. HTTP 429 (#101)

| | `a961b4a` | Candidato con #101 |
|---|---|---|
| Respuesta | 429, `DEMASIADAS_SOLICITUDES`, `Retry-After: 899` | Igual |
| `Access-Control-Expose-Headers: Retry-After` | No | **Sí**, solo al origen configurado |
| Flutter Web | Mensaje del Backend sin el tiempo ([captura](capturas/integracion_final/a961b4a-F-W8-limite-429.jpg)) | «Podrás intentarlo de nuevo en 15 minutos» ([captura](capturas/integracion_final/cand-F-W8-limite-429.jpg)) |
| Móvil nativo (Dart, sin CORS) | Lee `Retry-After` (contrato I-13 ✓) | Igual |
| Reintentos automáticos | Ninguno: 0 peticiones en 6 s sin que la persona pulse | Ninguno |

Mobile no necesita cambios: el tiempo se muestra cuando llega `Retry-After` y nunca se inventa.

## 3. Recuperación (#102)

| Paso | `a961b4a` | Candidato con #102 |
|---|---|---|
| Pedir un código y luego otro | 202 y 202, códigos distintos | Igual |
| Confirmar con el **primero** | **204: todavía sirve** (defecto del Backend que corrige #102) | 400 «El código no es válido, ya se usó o caducó.» |
| Confirmar con el segundo | 400 (la clave ya había cambiado) | **204** |
| Reutilizar el segundo | 400 | 400 |
| Clave nueva / sesión anterior | 200 / 401 | 200 / 401 |

Se probó con el `AuthRemoteDataSource` de la app. La recuperación real sigue **desactivada** en las compilaciones
normales (solo la compilación de QA la activa, con el código en la consola del Backend de pruebas).

**#103 (ningún error con el id interno):** en `a961b4a`, 1 de 3 errores lo lleva («El usuario 5 ya tiene un perfil…»);
con #103, 0 de 3. Mobile no interpreta esos textos: usa los códigos estables (`details[0]`).

## 4. O20, D-M1, P1 y P2

- **O20/V65:** omisión por dolor, prescripciones bloqueadas (422 `SESION_BLOQUEADA_POR_SEGURIDAD` en vivo y
  retroactivo), identificación con no relacionados, equivalentes y precauciones no reactivables, y reactivación solo
  con confirmación. Iguales en las dos versiones del Backend.
- **D-M1:** un ejercicio por tiempo de 3×90 s cuenta 270 s (100 %), no 90 s (33 %). Una sesión parcial es la media que
  calcula el Backend.
- **P1:** sin conexión, el resultado queda «Pendiente de enviar». **Al cerrar y reabrir Kora sigue ahí**, no se
  reenvía solo y «Reintentar envío» lo envía **una vez** (PUT 200)
  ([captura](capturas/integracion_final/cand-F-W5-pendiente-tras-reabrir.jpg)).
- **P2:** historial de planes, adaptaciones (también tras el cierre semanal real) y limitaciones.

## 5. Defecto encontrado y corregido (QA-1)

**`qa_android/1_backend_de_pruebas.ps1` no arrancaba con el Backend definitivo.** Desde #105, el Backend no migra
ninguna base salvo `fitsense.flyway.migrate=true`. Sobre la base nueva `kora_qa_android` se detenía con
`FLYWAY_PROTEGIDO` (69 migraciones pendientes, 0 tablas) y el paso 1 de la QA nunca empezaba.

- Reproducido con los argumentos exactos del script ([antes y después](evidencia/integracion_final/defecto-qa1-antes-despues.txt)).
- Prueba nueva `test/qa_android_scripts_test.dart` (3): falla con el script anterior y pasa con el corregido.
  También comprueba que solo se usa la base local (nunca la de por omisión, que desde #104 es Neon) y que IA, push y el
  disparo del ciclo siguen apagados.
- Corrección mínima: `--fitsense.flyway.migrate=true` solo para esa base local, con su comentario. Con los argumentos
  extraídos del script corregido, el Backend aplica las 69 migraciones y responde 200.

Además, las filas **A1–A3** de la matriz describían el flujo antiguo de documentos (leer hasta el final, «Leer»). Se
actualizaron al registro actual para que la QA física no dé falsos FALLA.

## 6. QA Android y Firebase

**No se ejecutó ninguna de las 46 comprobaciones físicas.** Ningún teléfono ni ordenador estuvo conectado a esta
sesión, así que no fue posible usar `adb`. Las pruebas web y Dart no sustituyen a la matriz.

Firebase, comprobado contra el Backend con el código real de la app (Firebase y Android simulados):

- registro del token con el permiso concedido;
- aceptar el aviso y luego el permiso de Android;
- «Ahora no»: la generación sigue, sin teléfono vinculado;
- renovación al restaurar la sesión;
- desvinculación al cerrar sesión;
- otra cuenta en el mismo teléfono.

Quedan **pendientes de hacer en un teléfono**:

- el diálogo real de permisos;
- la recepción push real (necesita credenciales y autorización; nunca a participantes);
- la app en segundo plano;
- las notificaciones locales en el dispositivo;
- TalkBack y el texto al 200 %.

Pasos en el PC, con el teléfono por USB o depuración inalámbrica:

1. `adb devices`: el teléfono debe aparecer como `device`.
2. Backend de pruebas: `qa_android/1_backend_de_pruebas.ps1`. Usa la base local nueva `kora_qa_android`; nunca
   Neon.
3. `Invoke-RestMethod http://localhost:8080/api/v1/legal-documents` debe listar los tres documentos sintéticos.
4. `qa_android/2_compilar_qa.ps1 -Telefono <id>`: aplica `adb reverse tcp:8080 tcp:8080` y compila en modo de
   desarrollo. `adb reverse --list` debe mostrar el 8080. En inalámbrico también funciona.
5. Cuentas sintéticas: crear en la app las que pida cada fila, con correo `@audit.local`.
6. Por cada fila de la matriz: `qa_android/3_evidencia.ps1 -Telefono <id> -Fila <N.º>` (captura, logcat, modelo y
   versión de Android).

## 7. Regresión

`flutter analyze`: sin incidencias. `flutter test`: **555 aprobadas · 0 fallidas · 44 omitidas** (552 de
`generation` + las 3 de `qa_android_scripts_test.dart`). Ninguna prueba anterior se modificó ni se eliminó. La
interfaz de términos no se tocó.
