# Kora en Firebase App Distribution: solo desde `main`

Kora **no se publica en Google Play**. Android se distribuye con **Firebase App Distribution** (proyecto `kora-fitpe`), y **solo se distribuyen versiones oficiales compiladas desde `main`**.

- **La rama `develop` no se distribuye por Firebase.** Kora Staging (`pe.fit.kora.staging`, Backend en Render) se compila en local para las pruebas del equipo (`tool/staging/compilar_apk_staging.sh`) y no se registra en Firebase.
- App Distribution reparte APKs. **No es** Firebase Cloud Messaging (push); este flujo no modifica la configuración de push.

## Versión oficial

| Parámetro | Valor |
|---|---|
| Rama | `main` (la punta de `main` en el momento de la ejecución) |
| `KORA_ENV` | `production` |
| API | `https://api.koralabs.fit/api/v1` (fija en la app; otra URL se rechaza) |
| Paquete | `pe.fit.kora`, nombre «Kora» |
| Proyecto Firebase | `kora-fitpe` |
| Firebase App ID | `1:201817196613:android:9887754ad67c85cd5f3b2c` (la app existente; figura en `google-services.json`) |
| `ACCOUNT_DELETION_ENABLED` | `true` |
| `ACCOUNT_DELETION_WEB_URL` | `https://koralabs.fit/eliminar-cuenta.html` |
| `PRIVACY_POLICY_URL` | `https://koralabs.fit/privacidad.html` |

**Sin URLs de Render, Neon ni localhost.** Con `KORA_ENV=production`, `ApiConfig.current` se resuelve en compilación por `ApiConfig.forProduction`, así que el compilador deja fuera las direcciones de los demás entornos. El flujo lo comprueba en el código compilado (`libapp.so`): debe contener la API de producción y ninguna de `onrender.com`, `neon.tech`, `://localhost`, `://127.0.0.1` o `://10.0.2.2`.

No se registra `pe.fit.kora.staging` en Firebase ni se crea ningún proyecto nuevo.

## Flujo de GitHub Actions: `.github/workflows/kora-produccion-apk.yml`

| Evento | Qué hace |
|---|---|
| **Ejecución manual** («Run workflow»), sobre `main` | 1. Se detiene si la rama no es `main` o si el commit no es la punta actual de `main`. 2. `flutter analyze`, `flutter test` y `tool/release/verificar_parametros_play.sh`. 3. Comprueba que el entorno `kora-produccion-firma` solo permite `main` (`tool/release/verificar_entorno_github.sh`) y compila el APK release con la **clave permanente**; sin ella no compila. 4. `tool/release/verificar_apk_produccion.sh`: paquete, nombre, `versionCode`, `versionName`, firma y **huella del certificado** contra `KORA_RELEASE_CERT_SHA256`, y URL del Backend. 5. Guarda el APK y su SHA-256 como artefacto de la ejecución (7 días) |
| Ejecución manual con **«subir_a_firebase»** | Lo anterior y, después, el job `firebase` **espera la aprobación manual** del entorno `firebase-produccion`. Una vez aprobado, vuelve a comprobar que el commit **sigue siendo la punta de `main`** y que el entorno exige revisores y solo permite `main`. Después comprueba el SHA-256 y sube el APK a la app `pe.fit.kora` **solo** para los grupos de `FIREBASE_TESTER_GROUPS` |
| PR que toca la compilación (`android/`, `lib/core/api/`, `lib/core/config/`, `tool/release/`, `pubspec.yaml` o el flujo) | Compila el APK de producción con la clave de depuración del runner y le pasa las mismas comprobaciones, salvo la huella. **No guarda el APK ni lo distribuye** |

**Nunca se distribuye automáticamente:** no hay disparadores de push. La carga exige ejecutar el flujo a mano, marcar «subir_a_firebase» y que un revisor la apruebe.

El botón «Run workflow» aparece cuando este archivo está en `main`, es decir, después de la próxima promoción `develop` → `main`.

## Configuración en GitHub (Settings → Environments)

Paso a paso, con los comandos para el administrador y la configuración de Firebase (grupo y Workload Identity Federation): [`CONFIGURACION_ADMINISTRADOR.md`](CONFIGURACION_ADMINISTRADOR.md).

### Entorno `kora-produccion-firma`: la clave permanente

- **Deployment branches:** solo `main`. Así, otra rama no puede leer los secretos.
- **Secretos:**

| Secreto | Valor |
|---|---|
| `KORA_RELEASE_KEYSTORE_BASE64` | El almacén de claves (`.jks`) en base64, en una sola línea |
| `KORA_RELEASE_KEYSTORE_PASSWORD` | Contraseña del almacén |
| `KORA_RELEASE_KEY_ALIAS` | Alias de la clave |
| `KORA_RELEASE_KEY_PASSWORD` | Contraseña de la clave |

- **Variable:**

| Variable | Valor |
|---|---|
| `KORA_RELEASE_CERT_SHA256` | Huella SHA-256 del certificado (`keytool -list -v`; con o sin `:`). Es pública. El flujo rechaza un APK firmado con otra clave |

### Entorno `firebase-produccion`: la carga

- **Required reviewers:** las personas que autorizan cada distribución. Es la aprobación manual.
- **Deployment branches:** solo `main`.
- **Variable `FIREBASE_TESTER_GROUPS`:** alias del grupo o grupos autorizados, separados por comas. Por ejemplo, `kora-evaluadores`. El grupo se crea en Firebase Console → App Distribution → Testers & Groups. **No se ha creado ninguno ni se ha invitado a nadie.**
- **Autenticación con Firebase.** Elige una:
  - **Recomendada: Workload Identity Federation**, sin claves de larga duración. Hay que configurar dos variables:
    - `FIREBASE_WIF_PROVIDER`, el proveedor del pool de identidades de `kora-fitpe`, en formato `projects/201817196613/locations/global/workloadIdentityPools/<pool>/providers/<proveedor>`. Debe estar restringido al repositorio `Fitsense-Real/MobileApp` y a `refs/heads/main`.
    - `FIREBASE_WIF_SERVICE_ACCOUNT`, la cuenta de servicio con el rol **Firebase App Distribution Admin** (`roles/firebaseappdistro.admin`), que debe conceder `roles/iam.workloadIdentityUser` a ese proveedor.
  - **Alternativa:** el secreto `FIREBASE_APP_DISTRIBUTION_SA`, con el JSON de una cuenta de servicio que solo tenga ese rol. Rota la clave periódicamente.

No hay credenciales de Firebase en el repositorio. El App ID no es secreto y está fijo en el flujo.

## Clave de firma permanente

Android solo actualiza una app si el APK nuevo tiene **la misma firma** que el instalado. Si cambia, los evaluadores deben desinstalar Kora y pierden sus datos locales. Por eso:

- Se usa **una sola clave permanente** para todas las versiones de `pe.fit.kora`. **Nunca** se usa una clave temporal ni la de depuración: el flujo se detiene si faltan los secretos o si la huella no coincide.
- **Si ya se distribuyó algún APK de `pe.fit.kora`** (por ejemplo, con `tool/beta/distribuir_beta.sh` y la clave de subida de `docs/preparacion_google_play/FIRMA_Y_AAB.md`), **esa** es la clave permanente: se carga en los secretos y no se genera otra.
- Las claves y sus contraseñas **nunca** van a Git. `*.jks`, `*.keystore` y `key.properties` están en `android/.gitignore`. El flujo escribe la clave en el directorio temporal del runner con permisos `600` y la borra tras compilar.
- **Estado:** el repositorio no contiene ninguna clave y **no se ha generado ninguna**. Generar la clave definitiva o reemplazarla requiere autorización expresa.

### Cuando esté autorizado (una vez, en una computadora de confianza)

```bash
keytool -genkeypair -v -keystore kora-release.jks -alias kora-release -keyalg RSA -keysize 4096 -validity 10000
```

```bash
keytool -list -v -keystore kora-release.jks -alias kora-release
```

Copia la línea «SHA256» en la variable `KORA_RELEASE_CERT_SHA256`.

```bash
base64 -w0 kora-release.jks > kora-release.jks.b64
```

En macOS: `base64 -i kora-release.jks -o kora-release.jks.b64`.

1. Pega el contenido en `KORA_RELEASE_KEYSTORE_BASE64` y borra el `.b64`.
2. Guarda `kora-release.jks` y sus contraseñas en un gestor seguro, con una **copia de respaldo** fuera de GitHub. **Si se pierde la clave, ninguna versión futura podrá actualizar la app instalada.**

## Versiones y actualización

- **`versionCode`** es el número de ejecución del flujo (`github.run_number`). Siempre crece, así que cada versión **actualiza** la anterior conservando los datos. No renombres el archivo del flujo, porque la numeración volvería a empezar.
- **`versionName`** es la `version` de `pubspec.yaml` (hoy `1.0.0`). Súbela, por ejemplo a `1.0.1`, cuando cambie lo que ven los evaluadores. El flujo comprueba que coincide.
- Android rechaza instalar un `versionCode` menor que el instalado. **Distribuye siempre desde este flujo**, no desde compilaciones locales.
- **Comprobación de la actualización entre versiones**, antes de invitar a evaluadores, con dos ejecuciones consecutivas del flujo (N y N+1) y un teléfono de pruebas con una cuenta sintética:

```bash
adb install kora-1.0.0-N.apk
```

Inicia sesión con la cuenta sintética.

```bash
adb install -r kora-1.0.0-N1.apk
```

Debe actualizarse **sin** pedir desinstalar y **conservar la sesión**. Si falla con `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, las firmas no coinciden: no distribuyas.

## Instalar en un teléfono

Los evaluadores abren la invitación de App Distribution o la app **Firebase App Tester** y aceptan instalar desde esa fuente.

## Requisitos para la primera distribución

1. La clave permanente, autorizada y cargada en `kora-produccion-firma`, con su huella en `KORA_RELEASE_CERT_SHA256`.
2. Los entornos `kora-produccion-firma` y `firebase-produccion`, restringidos a `main`, este último con revisores obligatorios.
3. La autenticación con Firebase (WIF o el secreto de la cuenta de servicio) y el grupo de evaluadores en `FIREBASE_TESTER_GROUPS`.
4. Este flujo en `main`, tras la promoción `develop` → `main` (PR #48), cuando estén confirmados:
   - el Backend de producción en Railway (`https://api.koralabs.fit`);
   - los documentos legales;
   - la privacidad y la eliminación de cuentas, con `eliminar-cuenta.html` publicada.
5. Para mostrar la recuperación de contraseña («recuperacion_contrasena»), que el Backend de producción envíe los correos.
6. La prueba de actualización entre dos versiones descrita arriba.
7. La autorización expresa para distribuir a evaluadores reales y, si son participantes del estudio, la aprobación ética y su consentimiento.
