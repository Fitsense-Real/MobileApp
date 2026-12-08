#!/usr/bin/env bash
# Comprueba, SIN compilar ni instalar nada, que Flutter interpreta la configuración de la versión de PRUEBAS:
# KORA_ENV=develop, la URL HTTPS del Backend develop en Render (nunca producción ni localhost), push apagado y
# ningún enlace a la página de eliminación de producción. Ver docs/entornos/ENTORNOS.md.
#
# Uso: KORA_STAGING_API_URL=https://<servicio>.onrender.com tool/staging/verificar_parametros_staging.sh
set -euo pipefail
url="${KORA_STAGING_API_URL:?Falta KORA_STAGING_API_URL=https://... (la URL que asigne Render al Backend develop)}"
args=(--dart-define=KORA_STAGING_CHECK=true --dart-define=KORA_ENV=develop --dart-define=API_BASE_URL="$url")
# Simula también el error más fácil de cometer: pasar la página de eliminación de producción a staging.
args+=(--dart-define=ACCOUNT_DELETION_WEB_URL="${KORA_STAGING_DELETION_WEB_URL:-https://koralabs.fit/eliminar-cuenta.html}")
flutter test test/kora_environment_test.dart "${args[@]}"
