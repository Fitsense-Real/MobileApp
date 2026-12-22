#!/usr/bin/env bash
# Compila el APK de PRUEBAS de Kora: «Kora Staging» (pe.fit.kora.staging), conectado al Backend develop
# desplegado en Render (que usa Neon staging). Se instala junto a Kora de producción, con su propia sesión.
# No publica nada y no usa nunca la API de producción. Ver docs/entornos/ENTORNOS.md.
#
# Uso (desde la raíz del repositorio, en una computadora con el SDK de Android):
#   tool/staging/compilar_apk_staging.sh
# La API es siempre https://kora-backend-staging.onrender.com (fijada en la app; otra se rechaza).
#
# Opcionales: KORA_STUDY_CONTACT y KORA_PAIN_SAFETY_MESSAGE (los textos del estudio, tal cual),
# KORA_STUDY_RECONSENT_ENABLED=true (pantalla de la nueva versión del consentimiento, D6; solo cuando el
# Backend de staging incluya Backend #126 y tenga el reconsentimiento activado), KORA_PASSWORD_RECOVERY_ENABLED=true (muestra «¿Olvidaste la clave?» con el flujo completo; solo si el
# Backend de staging tiene configurado el envío de correos), KORA_PRIVACY_POLICY_URL (política, informativa) y
# KORA_STAGING_DELETION_WEB_URL (solo si existe
# una página de eliminación conectada al Backend de PRUEBAS; la de koralabs.fit es de producción y se rechaza).
# Sin medios de terceros (M-06): igual que la versión para participantes, mientras no haya autorización de uso.
set -euo pipefail

url="${KORA_STAGING_API_URL:-https://kora-backend-staging.onrender.com}"
host=$(printf '%s' "$url" | sed -E 's#^https://([^/:]+).*#\1#' | tr 'A-Z' 'a-z')
falta=()
[[ "${url%/}" == "https://kora-backend-staging.onrender.com" || "${url%/}" == "https://kora-backend-staging.onrender.com/api/v1" ]] || falta+=("KORA_STAGING_API_URL debe ser https://kora-backend-staging.onrender.com (la única API de pruebas)")
case "$host" in api.koralabs.fit|koralabs.fit|www.koralabs.fit) falta+=("KORA_STAGING_API_URL apunta a producción ($host): la versión de pruebas nunca la usa");; esac
case "$host" in localhost|127.*|10.*|192.168.*|10.0.2.2) falta+=("KORA_STAGING_API_URL no puede ser una dirección local ($host)");; esac
if [[ -n "${KORA_STAGING_DELETION_WEB_URL:-}" ]]; then
  dh=$(printf '%s' "$KORA_STAGING_DELETION_WEB_URL" | sed -E 's#^https://([^/:]+).*#\1#' | tr 'A-Z' 'a-z')
  case "$dh" in koralabs.fit|www.koralabs.fit) falta+=("KORA_STAGING_DELETION_WEB_URL es la página de producción ($dh)");; esac
fi
extra=()
[[ "${KORA_STUDY_RECONSENT_ENABLED:-}" == "true" ]] && extra+=(--dart-define=STUDY_RECONSENT_ENABLED=true)
[[ "${KORA_PASSWORD_RECOVERY_ENABLED:-}" == "true" ]] && extra+=(--dart-define=PASSWORD_RECOVERY_ENABLED=true)
[[ -n "${KORA_STUDY_CONTACT:-}" ]] && extra+=("--dart-define=STUDY_CONTACT=$KORA_STUDY_CONTACT")
[[ -n "${KORA_PAIN_SAFETY_MESSAGE:-}" ]] && extra+=("--dart-define=PAIN_SAFETY_MESSAGE=$KORA_PAIN_SAFETY_MESSAGE")
if (( ${#falta[@]} )); then printf 'No se compila el APK de pruebas. Falta o no es válido:\n'; printf ' - %s\n' "${falta[@]}"; exit 1; fi

flutter build apk --release \
  --dart-define=KORA_ENV=develop \
  --dart-define=API_BASE_URL="$url" \
  --dart-define=EXERCISE_MEDIA_LEGACY_SOURCE=false \
  ${extra[@]+"${extra[@]}"} \
  ${KORA_BUILD_NUMBER:+--build-number=$KORA_BUILD_NUMBER} \
  ${KORA_PRIVACY_POLICY_URL:+--dart-define=PRIVACY_POLICY_URL="$KORA_PRIVACY_POLICY_URL"} \
  ${KORA_STAGING_DELETION_WEB_URL:+--dart-define=ACCOUNT_DELETION_WEB_URL="$KORA_STAGING_DELETION_WEB_URL"}

apk=build/app/outputs/flutter-apk/app-release.apk
echo "APK de pruebas (Kora Staging, pe.fit.kora.staging): $apk"
sha256sum "$apk" 2>/dev/null || shasum -a 256 "$apk"
echo "Reconsentimiento D6: $([[ "${KORA_STUDY_RECONSENT_ENABLED:-}" == "true" ]] && echo activado || echo desactivado)."
echo "Recuperación de contraseña: $([[ "${KORA_PASSWORD_RECOVERY_ENABLED:-}" == "true" ]] && echo activada || echo desactivada)."
echo "Instalar en un teléfono conectado: adb install -r $apk"
