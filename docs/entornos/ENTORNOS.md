# Entornos de Kora Mobile

Cada compilación declara su entorno con `--dart-define=KORA_ENV=…` y la app lo comprueba al arrancar (`lib/core/config/kora_environment.dart` y `lib/core/api/api_config.dart`). **El nombre de la rama de Git no decide el entorno.**

| Entorno | Para qué | Backend | Base de datos (detrás del Backend) | App Android |
|---|---|---|---|---|
| `generation` | Desarrollo local, depuración, hot reload | Spring Boot local | Neon de desarrollo | `pe.fit.kora` · «Kora» |
| `develop` | Pruebas desplegadas en emuladores y teléfonos | Backend `develop` en **Render** (HTTPS) | Neon `staging` | `pe.fit.kora.staging` · «Kora Staging», con la banda «PRUEBAS» |
| `production` | Usuarios reales y Google Play | `https://api.koralabs.fit` (Railway) | PostgreSQL de Railway | `pe.fit.kora` · «Kora» |

Mobile **nunca** se conecta a una base de datos: solo al Backend de su entorno.

## Reglas de la URL del Backend (`API_BASE_URL`)

La app añade `/api/v1` si la URL no lo trae y nunca lo duplica: `https://servicio.onrender.com` → `https://servicio.onrender.com/api/v1`.

### `generation`

- La URL es opcional. Sin ella se usa el Backend local: `http://10.0.2.2:8080/api/v1` en el emulador Android y `http://localhost:8080/api/v1` en el resto.
- Se admite cualquier dirección, HTTP incluido (`adb reverse`, red local).
- Sin `KORA_ENV`, una compilación debug o profile es `generation`, como siempre.
- Una versión release nunca es `generation`, salvo una evaluación web local con `ALLOW_INSECURE_API=true`.

### `develop`

- La URL es **obligatoria**: la URL `https://` que asigne Render.
- Se rechazan:
  - HTTP;
  - `localhost`, el emulador y las redes privadas, también en debug;
  - `api.koralabs.fit`, `koralabs.fit` y `www.koralabs.fit`.
- **Sin URL, la app no arranca:** muestra «Kora no está configurada». Nunca usa la de producción ni la local en su lugar.

### `production`

- Usa siempre `https://api.koralabs.fit/api/v1`.
- Cualquier otra URL se rechaza, por ejemplo la de pruebas o una local.

Una versión release **sin `KORA_ENV`**, o con un valor desconocido, no arranca.

## Comandos

**generation**, con el Backend local en marcha:

```bash
flutter run
```

En un teléfono físico por USB:

```bash
adb reverse tcp:8080 tcp:8080
```

```bash
flutter run --dart-define=API_BASE_URL=http://localhost:8080/api/v1
```

**develop**, contra Render, en un emulador o teléfono, con hot reload:

```bash
flutter run --dart-define=KORA_ENV=develop --dart-define=API_BASE_URL=https://<servicio>.onrender.com
```

**APK de pruebas para instalar en teléfonos.** Necesita el SDK de Android; no publica nada:

```bash
KORA_STAGING_API_URL=https://<servicio>.onrender.com tool/staging/compilar_apk_staging.sh
```

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

**Comprobación de la configuración de pruebas**, sin compilar:

```bash
KORA_STAGING_API_URL=https://<servicio>.onrender.com tool/staging/verificar_parametros_staging.sh
```

**production**. Solo cuando se autorice; no se compila ni se publica ahora:

```bash
flutter build appbundle --release --dart-define=KORA_ENV=production --dart-define=ACCOUNT_DELETION_ENABLED=true --dart-define=ACCOUNT_DELETION_WEB_URL=https://koralabs.fit/eliminar-cuenta.html --dart-define=PRIVACY_POLICY_URL=https://koralabs.fit/privacidad.html
```

**Comprobación de la configuración de producción**, sin compilar:

```bash
tool/release/verificar_parametros_play.sh
```

## Protecciones

### Gradle (`android/app/build.gradle.kts`)

Toda versión release declara `KORA_ENV=develop` o `KORA_ENV=production`. Gradle bloquea la compilación en estos casos:

- `develop` sin URL, con HTTP, local o apuntando a producción;
- `develop` enlazando la página de eliminación de koralabs.fit;
- `production` con una URL distinta de `api.koralabs.fit`;
- un AAB de Google Play que no sea `production`.

La CI comprueba estos rechazos y el identificador y el nombre del APK de staging.

### Sesiones aisladas (`lib/core/storage/storage_partition.dart`)

El almacenamiento seguro guarda qué entorno lo escribió. Si una instalación pasa a otro entorno, se borran antes de arrancar:

- el JWT;
- los resultados pendientes de envío;
- los recordatorios, los favoritos y el progreso del recorrido.

Así, un token o un dato de staging nunca llega a producción, ni al revés.

Además, la app de pruebas es otra aplicación (`pe.fit.kora.staging`), y Android mantiene su almacenamiento separado del de Kora.

### Eliminación de cuenta

- La página `https://koralabs.fit/eliminar-cuenta.html` está conectada al Backend de **producción**.
- La versión `develop` nunca la muestra: solo enlazaría una página de pruebas si existiera.
- Mientras no exista, la eliminación se hace dentro de la app, con contraseña, contra el Backend `develop`.

### Notificaciones push

- La versión de pruebas **no inicia Firebase**: `google-services.json` solo registra `pe.fit.kora`.
- No recibe notificaciones destinadas a usuarios reales.
- Para probar push en staging habría que registrar `pe.fit.kora.staging` en Firebase. Queda fuera de alcance y no se ha hecho.

## Pendientes

1. **URL de Render del Backend `develop`.** Al 08/12/2026 no existe ninguna en los repositorios. No se ha inventado.
2. **Prueba de extremo a extremo** de Mobile `develop` contra Render y Neon `staging`. Se hace con cuentas sintéticas en cuanto exista la URL.
3. **Página de eliminación de pruebas.** Opcional; no existe.
4. **Recuperación de contraseña en staging.** Depende del correo del Backend `develop`. La opción sigue tras `PASSWORD_RECOVERY_ENABLED`, como antes.
