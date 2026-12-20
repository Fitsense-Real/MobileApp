# D6-RECONSENTIMIENTO · Nueva versión del consentimiento informado del estudio

**Estado:** este documento es una propuesta técnica para coordinar con Backend y no está implementada.
Con esta PR **no cambia el contrato**: no se añaden campos, endpoints, códigos ni migraciones.
Solo hay un cambio en Mobile, y no depende del contrato: la pantalla de versiones nuevas deja de ser un callejón sin salida (§4).

**Fecha:** 16/12/2026.

**Versiones revisadas:**
- Mobile: `develop` en `4f8243f`.
- Backend (solo lectura): `develop` en `36a34d2`, `generation` en `7de5076` y la rama de la PR Backend#119 en `6dac730`.
- La documentación de consentimientos de Backend está en `generation`. En `develop` y `main` ya no hay carpeta `docs/`.

## 1. Requisitos de la orden

| # | Requisito | Dónde se trata |
|---|---|---|
| Q1 | Revisar qué ocurre cuando se publica una versión nueva del consentimiento del estudio | §2 y §3 |
| Q2 | Coordinar con Backend el contrato de aceptación y el registro de la versión vigente | §5 y §9 |
| Q3 | Diferenciar condiciones, política de privacidad y participación voluntaria en la investigación | §2.3 y §5.1. Pruebas R-03 y R-05 |
| Q4 | No obligar a un participante retirado a reincorporarse | §5.2. Pruebas R-02, R-07 y R-12 |
| Q5 | Mantener accesibles la retirada y la eliminación de cuenta | §4. Pruebas R-06, R-07, R-08 y R-14 |
| Q6 | Propuesta y pruebas antes de cambiar el contrato | Este documento y `test/d6_reconsentimiento_test.dart` |

## 2. Comportamiento actual (verificado en el código)

### 2.1 Backend (`develop` 36a34d2)

| Hecho | Evidencia |
|---|---|
| La versión vigente de cada tipo es el documento `PUBLISHED` cuyo `effective-from` es el más reciente de los que ya empezaron. Publicar la v2 desplaza a la v1 en cuanto llega su fecha | `DocumentosLegales.vigente` (`DocumentosLegales.java:93`) |
| El consentimiento del estudio **solo se acepta al registrarse**. `POST /users/me/consents` con `STUDY_PARTICIPATION` responde 422: «la reincorporación la gestiona el equipo del estudio» | `ConsentimientoService.aceptar` (`ConsentimientoService.java:189-192`) |
| El consentimiento informado cuenta como **válido para recibir planes** si existe una fila `CASILLA_REGISTRO` no retirada. **No se comprueba su versión**: quien aceptó la v1 sigue recibiendo planes después de publicarse la v2 | `consentimientoValido` (`:284`) e `IamContextFacade.consentimientoSuficiente` |
| `users.consent_version` solo se escribe en el alta | `registrarAlta` (`:167-174`) |
| La retirada marca `withdrawn_at` en las filas de estudio y aplica `WithdrawFromStudyCommand`. No existe un camino de reincorporación en la API | `retirar` (`:207`) y `POST /users/me/withdraw` |
| Las condiciones y la privacidad no se retiran. Quien no las acepta deja de usar el servicio eliminando su cuenta | `retirar` y `CONSENTIMIENTO_Y_EDAD.md` §2 (`generation`) |
| `GET /users/me/consents` devuelve `currentVersions`, `approvedDocuments`, `enforcedOnSignup` y `history` | `ConsentsController.EstadoResource` |
| En `user_consents` hay un índice único `(user_id, consent_type, document_version) WHERE withdrawn_at IS NULL`. Una fila nueva con la v2 cabe sin cambiar el esquema | `V63__consentimientos.sql:24` |
| Si la versión cambia durante el registro, el alta se rechaza con 422 `VERSION_NO_VIGENTE` | `vigente()` y `02_CONTRATOS_CONSENTIMIENTOS.md` §3 |

### 2.2 Mobile (`develop` 4f8243f)

| Hecho | Evidencia |
|---|---|
| Solo se piden de nuevo las **condiciones** y la **privacidad** (`pendingDocuments`). La versión nueva del estudio no se pide nunca | `consents_repository.dart:84` y la prueba existente «study participation is never asked here» |
| `AccountSetupPage` envía a `/consentimientos` solo si `pendingDocuments` no está vacío. Si la consulta falla, no se bloquea la cuenta | `account_setup_page.dart:48` |
| Si la versión cambia durante el registro (`VERSION_NO_VIGENTE`), los documentos se vuelven a leer y se piden otra vez | `isOutdatedDocument` y `registration_consents_test.dart` |
| La retirada y la eliminación están en Perfil → «Participación y privacidad», como dos decisiones separadas | `participation_privacy_page.dart` |
| El resumen de Perfil dice «Consentimiento del estudio: aceptado (versión v1)» aunque la vigente sea la v2. No es falso, pero calla que hay una versión nueva | `dashboard_page.dart:1402` |
| **Antes de esta PR**, la pantalla `/consentimientos` no tenía salida: no permitía cerrar sesión, retirarse ni eliminar la cuenta sin aceptar | `consent_page.dart` en 4f8243f |

### 2.3 Tres autorizaciones distintas

Las tres están separadas en el esquema (`consent_type`) y en la app (`ConsentType`).

| Tipo | Naturaleza | Se acepta | Se retira |
|---|---|---|---|
| `TERMS_OF_SERVICE` | Condiciones para usar el servicio | En el alta y, con versión nueva, en `/consentimientos` | No. Para dejar de usar el servicio se elimina la cuenta |
| `PRIVACY_POLICY` | Información sobre el tratamiento. Se registra como `ACEPTACION` o `CONSTANCIA` | Igual que las condiciones | No |
| `STUDY_PARTICIPATION` | Participación **voluntaria** en la investigación | **Solo en el alta** (hoy) | Sí, en cualquier momento. La cuenta se conserva |

## 3. Problemas detectados

| Id | Problema | Gravedad | ¿Requiere contrato? |
|---|---|---|---|
| P1 | Cuando el estudio publica la v2, quien está activo no tiene forma de aceptarla: la API lo rechaza. Los datos recogidos después de la v2 quedan cubiertos solo por la v1 | Alta si el cambio es **sustancial**; nula si es editorial | Sí |
| P2 | No hay ninguna marca que distinga un cambio sustancial, que exige volver a consentir, de uno editorial, que solo se informa | Alta | Sí, en el registro de documentos |
| P3 | La elegibilidad para recibir planes ignora la versión aceptada | Depende de P2 | Sí |
| P4 | `users.consent_version` se queda con la versión del alta | Baja: el historial de `user_consents` es la fuente | Sí, si se mantiene la columna |
| P5 | El resumen de Perfil no avisa de que hay una versión nueva | Baja | No. Se resuelve con `currentVersions` y `approvedDocuments`, pero se hará junto con §5 para usar un solo criterio |
| P6 | `/consentimientos` no tenía salida (Q5) | Media | **No. Se corrige en esta PR (§4)** |

## 4. Cambio incluido en esta PR (sin contrato)

`ConsentPage` muestra, debajo de «Continuar» y también en el estado de error junto a «Reintentar», este texto:

> Si no quieres aceptar estas versiones, no tienes que hacerlo ahora: puedes cerrar sesión. En «Participación y privacidad» puedes retirarte del estudio o eliminar tu cuenta.

Debajo hay dos botones:
- **«Participación y privacidad»** abre la pantalla existente con `push`. Al volver, la persona regresa a `/consentimientos` sin haber aceptado nada.
- **«Cerrar sesión»** cierra la sesión y lleva al acceso.

Qué no cambia:
- No se envía ninguna petición nueva y no se toca el contrato.
- La pantalla sigue sin pedir nunca el consentimiento del estudio.

## 5. Propuesta de contrato (borrador para Backend; **no implementar sin aprobación**)

### 5.1 Principios

1. **Separación:**
   - El reconsentimiento afecta solo a `STUDY_PARTICIPATION`.
   - Las condiciones y la privacidad siguen su flujo actual.
   - Nunca se mezclan en una casilla ni en una petición.
2. **Voluntariedad:** no aceptar la v2 nunca bloquea el acceso a la cuenta, a los datos propios, a la retirada ni a la eliminación.
3. **Sin reincorporación implícita:**
   - Una cuenta retirada no recibe peticiones de reconsentimiento.
   - Aceptar la v2 **no** borra `withdrawn_at`.
   - La reincorporación sigue fuera de la app, en manos del equipo del estudio.
4. **Lo decide el equipo, no la app:**
   - Si un cambio es sustancial lo decide el equipo del estudio o el comité.
   - Backend lo publica como dato y Mobile no lo deduce comparando versiones.

### 5.2 Cambios propuestos en Backend

| # | Cambio | Detalle |
|---|---|---|
| B1 | **Marca por documento** en `fitsense.legal-documents` | `reconsent-required: true/false` (por omisión `false`), solo para `STUDY_PARTICIPATION`. Con `true` exige la referencia de aprobación del comité. Opcional: `reconsent-grace-days`. No necesita migración, porque el registro de documentos está en configuración |
| B2 | **Estado del reconsentimiento** en `GET /users/me/consents` | Campo nuevo `studyReconsent`: `{status, acceptedVersion, currentVersion, requiredSince, deadline}`. `status` toma uno de estos valores:<ul><li>`NOT_APPLICABLE`: no participa o **se retiró**.</li><li>`NOT_REQUIRED`: la versión aceptada es la vigente, o la vigente no exige reconsentimiento.</li><li>`PENDING`: la vigente exige reconsentimiento y no hay fila activa con ella.</li></ul>Es aditivo: las apps anteriores lo ignoran |
| B3 | **Aceptación** | Se permite `POST /users/me/consents` con `{type: STUDY_PARTICIPATION, documentVersion}` **solo** si `studyReconsent.status = PENDING`. Inserta una fila nueva con `affirmative_action = BOTON_RECONSENTIR` (valor nuevo) y `source = APP`. Respuesta 201. Una petición repetida es idempotente, igual que hoy con las condiciones |
| B4 | **Rechazos** (422, código estable en `details[0]`) | <ul><li>`REINCORPORACION_NO_PERMITIDA`: la cuenta está retirada o no participa.</li><li>`RECONSENTIMIENTO_NO_REQUERIDO`: la vigente no lo exige o ya se aceptó.</li><li>`VERSION_NO_VIGENTE` y `DOCUMENTO_NO_PUBLICADO`: igual que hoy.</li></ul>El mensaje actual para el estudio («solo se acepta al registrarse») se sustituye por estos códigos |
| B5 | **Registro de la versión vigente aceptada** | La fila de la v1 **no se modifica ni se retira**: el historial muestra v1 → v2. `consentimientoValido` pasa a exigir, si la vigente tiene `reconsent-required`, una fila activa de esa versión con `CASILLA_REGISTRO` o `BOTON_RECONSENTIR`, una vez vencido el plazo de gracia. `users.consent_version` se actualiza a la v2 en la misma transacción |
| B6 | **Elegibilidad** | Mientras el reconsentimiento esté pendiente y vencido, `PARTICIPACION_NO_VIGENTE` lleva en `details[1]` el motivo `RECONSENTIMIENTO_PENDIENTE`. Así Mobile muestra la pantalla correcta y no la genérica. Qué ocurre con el plan de la semana en curso es la decisión D6-c |
| B7 | **No aceptar** | No hay un endpoint de «rechazo». Quien no quiere la v2 dispone de:<ul><li>la retirada existente (`POST /users/me/withdraw`), que conserva la cuenta;</li><li>la eliminación existente;</li><li>no hacer nada, con las consecuencias de B6.</li></ul> |
| B8 | **Validación al arrancar** | Si una versión con `reconsent-required: true` no tiene referencia de aprobación, Backend falla al arrancar, igual que hoy con los documentos sin aprobación |
| B9 | **Solo con un consentimiento previo válido** (sugerencia 1 de Backend) | `PENDING` solo si la cuenta tiene una fila `CASILLA_REGISTRO` no retirada. Las cuentas con `CASILLA_SIN_VERSION_CONFIRMADA` o `MVP-1.0` reciben `NOT_APPLICABLE`: el reconsentimiento nunca sirve de puerta de inscripción. Qué hacer con ellas lo decide el comité (D6-g) |
| B10 | **Retirada simultánea** (sugerencia 2) | La retirada se comprueba en `users.withdrawn_at`. La fila de `users` se lee `FOR UPDATE` en la misma transacción que la aceptación: una aceptación y una retirada simultáneas no pueden confirmarse las dos |
| B11 | **Versiones saltadas** (sugerencia 3) | Si se pasa de la v1 a la v3, `PENDING` se refiere siempre a la vigente. `requiredSince` es el `effective-from` de la vigente marcada, y `deadline` es `requiredSince` más `reconsent-grace-days` |
| B12 | **Idempotencia bajo concurrencia** | El índice parcial `ux_uc_vigente` la garantiza en la base de datos. Si se viola, se devuelve la fila existente con la misma respuesta, no un 409 del manejador genérico |
| B13 | **Análisis** (sugerencia 4; no afecta a Mobile) | La exportación y la analítica marcan `primary_analysis_eligible=false` en las semanas que empiezan después de `requiredSince`, hasta la aceptación. La semana de la aceptación cuenta como incompleta. Las columnas van al final y no requieren migración. Solo se aplica a versiones con `reconsent-required=true` |

### 5.3 Comportamiento propuesto en Mobile (cuando B1–B6 existan)

| Estado (`studyReconsent.status`) | Retirado | Comportamiento |
|---|---|---|
| campo ausente (Backend anterior) | — | Como hoy. No se pide nada |
| `NOT_APPLICABLE` | sí o no participa | Nada. Ni aviso ni casilla. En Perfil: «Te retiraste del estudio el …», como hoy |
| `NOT_REQUIRED` | no | Nada. En Perfil, si la versión aceptada no es la vigente: «Consentimiento del estudio: aceptaste la versión v1; la vigente (v2) no requiere un nuevo consentimiento» |
| `PENDING` | no | Pantalla propia, separada de `/consentimientos`:<ul><li>Lectura obligatoria del documento.</li><li>Una casilla sin marcar: «Acepto seguir participando con la versión v2 del consentimiento informado».</li><li>Botones «Continuar», **«Retirarme del estudio»** (la retirada existente, con su diálogo), «Decidir más tarde» (solo dentro del plazo) y el acceso a «Participación y privacidad» y a «Cerrar sesión».</li></ul>Nunca se muestra junto a las condiciones o la privacidad, ni en el mismo envío |
| `PENDING` con plazo vencido | no | La misma pantalla, sin «Decidir más tarde». Si un plan se rechaza con `RECONSENTIMIENTO_PENDIENTE`, se explica el motivo; no aparece el texto genérico |

Orden si hay a la vez condiciones o privacidad nuevas y reconsentimiento:
1. Primero `/consentimientos` (condiciones y privacidad).
2. Después el reconsentimiento.

Son dos pantallas con dos decisiones y dos peticiones.

## 6. Pruebas

### 6.1 Incluidas en esta PR (`test/d6_reconsentimiento_test.dart`), con el contrato actual

| Id | Qué garantiza |
|---|---|
| R-01 | Un participante activo con la v1, cuando se publica la v2: la app no le pide nada ni simula una aceptación |
| R-02 | Un participante retirado nunca recibe la petición de aceptar el estudio. Solo se le piden documentos del servicio |
| R-03 | Las condiciones, la privacidad y el estudio son tres autorizaciones que se comparan cada una con su propia versión |
| R-04 | Un consentimiento nuevo del estudio, por sí solo, no detiene la cuenta al iniciar sesión |
| R-05 | Con condiciones nuevas y estudio nuevo, solo aparece una casilla (condiciones), y nunca se envía `STUDY_PARTICIPATION` |
| R-06 | Desde `/consentimientos` se llega a «Participación y privacidad» (retirada y eliminación) y se vuelve sin aceptar nada |
| R-07 | Un participante retirado puede salir cerrando sesión. No se le invita a participar y no se acepta nada |
| R-08 | Si falla la consulta, las salidas siguen junto a «Reintentar» |

También siguen pasando las pruebas existentes de `consents_test.dart`, `account_setup_test.dart` y `registration_consents_test.dart`.

### 6.2 Pendientes del contrato (se escribirán con B1–B6; ninguna se implementa antes)

| Id | Lado | Escenario |
|---|---|---|
| R-09 | Mobile | Si `studyReconsent` falta, el comportamiento es idéntico al de hoy (compatibilidad) |
| R-10 | Mobile | `PENDING`: pantalla propia con la casilla sin marcar; no se puede aceptar sin abrir el documento; el envío lleva la versión exacta |
| R-11 | Mobile | Respuesta `VERSION_NO_VIGENTE` durante el reconsentimiento: se vuelve a leer y se muestra la nueva |
| R-12 | Mobile | `NOT_APPLICABLE` con la cuenta retirada: ninguna pantalla ni aviso de reconsentimiento, ni siquiera con `PENDING` en caché |
| R-13 | Mobile | Respuesta `REINCORPORACION_NO_PERMITIDA`: mensaje y salida, sin reintento |
| R-14 | Mobile | En la pantalla de reconsentimiento, «Retirarme del estudio» usa el flujo existente. La eliminación y el cierre de sesión están accesibles |
| R-15 | Mobile | Condiciones nuevas y reconsentimiento a la vez: dos pantallas en orden y dos peticiones distintas |
| R-16 | Backend | Con la cuenta retirada, `POST` de `STUDY_PARTICIPATION` → 422 `REINCORPORACION_NO_PERMITIDA`, y `withdrawn_at` no cambia |
| R-17 | Backend | Con `PENDING`, `POST` de la v2 → 201: la fila v1 se conserva, `users.consent_version = v2` y la petición es idempotente |
| R-18 | Backend | Elegibilidad: v1 válida antes del plazo; después, `PARTICIPACION_NO_VIGENTE` con el motivo `RECONSENTIMIENTO_PENDIENTE`; la v2 aceptada lo restablece |
| R-19 | Backend | `reconsent-required: true` sin referencia de aprobación → falla al arrancar |
| R-20 | Backend | `NOT_REQUIRED` (cambio editorial): sigue valiendo la v1 y no hay ningún bloqueo |
| R-21 | Backend | Dos `POST` simultáneos de la v2 → una sola fila, y las dos respuestas son correctas |
| R-22 | Backend | Retirada y aceptación simultáneas → nunca quedan confirmadas las dos. La cuenta acaba retirada o con la v2 aceptada, nunca retirada con una aceptación posterior |
| R-23 | Backend | Cuenta con `CASILLA_SIN_VERSION_CONFIRMADA` o `MVP-1.0` → `NOT_APPLICABLE`, y `POST` → `REINCORPORACION_NO_PERMITIDA` |

## 7. Decisiones del equipo del estudio o del comité (no las toma Mobile ni Backend)

| Id | Decisión | Por qué importa |
|---|---|---|
| D6-a | Criterio de cambio sustancial, que exige reconsentir, frente a editorial | Activa la marca B1 |
| D6-b | Plazo de gracia | `deadline` y B6 |
| D6-c | Si, con el plazo vencido, se conserva el plan de la semana en curso o se suspende la generación | B6 |
| D6-d | Si los datos recogidos entre la vigencia de la v2 y la aceptación se pueden analizar | Análisis. `granted_at` lo permite filtrar |
| D6-e | Si se avisa por correo o por notificación push | Mobile no envía notificaciones reales sin autorización |
| D6-f | Texto exacto de la casilla y del aviso | Revisión académica, como el resto de textos del estudio |
| D6-g | Qué hacer con las cuentas sin consentimiento previo válido (`CASILLA_SIN_VERSION_CONFIRMADA`, `MVP-1.0`) | B9 |

## 8. Lo que no cambia

- No se crean ni se modifican endpoints, campos, códigos ni migraciones.
- No se tocan las condiciones ni la privacidad.
- No se pide nada a las cuentas retiradas ni se reincorpora a nadie.
- La retirada y la eliminación siguen accesibles, y ahora también desde `/consentimientos`.

## 9. Coordinación con Backend y con la Landing

### 9.1 Revisión de Backend (17/12/2026; solo información, no implementado)

Backend confirmó la lectura de §2.1 con una prueba de integración temporal: documentos sintéticos CI1 → CI2 y un reloj de prueba.
- `aceptar(STUDY_PARTICIPATION)` responde 422.
- `consentimientoValido` no comprueba la versión.
- `users.consent_version` solo se escribe en el alta.
- No hay forma de reactivar una cuenta retirada.
- La exportación y la analítica no tienen en cuenta la versión del consentimiento.

Conclusiones de la revisión:
- **Compatibilidad:** B1–B8 son compatibles con V63 y con la Opción A, sin migración:
  - `affirmative_action` no tiene `CHECK` y admite `BOTON_RECONSENTIR`.
  - `validar()` ya hace fallar el arranque con un documento sin aprobación.
  - El motivo en `details[1]` es compatible con las versiones anteriores.
- **Nombres:** Backend adopta:
  - el objeto `studyReconsent` en lugar de sus dos campos booleanos;
  - `REINCORPORACION_NO_PERMITIDA` (422) en lugar del 409 que había propuesto;
  - reutilizar `POST /users/me/consents`, que ya tiene el límite por IP y el historial.
- **Sugerencias:** se incorporaron como B9–B13, R-21–R-23 y D6-g.
- **Autorización:** implementarlo en Backend requiere una orden expresa del responsable del proyecto.

### 9.2 Propuesta de la Landing

La sesión de la Landing propuso, condicionado a que Backend acepte el cambio:
- (a) incluir el estudio en `pendingDocuments` comparando la versión aceptada con `currentVersions`;
- (b) mostrar el estudio en `ConsentPage` con una casilla propia y la alternativa «No acepto: retirarme del estudio»;
- (c) pruebas de widget y de integración.

Postura de Mobile:
- **(b) se acepta.** La retirada usa el flujo existente y queda separada de la eliminación de la cuenta.
- **(a) no se acepta.** Mobile no deduce el reconsentimiento comparando versiones: un cambio editorial o una cuenta retirada no deben provocar la petición. Se usa `studyReconsent.status` (B2), que decide Backend con la marca del equipo.
- **Pantalla:** se recomienda una pantalla propia y no la de condiciones y privacidad. Así cada decisión es independiente y se envía por separado.
- **(c) se acepta**, como R-09 a R-15.

### 9.3 Estado (actualizado el 19/12/2026)

Backend implementó el contrato en `generation` (#126, 9bbc1454), **desactivado por defecto**. Mobile lo integra
(§10) **detrás de un interruptor apagado** (`STUDY_RECONSENT_ENABLED=false`): mientras no se autorice la
activación, la app se comporta como en §2.2 con la corrección de §4. Las decisiones D6-a a D6-g siguen
siendo del equipo del estudio.

## 10. Integración en Mobile del contrato de Backend #126

### 10.1 Contrato implementado por Backend (leído en `generation` 9bbc1454)

- `GET /users/me/consents` añade `studyReconsent`: `status` (`NOT_APPLICABLE` | `NOT_REQUIRED` | `PENDING`),
  `acceptedVersion`, `currentVersion`, `requiredSince` (fecha ISO) y `deadline` (fecha ISO o `null`).
- `POST /users/me/consents` con `{documentType: STUDY_PARTICIPATION, documentVersion}` solo con `PENDING`;
  guarda `BOTON_RECONSENTIR`, es idempotente (201 también la segunda vez) y tiene límite por IP.
- 422 con motivo en `details[1]`: `REINCORPORACION_NO_PERMITIDA`, `RECONSENTIMIENTO_NO_REQUERIDO`,
  `VERSION_NO_VIGENTE`, `DOCUMENTO_NO_PUBLICADO`; la generación responde con `RECONSENTIMIENTO_PENDIENTE` (B6).
- T-1: sin días de gracia configurados, el plazo no vence. T-2: versiones saltadas se resuelven con la vigente.

No se encontró ninguna discrepancia que obligue a cambiar el contrato.

### 10.2 Comportamiento en Mobile

| Aspecto | Implementación |
|---|---|
| Interruptor | `StudyConfig.reconsentEnabled` = `--dart-define=STUDY_RECONSENT_ENABLED` (por defecto `false`). El flujo de producción solo lo enciende si la variable `KORA_STUDY_RECONSENT_ENABLED` del entorno vale `true` |
| Quién decide | Solo `studyReconsent.status == PENDING` (con `currentVersion`). Mobile **no** compara versiones |
| Compatibilidad | Sin el campo (Backend anterior, p. ej. Render `develop` sin #126) o con un estado desconocido: equivale a `NOT_APPLICABLE`; nada cambia |
| Pantalla | Propia, `/consentimiento-del-estudio`, después de condiciones y privacidad (R-15). Se llega desde la configuración de la cuenta, el resumen de consentimientos del inicio y el aviso de la generación |
| Aceptación | Casilla sin marcar, habilitada solo tras abrir el documento; un solo envío aunque se toque dos veces |
| Alternativas | «Retirarme del estudio» (con confirmación; flujo existente, separado de la eliminación de la cuenta), «Ahora no» (solo en memoria), «Participación y privacidad» y «Cerrar sesión» |
| Errores | `RECONSENTIMIENTO_NO_REQUERIDO` → continúa; `VERSION_NO_VIGENTE` → recarga la versión; `REINCORPORACION_NO_PERMITIDA` → explica que no se reanuda desde la app; 429 y sin conexión → mensaje y reintento |
| Retirados | Nunca se les pide ni se les reactiva (R-12) |
| Plazo | Se muestra la fecha límite; vencido, la persona puede seguir consultando su cuenta |

### 10.3 Pruebas

`test/d6_reconsent_contract_test.dart` (22 pruebas): C-01 a C-05 (contrato y compatibilidad), R-09 a R-15 y
los errores de §10.2. `test/d6_reconsentimiento_test.dart` (R-01 a R-08) sigue en verde.

### 10.4 Activación (no la hace Mobile)

1. Autorización del responsable del proyecto y decisiones D6-a a D6-g.
2. Backend activa la propiedad en Railway y publica la nueva versión del documento.
3. Administrador: `KORA_STUDY_RECONSENT_ENABLED=true` en `kora-produccion-firma` y nueva versión de la app.

