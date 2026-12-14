import 'package:flutter/foundation.dart';
import '../config/kora_environment.dart';

/// Where the app finds the Kora backend.
///
/// The environment is chosen explicitly with `KORA_ENV` ([KoraEnvironment]);
/// [forEnvironment] applies its rules and [resolve] validates a URL:
///
/// - **generation** (local development): `--dart-define=API_BASE_URL=...`, or
///   the local backend by default (`10.0.2.2` on the Android emulator,
///   `localhost` elsewhere). Plain HTTP is allowed. Without `KORA_ENV`, debug
///   and profile builds are `generation`.
/// - **develop** (deployed tests, Render): always
///   `https://kora-backend-staging.onrender.com`; another URL is refused.
/// - **production** (Railway, Google Play): always `https://api.koralabs.fit`.
///
/// A release build without `KORA_ENV`, or with an invalid URL, shows a
/// configuration error instead of connecting anywhere. Android release builds
/// are also stopped by Gradle (`android/app/build.gradle.kts`).
/// `ALLOW_INSECURE_API=true` lifts the HTTPS rule only for local evaluation
/// builds of `generation` (web against a local backend); Gradle never accepts it.
class ApiConfig {
  const ApiConfig._(this.baseUrl, this.problem, {this.environment});

  /// Base URL (`.../api/v1`); empty when [problem] is not null.
  final String baseUrl;

  /// Why there is no usable URL in this build, for the person installing it.
  final String? problem;

  /// The environment of this build; null when it has none or [problem] is set.
  final KoraEnvironment? environment;

  bool get isValid => problem == null;

  static const _environment = String.fromEnvironment('KORA_ENV');
  static const _defined = String.fromEnvironment('API_BASE_URL');
  static const _allowInsecure = bool.fromEnvironment('ALLOW_INSECURE_API');

  /// The configuration of this build.
  ///
  /// `KORA_ENV=production` is decided at compile time: a production build only
  /// contains [forProduction], so the compiler leaves out the other
  /// environments' rules and addresses (Render, the local backend) altogether.
  static final ApiConfig current = _environment == 'production'
      ? forProduction(_defined)
      : forEnvironment(
          environment: _environment,
          defined: _defined,
          release: kReleaseMode,
          web: kIsWeb,
          platform: defaultTargetPlatform,
          allowInsecure: _allowInsecure,
        );

  /// Production: always `https://api.koralabs.fit/api/v1`; another
  /// `API_BASE_URL` is refused (never a staging or local backend).
  static ApiConfig forProduction(String defined) {
    final value = defined.trim();
    if (value.isNotEmpty && normalizeApiBaseUrl(value) != KoraEnvironment.productionApiBaseUrl) {
      return ApiConfig._('', 'La versión de producción solo usa ${KoraEnvironment.productionApiBaseUrl}: $value');
    }
    return const ApiConfig._(KoraEnvironment.productionApiBaseUrl, null, environment: KoraEnvironment.production);
  }

  /// The rules of each environment ([KoraEnvironment]). Pure, so every case
  /// can be tested. No environment falls back to another one's URL.
  static ApiConfig forEnvironment({
    required String environment,
    required String defined,
    required bool release,
    required bool web,
    required TargetPlatform platform,
    bool allowInsecure = false,
  }) {
    final raw = environment.trim();
    final env = raw.isEmpty && !release ? KoraEnvironment.generation : KoraEnvironment.parse(raw);
    if (env == null) {
      return ApiConfig._('', raw.isEmpty
          ? 'Esta versión se compiló sin entorno (KORA_ENV=develop o KORA_ENV=production).'
          : 'Entorno desconocido: KORA_ENV=$raw (usa generation, develop o production).');
    }
    final value = defined.trim();
    switch (env) {
      case KoraEnvironment.generation:
        if (release && !allowInsecure) {
          return const ApiConfig._('', 'generation es solo para desarrollo local: una versión release usa KORA_ENV=develop o KORA_ENV=production.');
        }
        final local = resolve(defined: value, release: release, web: web, platform: platform, allowInsecure: allowInsecure);
        return ApiConfig._(local.baseUrl, local.problem, environment: local.isValid ? env : null);
      case KoraEnvironment.develop:
        if (value.isEmpty) return const ApiConfig._(KoraEnvironment.stagingApiBaseUrl, null, environment: KoraEnvironment.develop);
        final url = normalizeApiBaseUrl(value);
        final host = Uri.tryParse(url)?.host ?? '';
        if (KoraEnvironment.isProductionHost(host)) {
          return ApiConfig._('', 'La versión de pruebas no puede usar el servidor de producción: $host');
        }
        if (url != KoraEnvironment.stagingApiBaseUrl) {
          return ApiConfig._('', 'La versión de pruebas solo usa ${KoraEnvironment.stagingApiBaseUrl}: $value');
        }
        return ApiConfig._(url, null, environment: env);
      case KoraEnvironment.production:
        return forProduction(value);
    }
  }

  /// Pure resolution, so every case can be tested.
  static ApiConfig resolve({
    required String defined,
    required bool release,
    required bool web,
    required TargetPlatform platform,
    bool allowInsecure = false,
  }) {
    final value = defined.trim();
    if (!release) {
      if (value.isNotEmpty) return ApiConfig._(value, null);
      final local = !web && platform == TargetPlatform.android ? '10.0.2.2' : 'localhost';
      return ApiConfig._('http://$local:8080/api/v1', null);
    }
    if (value.isEmpty) {
      return const ApiConfig._('', 'Esta versión se compiló sin la dirección del servidor (API_BASE_URL).');
    }
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return ApiConfig._('', 'La dirección del servidor no es válida: $value');
    }
    if (allowInsecure) return ApiConfig._(value, null);
    if (uri.scheme != 'https') {
      return ApiConfig._('', 'La versión publicada solo se conecta por HTTPS: $value');
    }
    if (isLocalHost(uri.host)) {
      return ApiConfig._('', 'La versión publicada no puede usar una dirección local: ${uri.host}');
    }
    return ApiConfig._(value, null);
  }

  /// Emulator, loopback, private networks and reserved local names.
  static bool isLocalHost(String host) {
    final h = host.toLowerCase();
    if (h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local') || h == '0.0.0.0' || h == '::1' || h == '[::1]') return true;
    final ip = RegExp(r'^(\d+)\.(\d+)\.(\d+)\.(\d+)$').firstMatch(h);
    if (ip == null) return false;
    final a = int.parse(ip.group(1)!), b = int.parse(ip.group(2)!);
    return a == 127 || a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31) || (a == 169 && b == 254) || a == 0;
  }
}
