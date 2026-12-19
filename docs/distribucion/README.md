# Cierre del Mobile de Kora

**Estado:** `generation` integra las PR #1–#16. **Pendiente antes de distribuir:** la prueba manual de actualización de
la #13 en Android (Samsung SM-A145M o emulador; `PRUEBA_ACTUALIZACION_SAMSUNG.md`).

| PR | Alcance | Estado |
|---|---|---|
| #12 | Lista de la prueba en Android físico y emulador, en Windows (con backend `local-dev`) | Fusionada |
| #13 | `flutter_local_notifications` 23 y `flutter_secure_storage` 10 (migración de la sesión), compileSdk 37 | Fusionada con autorización. **Migración aún no validada a mano**: bloquea la distribución externa hasta la prueba |
| #14 | Recordatorios en release (ícono que sobrevive al *shrinker*), ícono adaptativo, 16 KB, AAB firmado y bloqueos de release | Fusionada |
| #15 | El recorrido no se pierde, textos de Kapi, título según el historial, GIF accesibles y auditoría funcional | Fusionada |
| #16 | Distribución beta, inventario de Play Console y conexión al backend de producción | Fusionada |

## Documentos

| Documento | Para qué |
|---|---|
| `CIERRE_TECNICO_MOBILE.md` | **Vigente (19/12/2026).** Estado de cierre por área (D6, textos, Resend, FCM, medios, distribución), comprobaciones del APK, separación de entornos y pasos del propietario en orden |
| `APP_DISTRIBUTION_PRODUCCION.md` | **Vigente.** Firebase App Distribution solo desde `main`: flujo de GitHub Actions, clave permanente, secretos, aprobación manual, versiones y requisitos de la primera distribución. `develop` no se distribuye |
| `CONFIGURACION_ADMINISTRADOR.md` | Pasos del administrador: decidir la clave permanente, crear los entornos `kora-produccion-firma` y `firebase-produccion`, cargar secretos, grupo de evaluadores y Workload Identity Federation, y comprobar sin distribuir |
| `PROTOCOLO_ANDROID_FISICO.md` | Pruebas en teléfono del APK release: condiciones y autorizaciones previas, instalación, N → N+1 (también desde App Distribution), permisos, textos del estudio, documentos, cuenta sintética, nueva versión del consentimiento (D6), notificaciones, recuperación, eliminación de la cuenta (solo con Resend validado), accesibilidad y criterio para distribuir |
| `../estudio/M06_LICENCIA_GIF.md` | Diagnóstico de la licencia de los GIF de ejercicios (M-06) y opciones |
| `../estudio/RESTRICCIONES_DE_SALUD.md` | Cómo se tratan `goal_text` y `health_notes`, restricciones de salud que solo existen en texto libre y propuesta |
| `AUDITORIA_PRODUCCION.md` | Auditoría previa a `main` (15/12/2026): configuración, Railway, documentos legales, recuperación, FCM, recordatorios, funcionalidades, workflow y bloqueos, con la evidencia de cada punto y las pruebas reales preparadas |
| `DISTRIBUCION_BETA.md` | Antecedente (beta local). La distribución oficial usa el flujo desde `main` (`APP_DISTRIBUTION_PRODUCCION.md`). Firebase App Distribution: requisitos, compilar y distribuir, instalación de los evaluadores y actualizaciones |
| `../../tool/beta/distribuir_beta.sh` | Compila la beta firmada y la distribuye. Se niega si falta la clave, la URL https, el identificador o las páginas |
| `INVENTARIO_PLAY_CONSOLE.md` | Qué está cumplido y qué falta: políticas, seguridad de los datos (borrador), declaración de salud, ficha (borradores de descripción y capturas 1080 × 1920) y credenciales del revisor |
| `CONEXION_BACKEND_PRODUCCION.md` | Requisitos del backend desplegado, cómo compilar contra él, entornos y prueba de humo |
| `capturas_ficha/` | 6 borradores de capturas para Play (datos sintéticos) y su generador. Usa los helpers del arnés E2E (`kora.js`, `register.js`, `profile.js`, `aud-lib.js`) |

## Qué depende de terceros o de ti

Sin estos puntos no se puede distribuir fuera de una PC de desarrollo:
1. **Backend HTTPS desplegado**, de pruebas y de producción, con S-1 y B-6 resueltos antes de tener participantes
   reales.
2. **`applicationId` aprobado y clave de subida** creada en tu computadora.
3. **Política de privacidad y página de eliminación** publicadas, aprobadas por el comité de ética.
4. **Prueba en Android real** (PR #12), en Windows.
5. En Play Console:
   - seguridad de los datos;
   - declaración de salud;
   - clasificación de contenido;
   - ficha y gráfico destacado;
   - cuenta del revisor;
   - verificación del desarrollador;
   - prueba cerrada de 12 evaluadores durante 14 días.
