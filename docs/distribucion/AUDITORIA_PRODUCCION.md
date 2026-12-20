# Auditoría de Mobile antes de `main` y de Firebase App Distribution

Fecha: 15/12/2026. Código auditado: `develop` = PR #48 = `9363ea54570666056f335af1eee5e2e4ce78920b`. `main` = `3a4e26d`, `generation` = `1a5d850`. Nada de esto modifica el Backend, Railway, Neon, Firebase ni la Landing.

Leyenda de evidencia:

- **Auto:** prueba automatizada.
- **Código:** revisión del código.
- **Prod-lectura:** `GET` público a `https://api.koralabs.fit`, sin cuentas ni escrituras.
- **Staging:** Render.
- **Pendiente:** requiere teléfono, cuenta en producción o autorización.

**Veredicto:** Mobile está técnicamente preparado, pero **no puede fusionarse ni distribuirse todavía**. Producción no publica los documentos legales, así que el registro queda cerrado. Además, la recuperación con Resend, FCM y el APK firmado no tienen evidencia real en producción.

## 1. Configuración de producción

| Punto | Estado | Evidencia |
|---|---|---|
| `KORA_ENV=production` → solo `https://api.koralabs.fit/api/v1` | ✓ | Auto (`kora_environment_test`, `release_config_test`). APK de CI: solo esa URL en `libapp.so` |
| Sin fallback a Render, localhost ni Neon | ✓ | `ApiConfig.forProduction` se resuelve en compilación. Compilación web de producción: 0 apariciones de `onrender`, `localhost`, `127.0.0.1`, `10.0.2.2`, `neon.tech` y `:8080`. El APK lo verifica `verificar_apk_produccion.sh` |
| Banda «PRUEBAS» | ✓ No se muestra | Solo con `KORA_ENV=develop` (Auto). El texto queda en el binario como código inactivo |
| JWT y almacenamiento por entorno | ✓ | `StoragePartition` (`entorno|URL`): otro entorno borra la sesión (Auto) |
| Secretos en el APK | ✓ Ninguno | Solo las claves públicas de cliente de Firebase (`firebase_options.dart`, `google-services.json`). Queda pendiente restringirlas al paquete y su huella en Google Cloud (M-41) |
| Mensajes sin «puerto 8080» | ✓ | Solo en depuración de `generation` (Auto). 0 apariciones de `:8080` en producción |
| `PASSWORD_RECOVERY_ENABLED` | ⚠ Desactivada por defecto | Se activa con la entrada «recuperacion_contrasena» del workflow, solo cuando Resend funcione en producción |
| Contacto y mensaje de seguridad ante el dolor del estudio | ⚠ **Corregido en esta PR** | El workflow no los pasaba, así que el APK salía sin el mensaje de seguridad. Ahora usa `KORA_STUDY_CONTACT` y `KORA_PAIN_SAFETY_MESSAGE` (variables de `kora-produccion-firma`) y avisa en el resumen si faltan |
| Imágenes de ejercicios desde un dataset de terceros | ✓ **Desactivadas en producción** (PR #53) | `EXERCISE_MEDIA_LEGACY_SOURCE` vale `false` por defecto con `KORA_ENV=production`; la ruta al dataset no queda en el binario y el verificador del APK lo comprueba. Medios solo con licencia documentada (M-06) |

## 2. Compatibilidad con Railway (`https://api.koralabs.fit`)

| Comprobación (solo lectura) | Resultado |
|---|---|
| `GET /actuator/health` | `200 {"status":"UP"}` |
| `GET /api/v1/legal-documents` | `200 {"enforcedOnSignup":false,"privacyRecord":"ACEPTACION","documents":[]}`: **ningún documento publicado** |
| OpenAPI (`/v3/api-docs`) | `401`: no es público |

El contrato autenticado no se ha verificado en producción: registro, sesión, perfil, planes, entrenamientos, push, recuperación, retirada y eliminación. Hace falta una cuenta sintética en producción, que es una escritura y requiere autorización. El mismo código de Mobile pasa contra staging (Render), según el informe del 12–13/12.

## 3. Documentos legales

| Punto | Estado |
|---|---|
| Descarga (`GET /legal-documents`), solo `PUBLISHED` con versión y URL | ✓ Código y Auto |
| Términos, privacidad y consentimiento informado, leídos antes de aceptar | ✓ Auto (`registration_consents_test`, `legal_documents_reader_test`, `document_reader_test`) |
| Casillas obligatorias y versiones enviadas al Backend (`documentVersion`) | ✓ Auto |
| Documento ausente: el registro **queda cerrado** y dice cuál falta | ✓ Auto. No se sustituye por versiones de staging |
| Documento cambiado o retirado durante el registro: se vuelve a comprobar antes de enviar | ✓ Auto (`changedSince`) |
| Documento no vigente | ✓ El Backend solo lista los vigentes y Mobile no inventa ninguno |
| Nueva versión tras el registro: se pide aceptarla de nuevo | ✓ Auto (`consents_test`) |
| **Producción** | ✗ **Bloqueo de Backend:** `documents: []` y `enforcedOnSignup: false`. Staging publica `CI-STG-2026-11-29`, `T-STG-2026-11-29` y `P-STG-2026-11-29`, que **no** deben usarse en producción. Las páginas `terminos.html`, `privacidad.html` y `consentimiento.html` responden 200 |

## 4. Recuperación de contraseña

| Punto | Estado |
|---|---|
| Solicitud, respuesta neutra (202), pantalla del código, cambio (204) e inicio de sesión con el correo precargado | ✓ Auto (`password_recovery_flow_test`) y staging (Render: 202/400) |
| Código caducado, usado o inválido (400), 429, 5xx, sin conexión y respuesta tardía | ✓ Auto (`password_recovery_staging_test`) |
| **Envíos involuntarios múltiples** | ✗→✓ **Corregido en esta PR.** Dos pulsaciones y Enter en el mismo fotograma enviaban **3 solicitudes**, es decir, 3 correos. Dos pulsaciones en «Actualizar contraseña» enviaban **2 confirmaciones**, y la segunda devolvía «ya se usó» tras el éxito. Ahora se envía una sola, con pruebas |
| Resend en producción | ✗ **Pendiente.** No hay evidencia de que Railway envíe correos |

**Prueba real preparada**, cuando el Backend confirme Resend en producción:

1. Usar un buzón autorizado por el equipo, nunca el de un participante, con una cuenta sintética creada con autorización.
2. Compilar con «recuperacion_contrasena».
3. Solicitar el código y comprobar que llega **un solo** correo.
4. Probar un código caducado (tras el tiempo de expiración del Backend) y otro ya usado.
5. Cambiar la contraseña e iniciar sesión.
6. Comprobar que el JWT anterior devuelve 401.
7. Probar la respuesta neutra con un correo inexistente.

## 5. Firebase Cloud Messaging (push)

| Punto | Estado | Evidencia |
|---|---|---|
| 1. Firebase inicializado en producción (solo Android y nunca en staging) | ✓ | Código y Auto |
| 2. `google-services.json` = `pe.fit.kora` / `kora-fitpe` | ✓ | Guard de Gradle y Auto |
| 3. El APK release obtiene el identificador | ⚠ Pendiente en teléfono | Se usa el **Firebase Installation ID** (`register()`/`onRegistered`), no `getToken`. El release se compiló el 23/11 con el manifiesto correcto (`docs/push/evidencia/apk-fid.txt`) |
| 4. Permiso de Android 13+ | ✓ | Hoja propia antes del primer plan y ajustes del sistema tras un rechazo (Auto, `push_permission_test`) |
| 5–6. Registro tras el inicio de sesión y sincronización con el Backend (`PUT /users/me/push-devices`) | ✓ Local | Auto y Backend local (`prueba-integral-backend-pr82.txt`) |
| 7. Renovación (`onRegistered` con un FID nuevo) | ✓ | Auto |
| 8. Cambio de usuario | ✓ Local | `CAMBIO_DE_CUENTA` en el Backend local |
| 9. Cierre de sesión: `DELETE` con el JWT y después `unregister()` de FCM | ✓ Local | `DESVINCULADO` en el Backend local |
| 10. App abierta: el aviso lo muestra Kora (FCM no lo hace) | ✓ | Auto |
| 11–12. Segundo plano y app cerrada: los muestra Android (mensajes con `notification`) | ⚠ Pendiente en teléfono | Probado por el propietario con depuración y el Backend local, no con release ni Railway |
| 13. Toque → `targetScreen` (plan semanal o seguridad de la cuenta), también desde la app cerrada | ✓ | Auto |
| 14. Duplicados (`eventId`) | ✓ | Auto |
| 15. Notificaciones desactivadas | ✓ | No registra nada y lo reintenta al volver. Perfil → «Activar notificaciones» |
| 16. Preferencias del Backend (`planUpdates`, `accountNotices`) | ✓ | Auto |

**Eventos FCM implementados:** `PLAN_GENERATED`, `PLAN_ADAPTED`, `WEEKLY_PLAN_READY` y `ACCOUNT_NOTICE` (`PASSWORD_CHANGED`). No hay recordatorios por FCM: son **locales**.

**Ensayo preparado** con un teléfono físico autorizado y un usuario sintético, sin participantes reales:

1. Instalar el APK release firmado del workflow, ejecutado en `main` sin «subir_a_firebase».
2. Iniciar sesión y aceptar los avisos. El Backend debe registrar una fila activa en `push_devices` con `appId` `pe.fit.kora`.
3. Generar el primer plan. `PLAN_GENERATED` debe llegar con la app abierta, en segundo plano y cerrada, y el toque debe abrir el plan.
4. Cambiar la contraseña desde otro dispositivo para comprobar `ACCOUNT_NOTICE` → seguridad de la cuenta.
5. Cerrar sesión. Un nuevo evento no debe llegar.
6. Desactivar el permiso y comprobar que no se registra.

Requisitos del Backend: credenciales de FCM de `kora-fitpe` en Railway y los endpoints de push, que no se pueden verificar desde Mobile.

## 6. Notificaciones locales (recordatorios)

✓ Auto (`reminders_test`, `reminder_channel_test`; 19 pruebas):

- se programan en la **zona horaria del perfil** (IANA, por defecto `America/Lima`) con alarmas inexactas;
- se reprograman tras reiniciar el teléfono (`RECEIVE_BOOT_COMPLETED`);
- comparten el permiso con push, pero no se activan solas al aceptar push.

En teléfono: pendiente.

## 7. Funcionalidades

Recuento de pruebas automatizadas por archivo. Hay más cobertura repartida en otros archivos.

| Funcionalidad | Auto | Staging (Render) | Producción |
|---|---|---|---|
| Registro y documentos | 80 | ✓ Cuentas sintéticas | ✗ Cerrado: sin documentos |
| Inicio y cierre de sesión, JWT y 401 | 18 | ✓ | Pendiente: cuenta autorizada |
| Perfil | Varias | ✓ | Pendiente |
| Generación y plan | 60 | ✓ | Pendiente |
| Sesiones y ejercicios | 66 | ✓ | Pendiente |
| Dolor y precauciones | 26 | ✓ | Pendiente (falta el mensaje del estudio; ver §1) |
| Sesión parcial u omitida y resultados pendientes | 14 | ✓ | Pendiente |
| Historial, adherencia y progreso | 20 | ✓ | Pendiente |
| Adaptación semanal | 12 | Depende del cierre semanal del Backend | Pendiente |
| Push | 74 | Apagado en staging, por diseño | Pendiente (§5) |
| Recordatorios | 19 | — | Pendiente en teléfono |
| Recuperación | 26 | ✓ 202/400 | Pendiente: Resend (§4) |
| Retirada del estudio | 25 | ✓ | Pendiente |
| Eliminación de cuenta | 18 | ✓ | Pendiente. `eliminar-cuenta.html` devuelve **404** |

Ninguna prueba destructiva ni de pago se ha ejecutado en producción.

## 8. Firebase App Distribution

- **Nombres del workflow:**
  - entornos `kora-produccion-firma` y `firebase-produccion`;
  - secretos `KORA_RELEASE_KEYSTORE_BASE64`, `KORA_RELEASE_KEYSTORE_PASSWORD`, `KORA_RELEASE_KEY_ALIAS`, `KORA_RELEASE_KEY_PASSWORD` y `FIREBASE_APP_DISTRIBUTION_SA` (alternativa);
  - variables `KORA_RELEASE_CERT_SHA256`, `FIREBASE_TESTER_GROUPS`, `FIREBASE_WIF_PROVIDER` y `FIREBASE_WIF_SERVICE_ACCOUNT`;
  - nuevas y opcionales: `KORA_STUDY_CONTACT`, `KORA_PAIN_SAFETY_MESSAGE`, `KORA_EXERCISE_MEDIA_HOSTS` y `KORA_EXERCISE_MEDIA_LICENSE_REF` (M-06).
- **Controles:** solo manual y en la punta de `main` (también tras la aprobación), entornos limitados a `main` y con revisores, firma permanente con huella, `pe.fit.kora`, `versionCode` = `run_number`, solo la API de producción, App ID fijo, solo el grupo autorizado, sin secretos en los registros y permisos mínimos.
- **Sin verificar desde Mobile:** la configuración real de los entornos, secretos y WIF, y los permisos de la cuenta de servicio. Desde aquí no hay acceso a la API de entornos ni a Google Cloud. La primera ejecución en `main` lo comprueba sin distribuir: los pasos de entorno fallan si la protección no es correcta, y la autenticación y la huella se validan al compilar.
- **APK firmado con la clave permanente:** **no se puede generar antes de `main`**. El workflow y los secretos solo existen allí, por diseño. La primera ejecución sin «subir_a_firebase» produce el APK para la prueba N → N+1.

## 9. Bloqueos para fusionar y distribuir

1. **Backend:** publicar en producción los tres documentos aprobados, con versiones de producción.
2. **Landing:** `eliminar-cuenta.html` devuelve 404.
3. **Resend en producción** y prueba real con un buzón autorizado (§4).
4. **FCM en producción:** credenciales en Railway y ensayo físico (§5).
5. **Contrato autenticado con Railway:** requiere autorizar una cuenta sintética en producción.
6. **Textos del estudio:** valores definidos por el equipo investigador el 16/12 (`support@koralabs.fit` y el mensaje de seguridad); cargarlos en `kora-produccion-firma` tras la revisión académica (`CONFIGURACION_ADMINISTRADOR.md` §2, punto 5).
7. **Imágenes de ejercicios (M-06):** los GIF son © Gym visual. La licencia MIT del dataset no los cubre y, según los términos oficiales, la licencia no se transmite y hay que comprar cada medio. Desde la PR #53 la versión para participantes sale **sin medios de terceros**. Mostrar medios requiere licencia documentada y almacenamiento propio (`docs/estudio/M06_LICENCIA_GIF.md`).
8. **Primera ejecución en `main` sin distribuir:** firma, huella, entornos y WIF.
9. **Teléfono:** protocolo completo en `PROTOCOLO_ANDROID_FISICO.md`.
11. **Restricciones de salud en texto libre:** `health_notes` no se aplica de forma determinista; propuesta en `docs/estudio/RESTRICCIONES_DE_SALUD.md`.
10. **Autorización** para evaluadores reales, aprobación ética y consentimiento.
