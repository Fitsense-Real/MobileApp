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

Según la sesión de Backend (pruebas de su rama de trabajo, 16/12/2026), **M1** es el prompt `PR-1.7` sin
`goal_text` y **M3** es una lista cerrada de claves enviadas a la IA. Mobile **no** cambia el contrato por su cuenta;
esta es la estrategia propuesta a Backend, en este orden:

| Paso | Quién | Qué | Contrato |
|---|---|---|---|
| 1 | Backend | Confirmar si `health_notes` queda fuera de la lista cerrada de M3 y desde qué versión de prompt | Sin cambio |
| 2 | Backend + Mobile | Acordar qué pasa con `health_notes` y `goal_text` en la API: seguir aceptándolos y guardarlos (Mobile no cambia), o hacerlos opcionales (Mobile los deja opcionales o los quita) | Cambio **aditivo/relajante** acordado; ninguno se elimina sin versión nueva |
| 3 | Estudio | Aprobar el texto veraz junto a las notas (fase 1) | Sin cambio: Mobile puede publicarlo en cuanto esté aprobado |
| 4 | Backend | Valorar `allowAxialLoad` y `allowInversion` (fase 2), con la misma semántica que V25 | Aditivo: campo opcional, omitido = puede |
| 5 | Estudio / ética | Cribado previo (fase 3) para las condiciones que no se resuelven quitando ejercicios | Nuevo recurso, a diseñar con Backend |
| 6 | Backend | Para lo ya escrito en `health_notes` por cuentas existentes: no hay participantes reales todavía; si los hubiera, decidir revisión humana o borrado | Sin cambio de API |

Mientras no se acuerde el paso 2, Mobile sigue enviando exactamente los 20 campos de hoy
(`profile_contract_v55_test.dart` lo fija).

## 6. Pendiente

| Quién | Qué |
|---|---|
| Equipo investigador | Aprobar (o reescribir) el texto de la fase 1 y los nombres de los interruptores de la fase 2 |
| Equipo investigador / ética | Decidir el cribado previo (fase 3) y qué pasa con lo ya escrito en `health_notes` |
| Backend | Confirmar fecha de la retirada; valorar `allowAxialLoad`/`allowInversion` y `goal_text` opcional |
| Mobile | Implementar cada fase cuando esté aprobada, por PR a `develop` |
