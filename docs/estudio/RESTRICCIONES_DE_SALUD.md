# `goal_text`, `health_notes` y restricciones de salud en texto libre

Fecha: 16/12/2026. Revisión de Mobile (`develop` `99e197b`) y del Backend en modo de solo lectura (`develop`
`36a34d2`, `main` `27800dc`). **No cambia el contrato con el Backend**: lo que requiere cambios allí queda como
propuesta para acordar.

Contexto: el Backend prepara la retirada de `goal_text` y `health_notes` del contexto que envía a Replicate.

## 1. Cómo los presenta Mobile hoy

| Campo | Dónde se pide | Validación | Dónde se vuelve a mostrar | Texto que acompaña |
|---|---|---|---|---|
| `goalText` | Perfil, paso 1 («Cuéntanos qué quieres lograr»), debajo de las cuatro metas | **Obligatorio**, ≤ 500 (igual que el `@NotBlank` del Backend) | Revisión del perfil («Objetivo: meta · texto») y primera línea de «Mi cuenta» | Ninguno |
| `healthNotes` | Perfil, paso 5 («Notas de salud (opcional)»), debajo de los cinco interruptores de movimientos | Opcional, ≤ 500 | **En ningún sitio**: ni en la revisión del perfil ni en «Mi cuenta» | «Las notas son informativas. Usa los interruptores para excluir movimientos.» |

Código: `lib/features/onboarding/presentation/onboarding_page.dart:153-162, 304, 366, 405-406`;
`lib/features/dashboard/presentation/pages/dashboard_page.dart:1521`; contrato en
`lib/features/onboarding/data/profile_repository.dart:27-37` y `docs/validacion/COMPATIBILIDAD_PERFIL_V55.md`.

El perfil no se puede cambiar durante el estudio, así que lo escrito ahí queda fijo.

## 2. Qué hace el Backend con ellos

| Hecho | Evidencia |
|---|---|
| `health_notes`: «Texto libre. Lo interpreta la IA, no una consulta SQL. No reemplaza evaluación médica.» | `V1__users_and_profiles.sql`, comentario de la columna |
| Ambos viajan solo en `user.goal_text` / `user.health_notes` del prompt | `PlanInputSnapshot.java:59-60, 519` |
| Ningún filtro determinista los lee: el conjunto elegible (`SafetyProfile`, `CatalogEligibilityPolicy`, `ExternalCatalogService`), el validador y la memoria del dolor usan solo campos estructurados | búsqueda de `healthNotes()` en `src/main`: solo perfil, ACL, prompt y copias del perfil |
| Si la IA falla, la semana la hace el **generador de reglas**, que no usa texto libre | `PlanGenerationPipeline.java:35-38, 307-310` |

**Consecuencia:** ya hoy una restricción escrita solo en `health_notes` **no está garantizada**: depende de que el
modelo la interprete, y en las semanas generadas por reglas no se aplica nunca. Al retirar el campo del contexto
de Replicate deja de aplicarse en todos los casos. Lo que sí se aplica siempre es:

- los cinco interruptores (`allowHighImpact`, `allowFloorExercises`, `allowKneelingExercises`,
  `allowHangingExercises`, `allowOverheadExercises`), que «se suman a la política automática; nunca la relajan»;
- los ejercicios bloqueados uno a uno (`blockedExerciseIds`);
- la política por edad (sin impacto desde 60, sin carga axial ni invertidos desde 65, sin suelo desde 70);
- la memoria del dolor: un ejercicio marcado con «Dolor o molestia» queda excluido para esa persona y no caduca
  (`PainMemoryService`).

## 3. Restricciones que hoy solo pueden expresarse en texto libre

| Situación que una persona podría escribir en las notas | ¿Hay control estructurado? | Brecha |
|---|---|---|
| Dolor lumbar, hernia discal, cirugía de columna | **No** declarable. El Backend ya sabe excluir «carga axial», pero **solo por edad (≥ 65)** | Alta |
| Hipertensión, glaucoma, vértigo con la cabeza abajo | **No** declarable. «Invertidos» existe en el Backend, **solo por edad (≥ 65)** | Alta |
| Embarazo o posparto | No | Alta (requiere criterio clínico) |
| Enfermedad cardiaca, dolor en el pecho, mareos o desmayos al esfuerzo | No | **Crítica**: es un criterio de cribado previo, no de selección de ejercicios |
| Rodilla: no puede flexionar a fondo (sentadilla profunda, zancada) | Parcial: «Ejercicios de rodillas» solo cubre apoyar las rodillas | Media |
| Muñeca o mano (flexiones, planchas en apoyo de manos) | No | Media |
| Hombro, salvo brazos sobre la cabeza (press de banca, fondos) | Parcial: «Brazos sobre la cabeza» | Media |
| Equilibrio (ejercicios a una pierna) | No | Media |
| Asma inducida por el ejercicio, intensidad cardiovascular | No | Media |
| Un ejercicio concreto que no quiere o no puede hacer | **Sí**: buscador de ejercicios a bloquear | — |
| Saltos, suelo, rodillas, colgarse, brazos arriba | **Sí**: interruptores | — |

## 4. Propuesta compatible con la seguridad de los participantes

Ninguna de estas medidas cambia hoy el contrato; las fases 2 y 3 requieren acuerdo con el Backend y con el equipo
investigador, y los textos nuevos, aprobación del estudio (igual que `KORA_PAIN_SAFETY_MESSAGE`).

### Fase 1 · Antes de la retirada (Mobile, sin cambio de contrato; texto pendiente de aprobación)

1. **Decir la verdad sobre las notas.** «Las notas son informativas» no basta si nadie las lee. Propuesta de texto
   para aprobar: «Kora no usa estas notas para elegir tus ejercicios. Si algo te impide hacer un movimiento,
   desactívalo arriba o bloquea ese ejercicio. Si tienes una condición de salud, consulta con un profesional antes
   de empezar.»
2. **Mostrar el mensaje de seguridad aprobado** (`KORA_PAIN_SAFETY_MESSAGE`) junto al campo de notas y en la
   revisión del perfil, cuando esté configurado.
3. **Mostrar las notas en la revisión del perfil**, para que la persona vea lo que deja escrito antes de que el
   perfil quede fijo.

### Fase 2 · Restricciones estructuradas (contrato del Backend, aditivo)

Dos permisos nuevos con la misma semántica que V25 (`Boolean`, omitido = puede, «nunca relajan» la política de
edad). El Backend **ya tiene** el filtro y las banderas del catálogo; solo faltan la columna, el campo de la API y
el `OR` con lo declarado:

| Campo propuesto | Interruptor en Mobile (texto para aprobar) | Componente existente |
|---|---|---|
| `allowAxialLoad` | «Peso sobre la espalda o la columna» | `SafetyProfile.excludeAxialLoad` |
| `allowInversion` | «Cabeza por debajo del corazón» | `SafetyProfile.excludeInversion` |

Mobile añadiría dos `SwitchListTile` en el paso 5 y los campos a `createProfileFields` **solo cuando el Backend los
publique** (la prueba `profile_contract_v55_test.dart` fija hoy la lista exacta y fallaría con un campo que el
Backend no acepta). El permiso V55 «apoyo suspendido» sigue el mismo camino.

### Fase 3 · Cribado previo (decisión del protocolo del estudio)

Las condiciones de la fila «crítica» no se resuelven quitando ejercicios: deciden si la persona puede empezar.
Propuesta: un cuestionario de preparación para la actividad física con respuestas sí/no (por ejemplo, el PAR-Q+ o
el que fije el comité), guardado como datos estructurados y con una regla del protocolo para el «sí» (no generar el
plan y pedir valoración profesional). Su contenido, su versión y la conducta ante un «sí» corresponden al equipo
investigador y a la revisión ética, no a Mobile.

### Qué hacer con los campos de texto tras la retirada

- **`health_notes`**: si ningún proceso automático ni ninguna persona del equipo lo va a leer, lo coherente con la
  minimización de datos de salud es **dejar de pedirlo**. Si el equipo decide revisarlo manualmente, la app debe
  decir quién lo lee y cuándo. Mobile puede quitar el campo sin romper el contrato (es opcional), pero lo hará
  solo cuando el Backend y el estudio lo confirmen, porque cambia el registro de datos.
- **`goal_text`**: el Backend lo exige (`@NotBlank`). Mientras lo exija, Mobile debe seguir pidiéndolo. Si deja de
  usarse, conviene que el Backend lo haga opcional y entonces Mobile lo convierta en opcional o lo quite. La meta
  estructurada (`goalType`) sigue siendo la que decide el plan.

## 5. Coordinación con Backend tras M1 y M3

Respuesta de la sesión de Backend (16/12/2026, 15:52 UTC). Son datos del Backend; las decisiones corresponden al
usuario y al estudio.

| Tema | Estado según Backend |
|---|---|
| Dónde están M1 y M3 | PR `Fitsense-Real/Backend#119` (`privacidad/m1-m3-contexto-ia-sin-texto-libre` → `generation`, `4047cd9`), **abierta y sin fusionar**. `develop` (`36a34d2`) y `main` siguen enviando `goal_text` y `health_notes` a la IA hasta que se integre |
| Versión | Generación `GEN-IN-1.14` / prompt `PR-1.8`; adaptación `FIX-IN-1.1` |
| `health_notes` y `goal_text` en la IA | Salen del contexto y quedan en `CLAVES_PROHIBIDAS` de `AiInputAllowlist`: si reaparecen, no se envía nada |
| API del perfil | **Sin cambios** en #119: `goal_text` sigue `@NotBlank` (≤ 500) y `health_notes` opcional (≤ 500). Se guardan y se devuelven al participante. Hacerlos opcionales sería otra decisión y otra PR. **Mobile sigue enviando los 20 campos** |
| `allowAxialLoad` / `allowInversion` | Viables y aditivos (semántica de `Declaradas`: `Boolean`, `null` = permite, OR con la edad). Requieren columnas nuevas (migración coordinada con V66 de `main`) y cambio de contrato. No están en #119; propuestos en el documento de Backend `docs/FitSense/minimizacion/M1_M3_CONTEXTO_IA_SIN_TEXTO_LIBRE.md` §4, pendientes de autorización |
| Política por edad actual | Backend indicó «carga axial ≥ 65; invertidos con suelo ≥ 70». **Discrepancia por confirmar:** en `develop` `36a34d2`, `SafetyProfile.forAgeLevelAndDeclared` excluye los invertidos con `age >= EDAD_SIN_CARGA_AXIAL` (65) y el suelo desde 70. Este documento mantiene 65, que es lo verificado en el código, hasta que Backend aclare si #119 u otra rama lo cambia |
| Cribado previo | Solo propuesta (D-5): PAR-Q+ versionado en `user_consents`. Una respuesta positiva bloquearía la generación hasta que el equipo registre la autorización (D-6); también restricciones por región corporal y un tope de intensidad. Nada implementado; lo decide el estudio o ética |
| Diagnóstico | Coinciden: `health_notes` nunca tuvo efecto determinista; M1 solo quita una influencia blanda de la IA |
| Texto junto a las notas | Backend sugiere añadir «No se usan para generar tu plan». Encaja con la fase 1; queda pendiente de aprobación del estudio, como el resto de textos |

**Secuencia acordada como propuesta** (nada se implementa sin autorización):

1. Fusionar #119 en Backend, decisión del usuario. Mobile no necesita cambios: la API es la misma.
2. Estudio: aprobar el texto de la fase 1, con la frase sugerida por Backend. Mobile lo publica sin tocar el contrato.
3. Usuario y Backend: autorizar o no la migración de `allowAxialLoad`/`allowInversion`. Si se autoriza, Mobile añade los dos interruptores **después** de que el Backend los publique, y actualiza `createProfileFields` y `profile_contract_v55_test.dart` en la misma PR.
4. Estudio y ética: decidir el cribado previo (D-5/D-6) antes de tener participantes.
5. Cualquier cambio de obligatoriedad de `goal_text`/`health_notes`: PR de Backend primero; Mobile lo sigue después.

## 6. Pendiente

| Quién | Qué |
|---|---|
| Equipo investigador | Aprobar (o reescribir) el texto de la fase 1 y los nombres de los interruptores de la fase 2 |
| Equipo investigador / ética | Decidir el cribado previo (fase 3) y qué pasa con lo ya escrito en `health_notes` |
| Backend | Confirmar fecha de la retirada; valorar `allowAxialLoad`/`allowInversion` y `goal_text` opcional |
| Mobile | Implementar cada fase cuando esté aprobada, por PR a `develop` |
