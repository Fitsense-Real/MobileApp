# Kora Staging en Firebase App Distribution

Desde el 14/12/2026 Kora **no se publica en Google Play**. Android se distribuye con **Firebase App Distribution** (proyecto `kora-fitpe`): primero para pruebas internas y después para evaluadores autorizados.

> App Distribution reparte APKs. **No es** Firebase Cloud Messaging (push): la app de staging no usa push.

## Aplicaciones

| App | Paquete | Firebase App ID | Backend |
|---|---|---|---|
| Kora (producción) | `pe.fit.kora` | `1:201817196613:android:9887754ad67c85cd5f3b2c`. Es el que figura en `google-services.json` y `firebase_options.dart` | `https://api.koralabs.fit` |
| Kora Staging | `pe.fit.kora.staging` | **Pendiente de registrar**: no figura en la configuración del repositorio | `https://kora-backend-staging.onrender.com` |

**No se reutiliza el App ID de producción para staging.** El flujo de carga lo comprueba y se detiene si se intenta.

### Registrar Kora Staging en `kora-fitpe`

Solo lo puede hacer una persona con acceso al proyecto; no se crea ningún proyecto nuevo.

1. Firebase Console → `kora-fitpe` → Configuración del proyecto → **Añadir app** → Android.
2. Nombre del paquete: `pe.fit.kora.staging`. Apodo: `Kora Staging`. La huella SHA-1 no hace falta para App Distribution.
3. No descargues ni sustituyas `google-services.json`: staging no usa Firebase en la app (sin push). La app de producción no cambia.
4. Copia el **App ID** (`1:201817196613:android:…`).
5. En GitHub, en Settings → Secrets and variables → Actions → Variables, crea `FIREBASE_APP_ID_STAGING` con ese valor.

## Firma (necesaria para poder actualizar)

Android solo actualiza una app si el APK nuevo tiene **la misma firma** que el instalado. Si cambia la firma, hay que desinstalar la app y se pierden sus datos locales. Por eso:

- **Staging tiene su propia clave**, distinta de la de producción. No se ha generado ninguna clave en esta tarea.
- **Producción** usará la clave definitiva, que no existe todavía en el repositorio y no se ha creado.
- Las claves y sus contraseñas **nunca** van a Git: `*.jks`, `*.keystore` y `key.properties` están en `android/.gitignore`. Se guarden solo en GitHub Secrets y en una copia segura, fuera de Git, de quien la custodie.
- **Depuración y release** firman distinto. Las compilaciones debug usan la clave de depuración de cada máquina y **no** sirven para distribuir. Las release usan `android/key.properties` si existe; si no, la clave de depuración (`android/app/build.gradle.kts`), y ese APK no se distribuye.

### Generar la clave de staging (una vez, en una computadora de confianza)

```bash
keytool -genkeypair -v -keystore kora-staging.jks -alias kora-staging -keyalg RSA -keysize 4096 -validity 10000
```

```bash
base64 -w0 kora-staging.jks > kora-staging.jks.b64
```

Secretos del repositorio (Settings → Secrets and variables → Actions → Secrets):

| Secreto | Valor |
|---|---|
| `KORA_STAGING_KEYSTORE_BASE64` | Contenido de `kora-staging.jks.b64` |
| `KORA_STAGING_KEYSTORE_PASSWORD` | Contraseña del almacén de claves |
| `KORA_STAGING_KEY_ALIAS` | `kora-staging` |
| `KORA_STAGING_KEY_PASSWORD` | Contraseña de la clave |
| `FIREBASE_APP_DISTRIBUTION_SA` | JSON de una cuenta de servicio de `kora-fitpe` con el rol «Firebase App Distribution Admin» |

Guarda `kora-staging.jks` y sus contraseñas en un gestor seguro y borra la copia base64. **Si se pierde la clave, los evaluadores tendrán que desinstalar Kora Staging para instalar la siguiente versión.**

## Compilar y distribuir (GitHub Actions: `.github/workflows/kora-staging-apk.yml`)

| Evento | Qué hace |
|---|---|
| Push a `develop` o PR hacia `develop` | `analyze`, pruebas y verificación del entorno. Después compila el APK release con `KORA_ENV=develop` y comprueba con `aapt2` y `apksigner` el paquete `pe.fit.kora.staging`, el nombre «Kora Staging», el `versionCode` y la firma. Lo deja como **artefacto** de la ejecución durante 14 días, visible solo para quien tenga acceso al repositorio. **No distribuye nada** |
| Ejecución manual («Run workflow»), con «subir_a_firebase» marcado | Lo mismo y, tras pasar por el entorno de GitHub **`firebase-staging`**, sube el APK a App Distribution con `--app $FIREBASE_APP_ID_STAGING` y los grupos indicados (por omisión `kora-internal`) |

**Antes de distribuir, configura en GitHub:**

- el entorno `firebase-staging`, en Settings → Environments, con **revisores obligatorios** para que ninguna carga ocurra sin aprobación;
- los grupos de evaluadores, que se crean en Firebase Console → App Distribution → Testers & Groups. **No se ha creado ninguno ni se ha invitado a nadie.**

**Requisitos de la carga.** Solo se sube un APK firmado con la clave de staging. Sin ella, la compilación sirve para verificar, pero la carga se detiene.

La ejecución manual («Run workflow») aparece cuando este archivo está en la rama por defecto del repositorio (`main`). Hasta entonces, los APK se obtienen como artefactos de los push a `develop`.

### Versiones

- **`versionCode`** = número de ejecución del flujo (`github.run_number`). Siempre crece, así que cada distribución **actualiza** la anterior sin perder datos, si la firma es la misma.
- **`versionName`** = `version` de `pubspec.yaml` (hoy `1.0.0`). Súbelo, por ejemplo a `1.0.1`, cuando cambie lo que ven los evaluadores.
- Instalar un APK con un `versionCode` menor que el instalado falla. **Distribuye siempre desde el flujo de GitHub**, no desde compilaciones locales.

## Instalar en un teléfono

- **Evaluadores:** abren la invitación de App Distribution o la app **Firebase App Tester** y aceptan instalar desde esa fuente.
- **Prueba directa**, con el artefacto descargado y el teléfono por USB:

```bash
adb install -r kora-staging-<versión>-<n>.apk
```

`-r` actualiza conservando los datos si la firma coincide.

Kora Staging se instala **junto a** Kora de producción, con otro paquete, nombre, sesión y almacenamiento. Muestra la banda «PRUEBAS».

## Kora Producción (pendiente; no autorizado aún)

- `KORA_ENV=production` (solo `https://api.koralabs.fit/api/v1`), paquete `pe.fit.kora`, Firebase de producción y la clave definitiva de producción.
- Se habilitará la recuperación de contraseña cuando el envío de correos esté validado.
- Usará las URL de privacidad y de eliminación de producción.
- **No se compila ni se distribuye** hasta que:
  - la Landing ofrezca `eliminar-cuenta.html`;
  - se confirmen los contratos del Backend en Railway;
  - se valide el correo (Resend);
  - exista la clave de producción.
