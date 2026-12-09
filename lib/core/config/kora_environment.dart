/// The three environments of Kora, chosen explicitly at build time with
/// `--dart-define=KORA_ENV=generation|develop|production`. The Git branch never
/// decides it: a build says which backend it talks to, and the app checks it.
///
/// | Environment | Backend | API_BASE_URL |
/// |---|---|---|
/// | `generation` | Local Spring Boot (development Neon behind it) | Optional; local (`10.0.2.2` / `localhost`) or any URL, HTTP allowed |
/// | `develop` | Backend `develop` on Render (Neon `staging` behind it) | Fixed: `https://kora-backend-staging.onrender.com`; another value is refused |
/// | `production` | `https://api.koralabs.fit` (Railway) | Fixed; another value is refused |
///
/// Without `KORA_ENV`, a debug or profile build is `generation` (what
/// `flutter run` always did); a release build has no environment and does not
/// start. No environment ever falls back to another one.
enum KoraEnvironment {
  generation,
  develop,
  production;

  /// The production API, the only one a production build may use.
  static const productionApiBaseUrl = 'https://api.koralabs.fit/api/v1';

  /// The staging API (Backend `develop` on Render, Neon `staging` behind it),
  /// the only one a `develop` build may use.
  static const stagingApiBaseUrl = 'https://kora-backend-staging.onrender.com/api/v1';

  /// Hosts that belong to production (the API and the public web, whose
  /// deletion page talks to the production backend). A `develop` build never
  /// points at them.
  static const productionHosts = {'api.koralabs.fit', 'koralabs.fit', 'www.koralabs.fit'};

  static bool isProductionHost(String host) => productionHosts.contains(host.toLowerCase());

  /// Name shown to testers, so a staging build is never mistaken for Kora.
  String get label => switch (this) {
        KoraEnvironment.generation => 'Desarrollo local',
        KoraEnvironment.develop => 'Pruebas (staging)',
        KoraEnvironment.production => 'Producción',
      };

  /// Push notifications need a Firebase app registered for the Android
  /// application ID. Only `pe.fit.kora` is registered (kora-fitpe); the staging
  /// build (`pe.fit.kora.staging`) has none, so it never initialises Firebase and
  /// never receives a notification meant for real users.
  bool get pushEnabled => this != KoraEnvironment.develop;

  /// The session and the local data of this environment live in their own
  /// partition of the secure storage ([StoragePartition]); this identifies it.
  /// `generation` is one partition whatever local address is used (emulator,
  /// adb reverse, LAN); `develop` and `production` are tied to their backend URL.
  String storageScope(String baseUrl) => this == KoraEnvironment.generation ? name : '$name|$baseUrl';

  /// [raw] is the value of `KORA_ENV`. Null when it names no environment.
  static KoraEnvironment? parse(String raw) => switch (raw.trim().toLowerCase()) {
        'generation' => KoraEnvironment.generation,
        'develop' => KoraEnvironment.develop,
        'production' => KoraEnvironment.production,
        _ => null,
      };
}

/// `https://host` → `https://host/api/v1`; a trailing `/` is removed; a URL
/// that already ends in `/api/v1` is kept, so the prefix is never doubled.
String normalizeApiBaseUrl(String value) {
  var url = value.trim();
  while (url.endsWith('/')) {
    url = url.substring(0, url.length - 1);
  }
  final uri = Uri.tryParse(url);
  if (uri != null && uri.hasScheme && uri.host.isNotEmpty && (uri.path.isEmpty || uri.path == '/')) url = '$url/api/v1';
  return url;
}
