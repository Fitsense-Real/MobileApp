class AppRoutes {
  AppRoutes._();

  static const splash = "/splash";

  static const login = "/login";

  static const forgotPassword = "/forgot-password";

  static const resetPassword = "/reset-password";

  static const register = "/register";

  static const dashboard = "/dashboard";
  static const accountSetup = "/account-setup";

  /// Perfil → Participación y privacidad → Eliminar mi cuenta y mis datos
  /// personales (hidden with ACCOUNT_DELETION_ENABLED=false).
  static const deleteAccount = "/cuenta/eliminar";

  /// Perfil → Cuenta → Participación y privacidad (also from Perfil →
  /// Configuración): withdrawing from the study and deleting the account, as
  /// two separate decisions.
  static const participationPrivacy = "/cuenta/participacion-y-privacidad";

  /// Acceptance of newly published terms / privacy policy (backend V63).
  static const consents = "/consentimientos";

  /// D6: a new version of the informed consent of the study, only when the
  /// backend computes `PENDING` and the build has STUDY_RECONSENT_ENABLED.
  static const studyReconsent = "/consentimiento-del-estudio";

  static const workout = "/workout";
}
