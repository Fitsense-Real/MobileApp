# Protocolo de pruebas en Android físico (versión de producción)

Para el APK **release** firmado con la clave permanente que produce `kora-produccion-apk.yml` en `main`, **sin**
«subir_a_firebase». Ninguna prueba se hace con participantes ni con sus datos.

## 0. Condiciones previas y autorizaciones

No se empieza ningún bloque cuya fila no esté en «sí».

| # | Condición | Quién la da | Estado al 16/12/2026 |
|---|---|---|---|
| P1 | PR #48 fusionada a `main` | Autorización expresa | No |
| P2 | Entorno `kora-produccion-firma` con la clave permanente y su huella (`CONFIGURACION_ADMINISTRADOR.md` §1–2) | Administrador | No verificable desde aquí |
| P3 | Textos del estudio cargados tras la revisión académica (§2, punto 5) | Equipo investigador | Valores definidos; carga pendiente de la revisión |
| P4 | Railway publica los tres documentos legales (`GET /legal-documents`); hoy devuelve `documents: []` y **el registro está cerrado** | Backend | No |
| P5 | Crear cuentas sintéticas (`@audit.local`) en producción | Autorización expresa | No |
| P6 | Generar un plan en producción (llamada **pagada** a Replicate) | Autorización expresa | No |
| P7 | Credenciales de FCM de `kora-fitpe` en Railway | Backend | No verificable desde Mobile |
| P8 | Resend validado en producción y un buzón autorizado por el equipo | Backend / equipo | No |
| P9 | Teléfono de pruebas autorizado (no personal de un participante), con Android 13 o superior y, si es posible, otro con Android 10–12 | Equipo | — |

Sin P4–P6 solo pueden hacerse los bloques A, B y la parte sin sesión de E y H.

## Registro de evidencias

Una carpeta por ejecución: `docs/validacion_android/evidencia/AAAA-MM-DD/`. En cada prueba anotar fecha y hora,
modelo y versión de Android, `versionCode` instalado, resultado (✓/✗/no probado) y la evidencia: captura (sin
datos personales; la cuenta sintética sí puede verse), salida de `adb` o del Backend. **Nunca** pegar contraseñas,
tokens, el JWT, el FID completo ni nada del keystore.

## A. Instalación y firma

| # | Paso | Esperado |
|---|---|---|
| A1 | `apksigner verify --verbose --print-certs kora-1.0.0-N.apk` | `v2 … true`; huella = `KORA_RELEASE_CERT_SHA256`; sin `CN=Android Debug` |
| A2 | `sha256sum -c kora-1.0.0-N.apk.sha256` | `OK` |
| A3 | Desinstalar cualquier Kora previa (`adb uninstall pe.fit.kora`) e instalar: `adb install kora-1.0.0-N.apk` | `Success` |
| A4 | `adb shell dumpsys package pe.fit.kora \| grep -E "versionCode\|versionName"` | `versionCode=N`, `versionName=1.0.0` |
| A5 | Abrir la app | Nombre «Kora», icono oficial, sin pantallas de depuración ni selector de entorno |

## B. Actualización N → N+1 (sin perder la sesión)

| # | Paso | Esperado |
|---|---|---|
| B1 | Con N instalada (y con sesión iniciada si P5 está en «sí»), `adb install -r kora-1.0.0-N1.apk` | `Success`. `INSTALL_FAILED_UPDATE_INCOMPATIBLE` = firma distinta: **parar y no distribuir** |
| B2 | Abrir | `versionCode=N+1`; sesión conservada; recordatorios conservados |
| B2b | Con N instalada desde Firebase App Distribution, instalar N+1 desde la app de App Distribution (no por `adb`) | Se actualiza sin desinstalar; sesión y recordatorios conservados |
| B3 | Intentar instalar N sobre N+1: `adb install -r kora-1.0.0-N.apk` | Rechazado por versión inferior (`INSTALL_FAILED_VERSION_DOWNGRADE`) |

## C. Permisos

| # | Paso | Esperado |
|---|---|---|
| C1 | Android 13+: completar el perfil hasta antes del primer plan | Hoja propia de Kora que explica los avisos, **antes** del diálogo del sistema; «Ahora no» no bloquea nada |
| C2 | Rechazar el permiso del sistema | La generación sigue; Perfil → «Activar notificaciones» abre los ajustes del sistema |
| C3 | Android 10–12 | Sin diálogo de permiso; los avisos funcionan |
| C4 | `adb shell dumpsys package pe.fit.kora \| grep permission` | Solo los permisos del manifiesto (internet, notificaciones, arranque); sin alarmas exactas |

## D. Conexión con producción

| # | Paso | Esperado |
|---|---|---|
| D1 | Iniciar la app con red | Todas las peticiones a `https://api.koralabs.fit/api/v1`. Comprobable con el registro del Backend o un proxy de inspección en el teléfono de pruebas |
| D2 | Modo avión → abrir | Mensajes de sin conexión; nada se cierra; «Reintentar» funciona al volver la red |

## E. Textos del estudio (tras P3)

| # | Paso | Esperado |
|---|---|---|
| E0 | Sin sesión, pantalla de registro mientras falten documentos legales (hoy, P4 en «no») | «Si te invitaron al estudio, escribe al equipo: support@koralabs.fit.» |
| E1 | Con sesión: Perfil → «Ayuda y soporte» | `support@koralabs.fit` y la tarjeta de seguridad con el texto aprobado **exacto** |
| E2 | En una sesión, marcar un ejercicio como no completado por «Dolor o molestia» | El diálogo muestra el mensaje aprobado exacto |
| E3 | Lector de pantalla (TalkBack) sobre ambos | Se leen completos |
| E4 | Tamaño de fuente del sistema al 200 % | El texto no se corta |

Si un APK se compiló **sin** las variables, E0/E1 piden escribir al equipo que invitó a la persona, sin dirección, y no hay
tarjeta de seguridad: anotarlo como ✗ de configuración, no de la app.

## F. Documentos legales (tras P4)

| # | Paso | Esperado |
|---|---|---|
| F1 | Registro | Los tres documentos de Railway (no los de staging), legibles en la app y con enlace `https` a `koralabs.fit` |
| F2 | Sin aceptar los tres | No se puede crear la cuenta |
| F3 | Perfil → «Participación y privacidad» | Versiones aceptadas visibles; enlaces de privacidad y términos responden 200 |
| F4 | Eliminación de cuenta | Hoy `eliminar-cuenta.html` responde **404** en la Landing: anotar ✗ hasta que se publique |

## G. Cuenta sintética, perfil y plan (tras P5 y P6)

| # | Paso | Esperado |
|---|---|---|
| G1 | Crear `kora-qa-AAAAMMDD@audit.local` con una contraseña generada y no reutilizada | Cuenta creada; sesión iniciada |
| G2 | Completar el perfil con datos ficticios y **sin** notas de salud | Revisión del perfil correcta; aviso de que no se podrá cambiar |
| G3 | Generar el plan | Pantalla de espera y plan visible. Sin licencia de medios (estado por defecto): cada ejercicio muestra «Este ejercicio no tiene animación disponible.», sin imágenes, y «Ver instrucciones» abre la ficha con el texto. Con licencia y hosts autorizados: GIF con su atribución completa en la tarjeta, la ficha y la vista ampliada |
| G3b | Con un proxy de inspección en el teléfono de pruebas, recorrer la rutina y la ficha | Ninguna petición a `raw.githubusercontent.com`, `github.com` ni `gymvisual.com` |
| G4 | Registrar una sesión completa y otra con dolor | Se guardan; el ejercicio con dolor no vuelve en las semanas siguientes |
| G5 | Cerrar sesión e iniciar de nuevo | Datos intactos |

## G2. Consentimiento del estudio: nueva versión (D6, solo si se autorizó su activación)

Requiere `KORA_STUDY_RECONSENT_ENABLED=true` en la versión instalada y que Backend haya activado el reconsentimiento
y publicado una versión nueva en Railway. Si no, comprobar solo GR0.

| # | Paso | Esperado |
|---|---|---|
| GR0 | Versión sin el interruptor (por defecto) | Ninguna pantalla de nueva versión; todo igual que antes |
| GR1 | Cuenta sintética que aceptó la versión anterior, abrir la app | Tras condiciones y privacidad, «Nueva versión del consentimiento informado»; casilla **sin marcar** y deshabilitada hasta abrir el documento |
| GR2 | Leer, marcar y «Aceptar y continuar» (tocar dos veces) | Un solo registro en el Backend; la app continúa |
| GR3 | Otra cuenta sintética: «Retirarme del estudio» → confirmar | Retirada registrada; la cuenta **no** se elimina; no vuelve a pedirse |
| GR4 | «Ahora no» / «Cerrar sesión» / «Participación y privacidad» | Disponibles; ninguno acepta por la persona |
| GR5 | Modo avión al aceptar | Mensaje de sin conexión; reintento posible |

## H. Notificaciones

**Recordatorios locales** (sin Backend):

| # | Paso | Esperado |
|---|---|---|
| H1 | Activar recordatorios a una hora 2–3 minutos después | Llega el aviso en la zona horaria del perfil (`America/Lima`) |
| H2 | Reiniciar el teléfono antes de la hora | El aviso llega igualmente |
| H3 | Tocar el aviso | Abre la rutina del día |

**Push FCM** (tras P5–P7; usuario sintético, sin participantes; los eventos los genera el uso normal de la app, **no** un envío manual desde la consola de Firebase):

| # | Paso | Esperado |
|---|---|---|
| H4 | Iniciar sesión y aceptar los avisos | El Backend registra un dispositivo activo con `appId` `pe.fit.kora` |
| H5 | Generar el primer plan con la app abierta / en segundo plano / cerrada | `PLAN_GENERATED` llega en los tres casos; el toque abre el plan |
| H6 | Cambiar la contraseña desde otro dispositivo | `ACCOUNT_NOTICE` → seguridad de la cuenta |
| H7 | Cerrar sesión y provocar otro evento | No llega |

## I. Recuperación de contraseña (solo tras P8)

Se mantiene **desactivada** (`PASSWORD_RECOVERY_ENABLED=false`) en toda versión distribuida mientras no conste la
validación real de Resend. Con P8 en «sí», compilar con «recuperacion_contrasena» y seguir el plan de
`AUDITORIA_PRODUCCION.md` §4 (un solo correo, código caducado y usado, cambio, JWT anterior en 401, respuesta
neutra). Sin P8: «¿Olvidaste la clave?» debe abrir el aviso «La recuperación de contraseña todavía no está disponible…» y **no** enviar ninguna petición.

## I2. Eliminación de la cuenta

| # | Paso | Esperado |
|---|---|---|
| L1 | Perfil → «Participación y privacidad» → eliminar la cuenta sintética, confirmando con la contraseña | Sesión cerrada; vuelve al acceso; recordatorios cancelados y datos locales de la cuenta borrados |
| L2 | Intentar iniciar sesión con la cuenta eliminada | Rechazado con mensaje genérico |
| L3 | Provocar un evento para esa cuenta (si el Backend de pruebas lo permite) | No llega ningún push |

## J. Accesibilidad

| # | Paso | Esperado |
|---|---|---|
| J1 | TalkBack: registro, perfil, rutina, ficha del ejercicio, Ayuda | Todo se anuncia con nombre; el GIF no se anuncia como imagen |
| J2 | Fuente al 200 % y «Tamaño de visualización» máximo | Sin textos cortados ni botones inalcanzables |
| J3 | Navegación por gestos y botón atrás durante una sesión en curso | Mientras se guarda un resultado, atrás no hace nada; después, al volver a la rutina la sesión sigue en curso y lo registrado se conserva |

## K. Limpieza

1. Eliminar la cuenta sintética desde la app (bloque I2; o pedirlo al Backend si falla).
2. Desinstalar Kora del teléfono.
3. Borrar los APK descargados; dejar solo los `.sha256` y las evidencias.

## Criterio para distribuir

Todos los bloques A–C, E, F y G en ✓, H1–H5 en ✓, I en ✓ o con la recuperación desactivada, y la decisión de M-06
tomada (`docs/estudio/M06_LICENCIA_GIF.md`). La primera distribución por Firebase App Distribution sigue
requiriendo autorización expresa.
