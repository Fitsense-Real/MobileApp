#!/usr/bin/env bash
# Comprueba un APK de producción de Kora ANTES de distribuirlo (Firebase App Distribution), sin instalarlo ni
# subirlo a ningún sitio:
#   - paquete pe.fit.kora, nombre «Kora», versionCode esperado y versionName de pubspec.yaml;
#   - la configuración de Firebase de android/app/google-services.json (google_app_id);
#   - firma válida (apksigner) y, si se indica, la huella SHA-256 del certificado de la clave permanente
#     (la misma en todas las versiones: si cambia, los evaluadores no pueden actualizar);
#   - el código Dart solo contiene la API de producción (https://api.koralabs.fit/api/v1): ninguna URL de
#     Render, Neon, localhost ni del emulador.
#
#   - si se indican (variables de entorno KORA_ESPERA_CONTACTO y KORA_ESPERA_MENSAJE_DOLOR), que los textos del
#     estudio están en el código compilado tal cual; sin ellas solo informa de que no se comprueban;
#   - ningún secreto de firma ni clave privada dentro del APK.
#
# Uso: tool/release/verificar_apk_produccion.sh <apk> <versionCode> [huella_sha256_esperada]
# Requiere aapt2 y apksigner (Android build-tools; $ANDROID_HOME o $ANDROID_SDK_ROOT) y unzip.
set -euo pipefail

apk="${1:?Uso: $0 <apk> <versionCode> [huella_sha256_esperada]}"
version_code="${2:?Falta el versionCode esperado}"
huella_esperada="${3:-}"
[[ -f "$apk" ]] || { echo "No existe el APK: $apk"; exit 1; }

sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
build_tools=$(ls -d "$sdk"/build-tools/* 2>/dev/null | sort -V | tail -1)
[[ -x "$build_tools/aapt2" && -x "$build_tools/apksigner" ]] || { echo "Faltan aapt2/apksigner (Android build-tools)."; exit 1; }

fallos=()
trabajo=$(mktemp -d)
trap 'rm -rf "$trabajo"' EXIT

# 1. Paquete, nombre y versión.
"$build_tools/aapt2" dump badging "$apk" > "$trabajo/badging.txt"
grep -E "^package:|^application-label:" "$trabajo/badging.txt"
grep -q "package: name='pe.fit.kora' " "$trabajo/badging.txt" || fallos+=("el paquete no es pe.fit.kora")
grep -q "^application-label:'Kora'$" "$trabajo/badging.txt" || fallos+=("el nombre de la app no es «Kora»")
grep -q "versionCode='$version_code'" "$trabajo/badging.txt" || fallos+=("el versionCode no es $version_code")
version_pubspec=$(grep -E '^version:' pubspec.yaml | awk '{print $2}' | cut -d+ -f1)
grep -q "versionName='$version_pubspec'" "$trabajo/badging.txt" || fallos+=("el versionName no es el de pubspec.yaml ($version_pubspec)")

# 1b. Configuración de Firebase (App Distribution y push): la del proyecto kora-fitpe para pe.fit.kora,
#     generada desde android/app/google-services.json. La versión de staging no la lleva.
"$build_tools/aapt2" dump resources "$apk" > "$trabajo/recursos.txt" 2>/dev/null || true
grep -q "string/google_app_id" "$trabajo/recursos.txt" || fallos+=("el APK no tiene la configuración de Firebase (google_app_id)")
app_id_esperado=$(grep -o '"mobilesdk_app_id": *"[^"]*"' android/app/google-services.json | head -1 | sed -E 's/.*"([^"]*)"$/\1/')
if [[ -n "$app_id_esperado" ]]; then
  grep -A2 "string/google_app_id" "$trabajo/recursos.txt" | grep -qF "$app_id_esperado" \
    || fallos+=("el google_app_id del APK no es el de android/app/google-services.json")
fi

# 2. Firma.
if "$build_tools/apksigner" verify --verbose --print-certs "$apk" > "$trabajo/firma.txt" 2>&1; then
  grep -E "^Verified using .*: true|Signer.*certificate (DN|SHA-256 digest):" "$trabajo/firma.txt" || true
  # apksigner writes "Signer #1 certificate …" or "V2 Signer: certificate …" depending on its version.
  huella=$(grep -m1 -E "Signer.*certificate SHA-256 digest:" "$trabajo/firma.txt" | sed -E 's/.*digest: *//' | tr -d ': ' | tr 'A-F' 'a-f' || true)
  if [[ -z "$huella" ]]; then
    cat "$trabajo/firma.txt"
    fallos+=("apksigner no informa la huella del certificado")
  elif [[ -n "$huella_esperada" ]]; then
    esperada=$(printf '%s' "$huella_esperada" | tr -d ': ' | tr 'A-F' 'a-f')
    [[ "$huella" == "$esperada" ]] || fallos+=("la huella del certificado ($huella) no es la de la clave permanente de producción")
  fi
  grep -qE "Signer.*certificate DN: .*CN=Android Debug" "$trabajo/firma.txt" && [[ -n "$huella_esperada" ]] && fallos+=("firmado con una clave de depuración")
else
  cat "$trabajo/firma.txt"
  fallos+=("la firma del APK no se verifica")
fi

# 3. URL del Backend en el código Dart compilado (libapp.so de cada arquitectura).
unzip -q -o "$apk" 'lib/*/libapp.so' -d "$trabajo/apk"
libs=("$trabajo"/apk/lib/*/libapp.so)
[[ -f "${libs[0]}" ]] || fallos+=("el APK no contiene libapp.so (código Dart)")
for lib in "${libs[@]}"; do
  [[ -f "$lib" ]] || continue
  abi=$(basename "$(dirname "$lib")")
  grep -aq "https://api.koralabs.fit/api/v1" "$lib" || fallos+=("$abi: no contiene la API de producción")
  # M-06: la copia del dataset de terceros (© Gym visual) no puede estar en la versión para participantes.
  for prohibido in onrender.com neon.tech ://localhost ://127.0.0.1 ://10.0.2.2 hasaneyldrm exercises-dataset; do
    ! grep -aq "$prohibido" "$lib" || fallos+=("$abi: contiene «$prohibido»")
  done
  # Textos del estudio. Dart AOT guarda una cadena sin caracteres fuera de Latin-1 en un byte por carácter
  # (las tildes en ISO-8859-1), así que se busca esa forma; el contacto es ASCII.
  if [[ -n "${KORA_ESPERA_CONTACTO:-}" ]]; then
    LC_ALL=C grep -aqF -- "$KORA_ESPERA_CONTACTO" "$lib" || fallos+=("$abi: no contiene el contacto del estudio configurado")
  fi
  if [[ -n "${KORA_ESPERA_MENSAJE_DOLOR:-}" ]]; then
    printf '%s' "$KORA_ESPERA_MENSAJE_DOLOR" | iconv -f UTF-8 -t ISO-8859-1 > "$trabajo/dolor.bin" 2>/dev/null \
      || { fallos+=("el mensaje de dolor tiene caracteres fuera de Latin-1: compruébalo a mano"); continue; }
    LC_ALL=C grep -aqF -f "$trabajo/dolor.bin" "$lib" || fallos+=("$abi: no contiene el mensaje de seguridad ante el dolor configurado")
  fi
done

# 4. Ningún secreto de firma dentro del APK (keystore, contraseñas o claves privadas).
unzip -Z1 "$apk" > "$trabajo/contenido.txt"
! grep -Eiq '\.(jks|keystore|p12|pem)$|key\.properties$' "$trabajo/contenido.txt" || fallos+=("el APK contiene un archivo de clave o key.properties")
unzip -q -o "$apk" -d "$trabajo/todo"
! LC_ALL=C grep -raqE -- '-----BEGIN ([A-Z ]+ )?PRIVATE KEY-----|storePassword=|keyPassword=' "$trabajo/todo" || fallos+=("el APK contiene una clave privada o contraseñas de firma")
if (( ${#fallos[@]} )); then
  printf 'El APK NO es apto para distribuir:\n'; printf ' - %s\n' "${fallos[@]}"; exit 1
fi
echo "APK de producción correcto: pe.fit.kora · Kora · $version_pubspec ($version_code)${huella_esperada:+ · clave permanente}"
echo "Firebase: configuración de android/app/google-services.json (proyecto kora-fitpe)."
echo "Backend en el código: solo https://api.koralabs.fit/api/v1 (sin Render, Neon, localhost ni el emulador)."
echo "Medios de ejercicios: sin ruta a la copia del dataset de terceros (M-06)."
echo "Contacto del estudio: $([[ -n "${KORA_ESPERA_CONTACTO:-}" ]] && echo 'presente en el código' || echo 'no comprobado (sin configurar)')."
echo "Mensaje de seguridad ante el dolor: $([[ -n "${KORA_ESPERA_MENSAJE_DOLOR:-}" ]] && echo 'presente en el código' || echo 'no comprobado (sin configurar)')."
echo "Secretos de firma en el APK: ninguno."
