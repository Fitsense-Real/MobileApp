# Entornos de Kora Mobile

Cada compilación declara su entorno con `--dart-define=KORA_ENV=…` y la app lo comprueba al arrancar (`lib/core/config/kora_environment.dart` y `lib/core/api/api_config.dart`). **El nombre de la rama de Git no decide el entorno.**

| Entorno | Para qué | Backend | Base de datos (detrás del Backend) | App Android |
|---|---|---|---|---|
| `generation` | Desarrollo local, depuración, hot reload | Spring Boot local | Neon de desarrollo | `pe.fit.kora` · «Kora» |
| `develop` | Pruebas desplegadas en emuladores y teléfonos | `https://kora-backend-staging.onrender.com` (Render) | Neon `staging` | `pe.fit.kora.staging` · «Kora Staging», con la banda «PRUEBAS» |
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

- Usa siempre `https://kora-backend-staging.onrender.com/api/v1`. Está fijada en la app (`KoraEnvironment.stagingApiBaseUrl`), igual que la de producción.
- `API_BASE_URL` puede omitirse. Si se pasa, debe ser esa misma URL, con o sin `/api/v1`.
- Se rechazan:
  - cualquier otro servidor, también otro de Render;
  - HTTP;
  - las direcciones locales;
  - los dominios de producción.
- Nunca usa la URL de producción ni la local como respaldo.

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

**develop**, contra Render, en un emulador o teléfono, con hot reload. `API_BASE_URL` es opcional porque la URL está fijada:

```bash
flutter run --dart-define=KORA_ENV=develop --dart-define=API_BASE_URL=https://kora-backend-staging.onrender.com
```

**APK de pruebas para instalar en teléfonos del equipo.** `develop` **no se distribuye por Firebase**: solo las versiones oficiales desde `main` ([`docs/distribucion/APP_DISTRIBUTION_PRODUCCION.md`](../distribucion/APP_DISTRIBUTION_PRODUCCION.md)). En local necesita el SDK de Android y no publica nada:

```bash
tool/staging/compilar_apk_staging.sh
```

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

**Comprobación de la configuración de pruebas**, sin compilar:

```bash
tool/staging/verificar_parametros_staging.sh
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

- `develop` con una URL distinta de `kora-backend-staging.onrender.com`, incluida la de producción;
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

## Estado (09/12/2026)

Prueba de extremo a extremo de Mobile `develop` contra Render, con la configuración y los repositorios reales de la app y cuentas sintéticas `@audit.local`.

**Funciona:**
- salud del servicio;
- registro e inicio de sesión;
- perfil escrito y leído de nuevo tras otro inicio de sesión;
- catálogo;
- consentimientos y métricas;
- retirada del estudio;
- eliminación de la cuenta: 403 con contraseña incorrecta y 200 con la correcta;
- cierre de sesión;
- 401 con un token anterior, uno inválido o ninguno.

La app solo contactó `kora-backend-staging.onrender.com`.

## Pendientes

1. **Documentos legales en staging.** El Backend `develop` no publica ningún documento (`GET /legal-documents` → `[]`). Con la opción A, el **registro desde la app queda cerrado** hasta que staging publique los tres documentos (pueden ser sintéticos). Corresponde al Backend.
2. **Generación y adaptación con IA en staging.** No se probaron: requieren autorizar el proveedor y sus costes. Sin plan no hay sesiones, historial ni adherencia que comprobar.
3. **APK de pruebas.** Requiere el SDK de Android y aceptar sus licencias en la computadora que compile. La CI ya compila el APK de depuración y comprueba que es `pe.fit.kora.staging` «Kora Staging».
4. **Página de eliminación de pruebas.** Opcional; no existe.
5. **Recuperación de contraseña en staging.** Ver la sección siguiente.

## Recuperación de contraseña

Hay **un solo punto de acceso**: «¿Olvidaste la clave?», en el inicio de sesión.

- **Compilación sin `--dart-define=PASSWORD_RECOVERY_ENABLED=true`:** muestra «La recuperación de contraseña todavía no está disponible…». Es intencional: la opción solo aparece donde el Backend envía correos.
- **Compilación con la bandera:** abre la pantalla «Enviar código» (`/forgot-password`) y «Ya tengo un código» (`/reset-password`).

**Contrato del Backend** (`PasswordResetController`), usado por el mismo cliente HTTP que el resto de la app:

| Operación | Respuesta |
|---|---|
| `POST /api/v1/auth/password-reset/request` con `{email}` | **Siempre 202** con el mismo texto, exista o no la cuenta |
| `POST /api/v1/auth/password-reset/confirm` con `{token, newPassword}` | 204, o 400 si el código no es válido |

**Para probarla en staging:**

```bash
flutter run --dart-define=KORA_ENV=develop --dart-define=PASSWORD_RECOVERY_ENABLED=true
```

Sin `KORA_ENV=develop`, una compilación debug es `generation` y llama al Backend local en el puerto 8080.

**Mensajes:**

| Situación | Mensaje |
|---|---|
| Sin conexión | «No pudimos conectarnos. Revisa tu conexión e inténtalo nuevamente». El puerto 8080 solo se menciona en `generation` en modo depuración |
| 5xx | «El servicio no está disponible temporalmente. Inténtalo más tarde» |
| 400 al pedir el código | Formato de correo inválido |
| 401/403 | Rechazo del servicio |
| 429 | Esperar |
| Respuesta tardía | Puede que el código ya esté en camino |

**Comportamiento:**

- No hay reintentos automáticos.
- En staging la app espera hasta 75 s, porque Render despierta el servicio en frío.
- **Que el correo llegue depende del Backend:** necesita `FITSENSE_PASSWORD_RESET_DELIVERY` y la configuración de Resend en Render. El 202 no garantiza el envío, por diseño (respuesta neutra).
