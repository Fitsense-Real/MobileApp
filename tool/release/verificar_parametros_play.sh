#!/usr/bin/env bash
# Comprueba, SIN compilar ni publicar nada, que Flutter interpreta los parámetros de la versión para Google Play:
# entorno production (solo https://api.koralabs.fit), eliminación de cuenta visible, página web de eliminación y
# política de privacidad públicas por https; nunca localhost ni el backend de pruebas. Ver docs/preparacion_google_play/ELIMINACION_CUENTA_FLUTTER.md.
#
# Uso (desde la raíz del repositorio):
#   tool/release/verificar_parametros_play.sh
#   KORA_API_BASE_URL=https://api.koralabs.fit tool/release/verificar_parametros_play.sh   (opcional: otra URL se rechaza)
set -euo pipefail

DELETION_URL="${KORA_ACCOUNT_DELETION_WEB_URL:-https://koralabs.fit/eliminar-cuenta.html}"
PRIVACY_URL="${KORA_PRIVACY_POLICY_URL:-https://koralabs.fit/privacidad.html}"
args=(
  --dart-define=KORA_PLAY_PARAMETERS_CHECK=true
  --dart-define=KORA_ENV=production
  --dart-define=ACCOUNT_DELETION_ENABLED=true
  --dart-define=ACCOUNT_DELETION_WEB_URL="$DELETION_URL"
  --dart-define=PRIVACY_POLICY_URL="$PRIVACY_URL"
)
if [[ -n "${KORA_API_BASE_URL:-}" ]]; then args+=(--dart-define=API_BASE_URL="$KORA_API_BASE_URL"); fi

echo "Parámetros: KORA_ENV=production · ACCOUNT_DELETION_ENABLED=true · ACCOUNT_DELETION_WEB_URL=$DELETION_URL · PRIVACY_POLICY_URL=$PRIVACY_URL · API_BASE_URL=${KORA_API_BASE_URL:-(la de producción, fija)}"
flutter test test/release_config_test.dart "${args[@]}"

# Las páginas deben estar publicadas antes de enviar la versión a Google Play (aviso, no bloquea la comprobación).
for url in "$DELETION_URL" "$PRIVACY_URL"; do
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 "$url" || echo "sin respuesta")
  if [[ "$code" == 200 ]]; then echo "OK      $url → 200"; else echo "AVISO   $url → $code (debe estar publicada antes de enviar la versión a Google Play)"; fi
done
