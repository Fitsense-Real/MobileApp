# APK interno «Kora Staging» para la validación técnica

Sirve para la validación técnica integral con **cuentas y datos sintéticos** contra el entorno de pruebas
(Render, `https://kora-backend-staging.onrender.com/api/v1`). No reemplaza a Kora de producción.
Ninguna compilación de producción (`pe.fit.kora`, Kora 19) cambia.

| | Kora Staging (interno) | Kora (producción) |
|---|---|---|
| Paquete / nombre | `pe.fit.kora.staging` / «Kora Staging» | `pe.fit.kora` / «Kora» |
| Backend | Render (pruebas) | Railway `api.koralabs.fit` |
| Firma | Clave de depuración del runner (cambia en cada compilación) | Clave permanente |
| Firebase / push | No (el paquete no está registrado en Firebase) | `kora-fitpe` |
| Medios de terceros (M-06) | Desactivados | Desactivados |
| Reconsentimiento D6 | Desactivado | Desactivado |
| Recuperación de contraseña | Activada (si Resend está configurado en Render) | Según la compilación |
| Distribución | Instalación manual por `adb`; **nunca** a participantes ni por Firebase | Firebase App Distribution desde `main`, con aprobación |

## Obtenerlo

El flujo `.github/workflows/kora-staging-apk.yml` compila y verifica:
- el paquete y el nombre;
- que no lleva configuración de Firebase;
- que incluye la API de pruebas y los textos del estudio;
- que no hay ruta al dataset de terceros.

El APK se publica como artefacto durante 7 días: `kora-staging-1.0.0-N.apk` y su `.sha256`. Se ejecuta en
cada PR que toca el flujo o `tool/staging/`. A mano (*Run workflow*), solo cuando el flujo esté en `main`.

## Instalar

1. Comprobar el archivo: `sha256sum -c kora-staging-1.0.0-N.apk.sha256`.
2. Si hay una versión interna anterior, desinstalarla primero: `adb uninstall pe.fit.kora.staging`. Cada compilación tiene otra firma. **No** desinstalar `pe.fit.kora`.
3. Instalar: `adb install kora-staging-1.0.0-N.apk`. Queda junto a Kora, con la banda «PRUEBAS» y su propia sesión.

## Qué se puede probar con él

Con cuentas `@pruebas.invalid` (el servidor las excluye de la exportación y de las métricas):
- registro con los tres documentos de staging;
- consentimientos, perfil y generación con Luna (gasta del presupuesto autorizado);
- adaptación semanal, registro de sesiones y dolor;
- retirada y eliminación de la cuenta.

La recuperación de contraseña envía un correo real: solo a un buzón autorizado por el propietario, nunca a una
dirección `.invalid`.

**No** se puede probar el push en el dispositivo: no hay Firebase en staging. El push se comprueba con Kora de
producción cuando Backend lo active en Railway.
