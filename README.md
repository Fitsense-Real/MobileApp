# Kora · app móvil

App Flutter de Kora, la aplicación de entrenamiento del estudio. Solo admite a participantes del estudio (opción A). Se conecta únicamente al Backend de Kora (Spring Boot); nunca a la base de datos.

## Requisitos

- **Flutter 3.50.1** (Dart 3.14.0). Es la versión que exige la CI.
- **JDK 21** para las compilaciones Android de release; la CI usa JDK 17 para el APK de depuración.
- Un Backend de Kora local para desarrollar (ver [`docs/local-backend.md`](docs/local-backend.md)).

## Entornos y comandos

Cada compilación declara su entorno con `--dart-define=KORA_ENV=…`. Detalle en [`docs/entornos/ENTORNOS.md`](docs/entornos/ENTORNOS.md).

| Entorno | Backend | Comando |
|---|---|---|
| `generation` (local) | Spring Boot local (Neon de desarrollo) | `flutter run` |
| `develop` (pruebas) | `https://kora-backend-staging.onrender.com` (Neon `staging`); app «Kora Staging» (`pe.fit.kora.staging`) | `flutter run --dart-define=KORA_ENV=develop` |
| `production` | `https://api.koralabs.fit` (Railway) | `--dart-define=KORA_ENV=production` |

```bash
flutter pub get
flutter analyze
flutter test
```

En `generation`, sin `API_BASE_URL`, la app usa el Backend local: `10.0.2.2` en el emulador Android y `localhost` en el resto. Ningún entorno usa la URL de otro como respaldo. Una versión release sin `KORA_ENV` no arranca, y `ApiConfig` y Gradle rechazan `localhost` y las redes privadas en release.

## Estructura

| Carpeta | Contenido |
|---|---|
| `lib/app` | Arranque, tema y rutas (`go_router`) |
| `lib/core` | Red (Dio, JWT), configuración de compilación, almacenamiento seguro |
| `lib/features` | Una carpeta por área: `authentication`, `consents`, `onboarding`, `welcome` (Kapi), `plans`, `workouts`, `pain` (O20), `dashboard` (Inicio, Rutinas, Progreso, Perfil), `reminders`, `push`, `help`, `catalog`, `account` (participación y privacidad) |
| `lib/shared` | Tema de Kora, widgets comunes y mascota |
| `test` | Pruebas unitarias y de widgets. `test/live/` contiene pruebas contra un Backend real, que se omiten sin `KORA_LIVE_API_BASE_URL` |
| `tool` | `staging/` (APK y verificación de la versión de pruebas), `beta/` (distribución), `release/` (parámetros de Google Play) y `mascot/` |
| `docs` | Documentación técnica, auditorías y evidencias |

## Participación y privacidad

Se llega desde Perfil → Cuenta → Participación y privacidad, o desde Perfil → Configuración. La pantalla separa dos decisiones:

- **Retirarme del estudio** (`POST /users/me/withdraw`):
  - la cuenta se conserva;
  - se puede seguir usando el plan actual para uso personal;
  - no hay planes nuevos ni adaptaciones;
  - no se borra nada.
- **Eliminar mi cuenta y mis datos personales** (`DELETE /users/me`):
  - pide la contraseña y una confirmación explícita;
  - distingue `DELETED` de `PENDING`;
  - cierra la sesión y borra los datos locales de esa cuenta.

## Distribución (Firebase App Distribution)

Kora **no se publica en Google Play**. Las versiones oficiales se distribuyen con Firebase App Distribution (proyecto `kora-fitpe`) **solo desde `main`**: `develop` no se distribuye por Firebase. Detalle en [`docs/distribucion/APP_DISTRIBUTION_PRODUCCION.md`](docs/distribucion/APP_DISTRIBUTION_PRODUCCION.md).

- **Kora** (`pe.fit.kora`, `KORA_ENV=production`): el flujo `.github/workflows/kora-produccion-apk.yml` se ejecuta solo a mano y sobre `main`. Firma con la clave permanente y verifica paquete, firma, versión y URL. Sube a App Distribution solo tras la aprobación manual del entorno `firebase-produccion`. Pendiente de la clave permanente y de la configuración de GitHub.
- **Kora Staging** (`pe.fit.kora.staging`, `KORA_ENV=develop`): solo se compila en local para las pruebas del equipo (`tool/staging/compilar_apk_staging.sh`); no se distribuye.
- Parámetros de la versión oficial:

| Parámetro (`--dart-define`) | Valor |
|---|---|
| `KORA_ENV` | `production` (Backend fijo: `https://api.koralabs.fit`) |
| `ACCOUNT_DELETION_ENABLED` | `true` |
| `ACCOUNT_DELETION_WEB_URL` | `https://koralabs.fit/eliminar-cuenta.html` |
| `PRIVACY_POLICY_URL` | `https://koralabs.fit/privacidad.html` |

`tool/release/verificar_parametros_play.sh` comprueba esos valores sin compilar. Las protecciones de Gradle siguen activas: HTTPS, sin `localhost` y `KORA_ENV` obligatorio en release.

## Documentación

| Carpeta | Contenido |
|---|---|
| [`docs/entornos/`](docs/entornos) | Los tres entornos (generation, develop y production) |
| [`docs/integracion_final_estudio/`](docs/integracion_final_estudio) | Integración con el Backend, opción A, documentos legales, QA Android y scripts para el teléfono |
| [`docs/cierre_preproduccion/`](docs/cierre_preproduccion) | Cierre de preproducción y matriz de 46 comprobaciones Android (pendientes en un teléfono) |
| [`docs/preparacion_google_play/`](docs/preparacion_google_play), [`docs/distribucion/`](docs/distribucion) | Publicación, firma, eliminación de cuenta y Play Console |
| [`docs/push/`](docs/push) | Notificaciones (Firebase) |
| [`docs/o20/`](docs/o20) | Seguridad por dolor (O20/V65) |
| [`docs/preproduccion/`](docs/preproduccion), [`docs/auditoria_final/`](docs/auditoria_final), [`docs/validacion/`](docs/validacion), [`docs/validacion_android/`](docs/validacion_android) | Auditorías y validaciones anteriores, con su evidencia |
