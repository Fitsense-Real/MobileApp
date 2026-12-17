# Pruebas compiladas con `KORA_ENV=production`

**Fecha:** 17/12/2026.

**Base:** `develop` en `3060b92`.

**Corrección independiente** de la propuesta D6. No cambia el código de la app: solo las pruebas y el CI.

## 1. Problema

`flutter test` sin parámetros compila la batería como `generation` en modo depuración (backend local).
Con `--dart-define=KORA_ENV=production`, que es como se compila la versión para participantes, fallaban tres pruebas:

| Prueba | Fallo | Causa |
|---|---|---|
| `backend_alignment_test.dart` › *ApiErrorResource status-specific fallbacks* | Esperaba «No se pudo conectar»; producción dice «No pudimos conectarnos. Revisa tu conexión…» | La prueba fijaba el texto de `generation` en modo depuración, con la pista del puerto 8080. En producción el texto correcto es el otro: `connectionErrorMessage`, `api_error.dart:134` |
| `password_rules_test.dart` › *release builds do not tell participants about port 8080* | `connectionErrorMessage(debug: true)` no contenía `8080` | La función, bien diseñada, solo menciona el puerto en `generation`. La prueba no indicaba el entorno y heredaba el de la compilación |
| `kora_environment_test.dart` › *this test build is generation* | Entorno `production` y no `generation` | La prueba daba por hecho que nunca se pasa `KORA_ENV` |

**Ninguno era un fallo de la app.** Las tres pruebas dependían del entorno por omisión.

Ya fallaban igual en `develop` antes de D6: se comprobó con `git stash` sobre `a421f8c`.

## 2. Corrección

| Prueba | Cambio |
|---|---|
| `backend_alignment_test.dart` | Ante un error de conexión compara con `connectionErrorMessage()` de la propia compilación, sea cual sea su `KORA_ENV` |
| `password_rules_test.dart` | Indica el entorno de forma explícita.<ul><li>Una compilación *release* no menciona el puerto 8080 en ningún entorno: se recorren los tres.</li><li>Prueba nueva: solo `generation` en modo depuración lo menciona; `develop` y `production` en modo depuración no.</li></ul> |
| `kora_environment_test.dart` | Comprueba que el entorno es el `KORA_ENV` con el que se compiló: `generation` si no hay ninguno. Con `production` comprueba además que la URL es `https://api.koralabs.fit/api/v1` |

Lo que cada prueba garantiza se mantiene o se refuerza. No se omite ni se desactiva ninguna.

## 3. CI

| Workflow | Paso nuevo |
|---|---|
| `ci.yml` (cada push y PR) | Tras `flutter test`: `flutter test --dart-define=KORA_ENV=production --dart-define=EXERCISE_MEDIA_LEGACY_SOURCE=false` |
| `kora-produccion-apk.yml`, trabajo `build` (solo `workflow_dispatch` sobre `main`, **no se ejecuta en esta corrección**) | Antes de la compilación definitiva: `flutter test $DEFINES --dart-define=KORA_PLAY_PARAMETERS_CHECK=true`, con los mismos parámetros que la APK |

`KORA_PLAY_PARAMETERS_CHECK=true` hace falta con `$DEFINES` por esto:
- `release_config_test.dart` separa la compilación sin parámetros de la de Play, y activa esta última con esa marca, como hace `tool/release/verificar_parametros_play.sh`.
- Sin la marca, las pruebas de la compilación sin parámetros fallan con los parámetros de Play, por diseño.

## 4. Resultados (local, Flutter 3.50.1)

| Ejecución | Resultado |
|---|---|
| `flutter analyze` | Sin incidencias |
| `flutter test` | 699 pasan, 55 omitidas |
| `flutter test --dart-define=KORA_ENV=production --dart-define=EXERCISE_MEDIA_LEGACY_SOURCE=false` | 702 pasan, 52 omitidas |
| `flutter test $DEFINES --dart-define=KORA_PLAY_PARAMETERS_CHECK=true` (parámetros del workflow) | 706 pasan, 48 omitidas |

## 5. Observación (sin cambios)

En `backend_alignment_test.dart`, algunas pantallas leen el catálogo o el plan con el `dioProvider` global, no con el `FakeBackend` de la prueba.

Con `KORA_ENV=production` el registro muestra `Kora API GET https://api.koralabs.fit/... → 400`. **No son peticiones reales:**
- `testWidgets` sustituye `HttpClient` por un cliente simulado que responde 400 a todo.
- En `generation` ocurre lo mismo con `localhost:8080`.

Se puede sustituir también ese proveedor en esas pruebas, en una corrección aparte, para que el registro quede limpio.
