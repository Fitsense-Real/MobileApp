# Configuración de la distribución oficial: pasos del administrador

Pasos que debe hacer una persona con permisos de **administrador** en el repositorio `Fitsense-Real/MobileApp` y de **propietario o editor** en el proyecto Firebase `kora-fitpe`. Completan la distribución de Kora **solo desde `main`** ([`APP_DISTRIBUTION_PRODUCCION.md`](APP_DISTRIBUTION_PRODUCCION.md)).

Ninguno de estos pasos distribuye un APK ni invita a nadie. Esos son actos aparte, que requieren autorización expresa.

> **Reglas.** Las claves, contraseñas y credenciales no se pegan en chats, issues, PR ni commits, y no se imprimen en terminales compartidas. Se escriben solo en GitHub (Secrets) y en el gestor de contraseñas de quien las custodia.

## Orden

1. [Decidir la clave permanente](#1-decidir-la-clave-permanente).
2. [Crear el entorno `kora-produccion-firma`](#2-entorno-kora-produccion-firma).
3. [Preparar Firebase: grupo y autenticación](#3-firebase-app-distribution).
4. [Crear el entorno `firebase-produccion`](#4-entorno-firebase-produccion).
5. [Comprobar sin distribuir](#5-comprobar-sin-distribuir).

## 1. Decidir la clave permanente

Android solo actualiza `pe.fit.kora` si la versión nueva tiene **la misma firma** que la instalada.

**Antes de generar nada, comprueba si ya existe una clave usada con `pe.fit.kora`:**

- Firebase Console → `kora-fitpe` → App Distribution → app `pe.fit.kora` → **Releases**. ¿Hay alguna versión?
- ¿Alguien del equipo tiene `kora-upload.jks` (`docs/preparacion_google_play/FIRMA_Y_AAB.md`) o un `android/key.properties` con el que firmó betas (`tool/beta/distribuir_beta.sh`)?
- ¿Hay teléfonos de evaluadores con Kora (`pe.fit.kora`) instalada desde un APK release?

| Resultado | Qué hacer |
|---|---|
| **Existe una clave con la que ya se distribuyó o instaló `pe.fit.kora`** | **No la reemplaces.** Esa es la clave permanente: cárgala en los secretos (paso 2) |
| No existe ninguna y nadie tiene `pe.fit.kora` release instalada | Genera una nueva **solo con autorización expresa** (abajo) |

En el repositorio no hay ninguna clave ni rastro de que se haya usado una. Git nunca versionó un `.jks`, un `.keystore` ni `key.properties`, y no hay versiones publicadas. Firebase no puede consultarse desde aquí.

### Generar la clave (solo con autorización; una vez; en una computadora de confianza)

Requiere `keytool`, que viene con el JDK 21:

```bash
keytool -genkeypair -v -keystore kora-release.jks -alias kora-release -keyalg RSA -keysize 4096 -validity 10000
```

- Usa contraseñas largas y distintas para el almacén y la clave, y guárdalas en el gestor de contraseñas.
- Pon como nombre y organización los del proyecto, sin datos personales.

### Copia de seguridad

- Guarda `kora-release.jks` y sus dos contraseñas en **dos sitios independientes**: el gestor de contraseñas del responsable y una copia cifrada fuera de la computadora (por ejemplo, un volumen cifrado en un almacenamiento de la institución).
- Nunca en el repositorio, en GitHub Issues ni en correos. GitHub Secrets **no** sirve de copia, porque no se puede leer de vuelta.
- **Si se pierde la clave, ninguna versión futura podrá actualizar la app instalada:** los evaluadores tendrían que desinstalarla y perderían sus datos locales.

### Huella SHA-256

```bash
keytool -list -v -keystore kora-release.jks -alias kora-release
```

Copia el valor de la línea `SHA256:`. Es público y va en la variable `KORA_RELEASE_CERT_SHA256`, con o sin `:`.

## 2. Entorno `kora-produccion-firma`

GitHub → `Fitsense-Real/MobileApp` → **Settings → Environments → New environment** → `kora-produccion-firma`.

1. **Deployment branches and tags** → *Selected branches and tags* → **Add deployment branch or tag rule** → *Ref type: Branch*, *Name pattern:* `main`. **Solo `main`.** El flujo se niega a compilar si el entorno permite otra rama.
2. **Required reviewers:** no hace falta, porque la aprobación está en `firebase-produccion`.
3. **Environment secrets:**

| Secreto | Valor |
|---|---|
| `KORA_RELEASE_KEYSTORE_BASE64` | El `.jks` en base64, en una sola línea |
| `KORA_RELEASE_KEYSTORE_PASSWORD` | Contraseña del almacén |
| `KORA_RELEASE_KEY_ALIAS` | Alias (`kora-release`, o el de la clave existente) |
| `KORA_RELEASE_KEY_PASSWORD` | Contraseña de la clave |

4. **Environment variables:** `KORA_RELEASE_CERT_SHA256` con la huella del paso 1.
5. **Textos del estudio** (variables no secretas). El equipo investigador definió estos valores el 16/12/2026; **se cargan solo cuando conste por escrito la revisión académica correspondiente** (quién la aprobó y en qué fecha). Hasta entonces el entorno queda sin ellas y la app sigue sin mensaje de seguridad propio.

| Variable | Valor definido por el equipo investigador | Dónde aparece |
|---|---|---|
| `KORA_STUDY_CONTACT` | `support@koralabs.fit` | Ayuda y soporte, Participación y privacidad, «sin plan disponible», pantallas de acceso |
| `KORA_PAIN_SAFETY_MESSAGE` | `Si sientes dolor durante un ejercicio, detén la actividad. Si el dolor persiste, consulta con un profesional de la salud. Si es intenso, busca atención médica urgente. Kora no sustituye la evaluación médica.` | Ayuda y soporte (tarjeta de seguridad) y el diálogo del resultado al marcar «Dolor o molestia» |

   Sin ellas, la app no muestra el mensaje de seguridad y pide escribir al equipo sin dar una dirección. El resumen de cada ejecución indica si están configuradas. Se copian **tal cual**, sin comillas añadidas ni saltos de línea: la app muestra exactamente el texto guardado.

   **Cargar por la web:** *Environments → kora-produccion-firma → Environment variables → Add variable*, una por fila de la tabla.

   **Cargar con GitHub CLI** (son textos públicos, así que pueden ir en `--body`):

```bash
gh variable set KORA_STUDY_CONTACT --env kora-produccion-firma --repo Fitsense-Real/MobileApp --body 'support@koralabs.fit'
```

```bash
gh variable set KORA_PAIN_SAFETY_MESSAGE --env kora-produccion-firma --repo Fitsense-Real/MobileApp --body 'Si sientes dolor durante un ejercicio, detén la actividad. Si el dolor persiste, consulta con un profesional de la salud. Si es intenso, busca atención médica urgente. Kora no sustituye la evaluación médica.'
```

   **Comprobar** que quedaron exactos (deben coincidir carácter por carácter con la tabla):

```bash
gh variable list --env kora-produccion-firma --repo Fitsense-Real/MobileApp
```

   Después, la primera ejecución en `main` sin subir a Firebase debe mostrar en su resumen «Contacto del estudio: configurado» y «Mensaje de seguridad ante el dolor: configurado»; el verificador del APK comprueba además que ambos textos están **tal cual** en el código compilado («Contacto del estudio: presente en el código»), y la prueba en teléfono (`PROTOCOLO_ANDROID_FISICO.md`, bloque E) debe ver ambos textos.

   Cambiar un texto después es otra decisión del equipo: se cambia la variable, se compila una versión nueva y se distribuye como actualización; las versiones ya instaladas siguen con el texto anterior.

6. **Medios de los ejercicios (M-06).** La versión para participantes **no muestra medios de terceros**: el flujo compila con `EXERCISE_MEDIA_LEGACY_SOURCE=false` y el verificador rechaza el APK si contiene la ruta al dataset. Solo con una licencia documentada:
   - `KORA_EXERCISE_MEDIA_HOSTS`: hosts del almacenamiento propio, separados por comas. No se admiten la copia de GitHub ni el sitio de Gym visual.
   - `KORA_EXERCISE_MEDIA_LICENSE_REF`: qué licencia es, de qué fecha y dónde está archivada. **Obligatoria** si hay hosts; sin ella, la compilación falla.

   Sin ninguna de las dos, la app muestra solo texto e instrucciones. Ver `docs/estudio/M06_LICENCIA_GIF.md`.

7. **Reconsentimiento D6** (`docs/estudio/D6_RECONSENTIMIENTO.md` §10). Variable `KORA_STUDY_RECONSENT_ENABLED`: **no se crea** hasta que se autorice la activación y Backend la active en Railway. Sin ella (o con cualquier valor distinto de `true`) la app no pide la nueva versión del consentimiento. El resumen de cada ejecución indica «Reconsentimiento D6: activado/desactivado».

**Con GitHub CLI**, para cargar los secretos sin que pasen por la pantalla ni por el historial. `gh secret set` lee el valor de la entrada estándar o lo pide oculto:

```bash
base64 -w0 kora-release.jks | gh secret set KORA_RELEASE_KEYSTORE_BASE64 --env kora-produccion-firma --repo Fitsense-Real/MobileApp
```

En macOS: `base64 -i kora-release.jks | gh secret set …`.

```bash
gh secret set KORA_RELEASE_KEYSTORE_PASSWORD --env kora-produccion-firma --repo Fitsense-Real/MobileApp
```

```bash
gh secret set KORA_RELEASE_KEY_ALIAS --env kora-produccion-firma --repo Fitsense-Real/MobileApp
```

```bash
gh secret set KORA_RELEASE_KEY_PASSWORD --env kora-produccion-firma --repo Fitsense-Real/MobileApp
```

```bash
gh variable set KORA_RELEASE_CERT_SHA256 --env kora-produccion-firma --repo Fitsense-Real/MobileApp
```

Las cuatro últimas piden el valor de forma interactiva. No crees un archivo `.b64` intermedio, y si lo creas, bórralo.

## 3. Firebase App Distribution

Usa **solo** la app existente `pe.fit.kora` (`1:201817196613:android:9887754ad67c85cd5f3b2c`). **No registres `pe.fit.kora.staging`** ni crees proyectos.

### Grupo de evaluadores (sin invitar a nadie)

Firebase Console → `kora-fitpe` → App Distribution → **Testers & Groups** → *Add group*. Por ejemplo, el nombre `Kora evaluadores producción`, con alias `kora-evaluadores-produccion`.

- **No añadas evaluadores todavía.** Invitarlos requiere autorización expresa y, si son participantes del estudio, la aprobación ética y su consentimiento.
- El **alias** del grupo (no el nombre visible) va en la variable `FIREBASE_TESTER_GROUPS` del paso 4.

### Autenticación: Workload Identity Federation (recomendada)

El flujo es compatible con WIF (`google-github-actions/auth@v2` y después `firebase-tools`) y no necesita claves de larga duración. Con `gcloud`, como propietario de `kora-fitpe`:

```bash
gcloud services enable iamcredentials.googleapis.com sts.googleapis.com firebaseappdistribution.googleapis.com --project=kora-fitpe
```

```bash
gcloud iam workload-identity-pools create github --project=kora-fitpe --location=global --display-name="GitHub Actions"
```

El proveedor solo acepta tokens de este repositorio, de `main` y del entorno `firebase-produccion`:

```bash
gcloud iam workload-identity-pools providers create-oidc mobileapp --project=kora-fitpe --location=global --workload-identity-pool=github --issuer-uri="https://token.actions.githubusercontent.com" --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref,attribute.environment=assertion.environment" --attribute-condition="assertion.repository=='Fitsense-Real/MobileApp' && assertion.ref=='refs/heads/main' && assertion.environment=='firebase-produccion'"
```

```bash
gcloud iam service-accounts create kora-app-distribution --project=kora-fitpe --display-name="Kora App Distribution (GitHub Actions)"
```

Permiso mínimo: solo App Distribution.

```bash
gcloud projects add-iam-policy-binding kora-fitpe --member="serviceAccount:kora-app-distribution@kora-fitpe.iam.gserviceaccount.com" --role="roles/firebaseappdistro.admin"
```

```bash
gcloud iam service-accounts add-iam-policy-binding kora-app-distribution@kora-fitpe.iam.gserviceaccount.com --project=kora-fitpe --role="roles/iam.workloadIdentityUser" --member="principalSet://iam.googleapis.com/projects/201817196613/locations/global/workloadIdentityPools/github/attribute.repository/Fitsense-Real/MobileApp"
```

Valores para el paso 4:

| Variable | Valor |
|---|---|
| `FIREBASE_WIF_PROVIDER` | `projects/201817196613/locations/global/workloadIdentityPools/github/providers/mobileapp` |
| `FIREBASE_WIF_SERVICE_ACCOUNT` | `kora-app-distribution@kora-fitpe.iam.gserviceaccount.com` |

No son secretos: sin un token de GitHub que cumpla la condición no sirven de nada.

### Alternativa: clave JSON de cuenta de servicio

Úsala solo si no se puede usar WIF. Se configura en Google Cloud → IAM → Cuentas de servicio:

1. Crea `kora-app-distribution` con **un único rol**, `Firebase App Distribution Admin` (`roles/firebaseappdistro.admin`). Ni Editor, ni Owner, ni roles de Firebase Admin completos.
2. Crea una clave JSON y pégala **directamente** en el secreto `FIREBASE_APP_DISTRIBUTION_SA` del entorno `firebase-produccion`.
3. Borra el archivo descargado. Rota la clave periódicamente y elimínala en cuanto se configure WIF.

## 4. Entorno `firebase-produccion`

Settings → Environments → New environment → `firebase-produccion`.

1. **Required reviewers:** las personas que autorizan cada distribución. Marca **Prevent self-review** si el equipo lo permite. **Es la aprobación manual:** el flujo se niega a subir si el entorno no exige revisores.
2. **Deployment branches and tags:** *Selected branches and tags*, solo `main`.
3. **Wait timer:** opcional.
4. **Environment variables:** `FIREBASE_TESTER_GROUPS` (alias del grupo), `FIREBASE_WIF_PROVIDER` y `FIREBASE_WIF_SERVICE_ACCOUNT`.
5. **Environment secrets:** `FIREBASE_APP_DISTRIBUTION_SA`, solo si se usa la alternativa JSON.

No configures nada que apruebe la carga automáticamente; por ejemplo, no actives la autoaprobación de reglas de protección personalizadas.

## 5. Comprobar sin distribuir

Cuando el flujo esté en `main` (tras fusionar la PR #48, que requiere su propia autorización):

1. Actions → **Kora Produccion APK (App Distribution)** → *Run workflow* en `main`, **sin** marcar «subir_a_firebase».
2. El job `build` debe:
   - comprobar que `kora-produccion-firma` solo permite `main`;
   - compilar con la clave permanente;
   - pasar `verificar_apk_produccion.sh` (paquete, versión, huella y URL);
   - dejar el APK y su `.sha256` como artefacto durante 7 días.
3. **Verificar la firma en local** con el artefacto descargado, usando `apksigner` (Android build-tools):

```bash
apksigner verify --verbose --print-certs kora-1.0.0-N.apk
```

   Debe decir `Verified using v2 scheme … true` y mostrar una `certificate SHA-256 digest` igual a `KORA_RELEASE_CERT_SHA256`. **Nunca** debe aparecer `CN=Android Debug`.

4. **Prueba de actualización** en un teléfono de pruebas con una cuenta sintética (`@audit.local`), con dos ejecuciones consecutivas, N y N+1:

```bash
adb install kora-1.0.0-N.apk
```

```bash
adb install -r kora-1.0.0-N1.apk
```

   La app debe actualizarse **sin** desinstalar y **conservar la sesión**. `INSTALL_FAILED_UPDATE_INCOMPATIBLE` indica que la firma no coincide: no distribuyas.

La primera distribución («subir_a_firebase» y la aprobación del revisor) requiere autorización expresa.
