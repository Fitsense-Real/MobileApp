import '../api/api_config.dart';
import 'kora_environment.dart';

/// Publication settings passed at build time with `--dart-define`. No URL has
/// an invented default: a missing value means "not available yet".
class AppLinks {
  AppLinks._();

  /// Shows «Eliminar mi cuenta y mis datos personales» in Perfil →
  /// Participación y privacidad. On by default: the backend's
  /// `DELETE /users/me` (Backend `generation`, V60) is the service behind it and
  /// the published consent and privacy policy say the account can be deleted
  /// from the app. `--dart-define=ACCOUNT_DELETION_ENABLED=false` hides it for a
  /// build against a server without that endpoint; then the screen tells the
  /// person to write to the study team instead.
  static const accountDeletionEnabled = bool.fromEnvironment('ACCOUNT_DELETION_ENABLED', defaultValue: true);

  /// Public web page to request the deletion without the app (Google Play
  /// requirement): `https://koralabs.fit/eliminar-cuenta.html` in production.
  /// Empty until it exists. See [deletionWebUrlFor] for the staging build.
  static String get accountDeletionWebUrl => deletionWebUrlFor(ApiConfig.current.environment, _accountDeletionWebUrl);
  static const _accountDeletionWebUrl = String.fromEnvironment('ACCOUNT_DELETION_WEB_URL');

  /// The web deletion page of [environment]. That page deletes accounts of the
  /// backend it is connected to: the public one (koralabs.fit) is production's.
  /// A `develop` build never shows a production page (a tester would delete a
  /// production account, or think a staging account was deleted); it shows a
  /// staging page only if one is given, and otherwise none: the authenticated
  /// deletion inside the app, against the develop backend, is the way.
  static String deletionWebUrlFor(KoraEnvironment? environment, String url) {
    if (environment != KoraEnvironment.develop || url.trim().isEmpty) return url;
    final host = Uri.tryParse(url.trim())?.host ?? '';
    return KoraEnvironment.isProductionHost(host) ? '' : url;
  }

  /// Terms of use. Empty until an approved version is published.
  static const termsUrl = String.fromEnvironment('TERMS_URL');

  /// Privacy policy of Kora and the study. Empty until it is published.
  static const privacyPolicyUrl = String.fromEnvironment('PRIVACY_POLICY_URL');
}
