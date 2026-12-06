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
  /// requirement). Built in the web stage; empty until it exists.
  static const accountDeletionWebUrl = String.fromEnvironment('ACCOUNT_DELETION_WEB_URL');

  /// Terms of use. Empty until an approved version is published.
  static const termsUrl = String.fromEnvironment('TERMS_URL');

  /// Privacy policy of Kora and the study. Empty until it is published.
  static const privacyPolicyUrl = String.fromEnvironment('PRIVACY_POLICY_URL');
}
