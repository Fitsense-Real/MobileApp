import 'package:flutter/foundation.dart';

/// Settings of the study that the app receives at build time
/// (`--dart-define`). None has an invented default: an empty value means
/// "not approved / not available yet" and the app behaves accordingly.
///
/// See `docs/integracion_final_estudio/03_DOCUMENTOS_Y_CONSENTIMIENTOS.md`.
class StudyConfig {
  StudyConfig._();

  // Option A is decided: Kora is only for participants of the study. There is
  // no switch for plans to non-participants. The legal documents and their
  // versions come from the backend (`GET /legal-documents`), never from the
  // build: a version is sent only if the person read that published document.

  /// Contact approved by the study team (e-mail, phone or both, as one line).
  /// Empty: the app tells the person to contact the team that invited them,
  /// without inventing an address.
  static const contact = String.fromEnvironment('STUDY_CONTACT');

  /// Safety message about pain approved by the study team (M-24), shown when
  /// pain is reported and in Ayuda. Empty: not shown (the app writes no
  /// medical advice of its own).
  static const painSafetyMessage = String.fromEnvironment('PAIN_SAFETY_MESSAGE');

  /// Shows the backend's dropout risk level in Progreso. On by default so the
  /// study intervention does not change without a methodological decision
  /// (M-15); `--dart-define=SHOW_DROPOUT_RISK=false` hides it.
  static const showDropoutRisk = bool.fromEnvironment('SHOW_DROPOUT_RISK', defaultValue: true);

  /// D6 re-consent (`docs/estudio/D6_RECONSENTIMIENTO.md`). Off by default:
  /// while it is off the app behaves exactly as before, whatever the backend
  /// says. Turning it on is the owner's decision once the study approves a
  /// new version of the informed consent (`KORA_STUDY_RECONSENT_ENABLED`).
  /// Even on, the screen only appears when the backend computes `PENDING`.
  static bool get reconsentEnabled => debugReconsentEnabled ?? _reconsentEnabled;
  static const _reconsentEnabled = bool.fromEnvironment('STUDY_RECONSENT_ENABLED');

  /// Tests only: both behaviours in one run. Never set by the app.
  @visibleForTesting
  static bool? debugReconsentEnabled;

  /// Time zone preselected when signing up (IANA).
  static const defaultTimezone = String.fromEnvironment('DEFAULT_TIMEZONE', defaultValue: 'America/Lima');
}
