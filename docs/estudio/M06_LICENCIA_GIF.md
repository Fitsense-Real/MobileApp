# M-06 · Licencia de los GIF de ejercicios: diagnóstico

Fecha: 16/12/2026. Fuentes revisadas en modo de solo lectura: el repositorio `hasaneyldrm/exercises-dataset`
(commit `7455efa`, 16/07/2026: `LICENSE`, `NOTICE.md` y `README.md`), el Backend `Fitsense-Real/Backend`
(`develop` `36a34d2`) y el código de Mobile.

## Resultado

**Kora no tiene hoy un derecho de uso documentado de las animaciones.** Las usa en todas las versiones
mientras no se obtenga ese permiso.

| Pregunta | Respuesta | Evidencia |
|---|---|---|
| ¿De dónde salen los GIF? | Mobile arma `https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/main/videos/<archivo>` a partir del `gifPath` del Backend; la imagen fija sale de `images/` | `lib/features/workouts/presentation/exercise_media.dart:12-28` |
| ¿Qué licencia tiene el dataset? | MIT, **solo** para el código, la estructura de los datos y los textos de las instrucciones | `LICENSE`, párrafo «MEDIA EXCEPTION» |
| ¿Y los GIF e imágenes? | **No son MIT.** Son «© Gym visual (https://gymvisual.com/)» y el autor del dataset los incluye «with the rights holder's written permission» | `LICENSE` y `NOTICE.md` |
| ¿Ese permiso cubre a Kora? | **No.** «Cloning this repository does not grant you any license to the media; obtain your own from Gym visual.» | `LICENSE`, última frase; `NOTICE.md` «Reuse & licensing» |
| Condiciones del permiso del dataset | 180×180 como máximo y la atribución «© Gym visual — https://gymvisual.com/» en **todo** uso | `NOTICE.md` «Terms» |
| ¿Qué dicen los términos de Gym visual? | **No verificado.** `gymvisual.com` no es accesible desde este entorno (host no permitido). El dataset indica que la redistribución requiere un permiso escrito aparte | `NOTICE.md` |
| ¿El Backend aloja los medios? | No. Guarda `gif_path`, `image_path` y `media_attribution` (V2/V9) y Mobile carga los archivos desde GitHub | `Exercise.java:68-73`; `V9__catalog_full.sql` |
| ¿Se entrega la atribución? | Sí: `mediaAttribution` = «© Gym visual — https://gymvisual.com/» en cada ejercicio | fixtures `test/fixtures/o20_demo_kora/*` |

Se suman dos riesgos operativos que ya estaban anotados (V-1 en `docs/preproduccion/04_VISUALIZACION_DE_EJERCICIOS.md`):
el estudio depende de un repositorio personal de terceros, que puede cambiar, renombrarse o retirar los archivos
en cualquier momento, y de `raw.githubusercontent.com`, que no es un servicio de alojamiento para aplicaciones.

## Corregido en esta PR

**La atribución no aparecía en todos los usos.** Solo se veía en la ficha del ejercicio; la tarjeta de la rutina
y la vista ampliada mostraban el GIF sin ella, y eso incumple incluso la condición del dataset.

- `ExerciseMedia` muestra ahora la atribución **por defecto** cada vez que enseña un medio, y no la muestra si no
  hay ninguno (`exercise_media.dart`).
- Prueba nueva: `test/exercise_media_attribution_test.dart` (tarjeta de la rutina con atribución; sin medio, sin
  atribución; con `EXERCISE_MEDIA_LEGACY_SOURCE=false` solo se usan direcciones autorizadas).

Esto **no** resuelve la licencia: solo cumple la condición de atribución mientras se decide.

## Interruptor preparado (sin cambiar el comportamiento)

`EXERCISE_MEDIA_LEGACY_SOURCE=false` ya existía en el código. El flujo de producción lo lee ahora de la variable
opcional `KORA_EXERCISE_MEDIA_LEGACY_SOURCE` del entorno `kora-produccion-firma`:

| Valor | Resultado en la app |
|---|---|
| sin definir (hoy) | Igual que ahora: GIF desde la copia de GitHub. La ejecución avisa «M-06» y lo anota en el resumen |
| `false` | Solo direcciones `https` que entregue el Backend en `gifUrl`/`imageUrl` (hoy no entrega ninguna): cada ejercicio muestra «Este ejercicio no tiene animación disponible.» y el resto de la tarjeta (nombre, series, repeticiones, descanso, instrucciones) funciona igual |

Apagarlo cambia lo que ven los participantes y, por tanto, la intervención: **no se apaga sin decisión del equipo
investigador.**

## Opciones para el equipo (decisión pendiente)

| Opción | Qué requiere | Efecto en Mobile |
|---|---|---|
| A. Licencia propia de Gym visual | Pedir a Gym visual un permiso o licencia escrita para Kora (uso en una app de estudio, número de participantes, resolución, alojamiento). Guardar el documento | Ninguno si el permiso admite cargar desde la copia actual; lo recomendable es alojar los archivos propios (opción C) |
| B. Retirar las animaciones | Decisión metodológica (cambia la intervención) | `KORA_EXERCISE_MEDIA_LEGACY_SOURCE=false`. Sin cambios de código |
| C. Alojamiento propio + URL autorizada | Licencia (A) u otros medios con licencia compatible; un almacenamiento propio; que el Backend entregue `gifUrl`/`imageUrl` `https` (propuesta ya recogida en su `MATRIZ_CONTRATOS_API`, **contrato del Backend**) | Ya soportado: Mobile usa esas direcciones y deja de armar ninguna |
| D. Otros medios con licencia abierta | Elegir un catálogo con licencia compatible y revisar que cada ejercicio coincide con su animación (seguridad: una animación equivocada enseña mal el movimiento) | Igual que C |

**Recomendación:** A + C antes de distribuir a participantes. Si no hay respuesta de Gym visual a tiempo, B es la
única opción que no depende de terceros; debe decidirla el equipo investigador.

## Pendiente

- Leer los términos de Gym visual desde una red que lo permita y archivar el texto vigente con fecha.
- Respuesta escrita de Gym visual (o decisión B/D).
- Si se elige C: cambio de contrato del Backend (`gifUrl`/`imageUrl`), acordado con Backend; Mobile no lo cambia por su cuenta.
- Si se elige B: cuatro pruebas existentes de `exercise_view_test.dart` y `exercise_media_semantics_test.dart` dan por hecho el origen actual y fallan con `--dart-define=EXERCISE_MEDIA_LEGACY_SOURCE=false` (ya fallaban en `develop` `99e197b`; con esta PR se suma «Ver instrucciones», que espera la atribución sin que haya medio). La suite por defecto pasa entera. Habría que adaptarlas en la misma PR que apague el origen.
