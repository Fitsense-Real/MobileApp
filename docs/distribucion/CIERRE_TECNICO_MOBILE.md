# Cierre técnico de Mobile para la validación académica (Firebase App Distribution)

Fecha: 19/12/2026. Rama de trabajo: `feat/d6-reconsentimiento-mobile` → `develop` → PR #48 (`release/mobile-main-promotion`).
Backend de referencia: `generation` 9bbc1454 (incluye #126, D6 desactivado por defecto). Nada de este cierre
modifica `main`, el Backend, Railway, Render, Neon, Firebase ni la Landing, ni distribuye un APK.

## 1. Estado por área

| Área | Estado en Mobile | Qué falta y quién |
|---|---|---|
| D6 reconsentimiento | Integrado detrás de `STUDY_RECONSENT_ENABLED` (apagado). Compatible con un Backend sin #126 (`D6_RECONSENTIMIENTO.md` §10) | Autorización de activación, decisiones D6-a–g (equipo), activación en Railway (Backend), variable `KORA_STUDY_RECONSENT_ENABLED` (administrador) |
| Textos del estudio | El flujo los lee de `kora-produccion-firma`; el verificador comprueba que están **tal cual** en `libapp.so`. La comprobación de PR lo demuestra con los valores acordados en un APK que no se distribuye | Revisión académica escrita; después, cargar `KORA_STUDY_CONTACT` y `KORA_PAIN_SAFETY_MESSAGE` (`CONFIGURACION_ADMINISTRADOR.md` §2.5) |
| Recuperación de contraseña | Un solo envío por solicitud (doble toque, Enter, 429, sin conexión, respuesta neutra) con pruebas. Desactivada en toda versión distribuida | Validación real de Resend en Railway (Backend) y buzón autorizado; prueba en `AUDITORIA_PRODUCCION.md` §4 |
| Push (FCM) | Registro con FID, renovación, cambio de cuenta, cierre de sesión (`DELETE` antes de `unregister`), permiso Android 13+, preferencias y duplicados, con pruebas. Staging sin Firebase | Credenciales FCM de `kora-fitpe` en Railway (Backend); ensayo en teléfono (`AUDITORIA_PRODUCCION.md` §5, protocolo H) |
| Medios (M-06) | Sin medios de terceros en producción; la app funciona solo con texto e instrucciones; el verificador rechaza la ruta al dataset | Decisión A/B/C del equipo y, si B o C, licencia archivada (`docs/estudio/M06_LICENCIA_GIF.md`) |
| Distribución | Solo `workflow_dispatch` en `main`; firma con la clave permanente; verificación del APK; carga a Firebase con aprobación y WIF | Clave permanente y entornos (administrador); fusión de #48 a `main` (autorización expresa) |

## 2. Comprobaciones del APK de producción (`tool/release/verificar_apk_produccion.sh`)

- Paquete `pe.fit.kora`, nombre «Kora», `versionCode` = número de ejecución del flujo, `versionName` de `pubspec.yaml`.
- Configuración de Firebase: `google_app_id` igual al de `android/app/google-services.json` (proyecto `kora-fitpe`).
- Firma válida y huella = `KORA_RELEASE_CERT_SHA256`; sin certificado de depuración.
- Código Dart: solo `https://api.koralabs.fit/api/v1`; sin Render, Neon, localhost, el emulador ni el dataset de terceros.
- Textos del estudio presentes tal cual (si están configurados).
- Ningún keystore, `key.properties`, clave privada ni contraseña de firma dentro del APK.

Requisitos exclusivos de Google Play (AAB, `targetSdk` de Play, ficha) **no** se aplican al APK: solo a `playBundle`.

## 3. Separación de entornos

| | Producción | Staging |
|---|---|---|
| Paquete / nombre | `pe.fit.kora` / «Kora» | `pe.fit.kora.staging` / «Kora Staging» (se instalan juntas) |
| Backend | Railway `https://api.koralabs.fit/api/v1` (fijada en compilación) | Render `https://kora-backend-staging.onrender.com` (fijada; producción se rechaza) |
| Firebase | `kora-fitpe` (push y App Distribution) | Ninguno (CI comprueba que no hay `google_app_id`) |
| Compilación | `kora-produccion-apk.yml` en `main` | CI (debug) y `tool/staging/compilar_apk_staging.sh` (release local; `KORA_STUDY_RECONSENT_ENABLED=true` opcional) |
| Distribución | Firebase App Distribution, con aprobación | Ninguna: instalación manual por `adb` |

## 4. Pasos del propietario, en orden

1. Autorizar y realizar la fusión de PR #48 a `main` (tras la copia de seguridad de Railway y la configuración de Render que pide Backend: #118, #128).
2. Clave permanente y entorno `kora-produccion-firma` (`CONFIGURACION_ADMINISTRADOR.md` §1–2).
3. Tras la revisión académica escrita: `KORA_STUDY_CONTACT` y `KORA_PAIN_SAFETY_MESSAGE` (§2.5).
4. Firebase: grupo de evaluadores sin invitar a nadie, WIF y entorno `firebase-produccion` con revisor y solo `main` (§3–4).
5. Ejecutar el flujo en `main` **sin** «subir_a_firebase» y revisar el resumen (§5).
6. Protocolo en Android físico (`PROTOCOLO_ANDROID_FISICO.md`), incluida la actualización N → N+1.
7. Solo con todo en ✓ y autorización expresa: ejecutar con «subir_a_firebase».
8. D6: no crear `KORA_STUDY_RECONSENT_ENABLED` hasta que se autorice su activación y Backend la active.
