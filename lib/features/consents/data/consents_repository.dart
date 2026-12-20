import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/json.dart';
import '../../../core/providers/dio_provider.dart';

/// Kinds of consent of backend 5977d28 (`ConsentimientoService.Tipo`). They are
/// different authorisations and the app never merges them into one checkbox.
enum ConsentType {
  /// Taking part in the study: chosen at sign-up (`acceptsStudyParticipation`)
  /// and withdrawn with "Retirarme del estudio".
  studyParticipation('STUDY_PARTICIPATION', 'Participación en el estudio'),

  /// Terms of use.
  termsOfService('TERMS_OF_SERVICE', 'Condiciones de uso'),

  /// Acknowledgement of the privacy policy.
  privacyPolicy('PRIVACY_POLICY', 'Política de privacidad');

  const ConsentType(this.code, this.label);
  final String code;
  final String label;

  /// Title of the document itself, when the backend sends none.
  String get documentTitle => switch (this) {
        studyParticipation => 'Consentimiento informado del estudio',
        termsOfService => 'Condiciones de uso',
        privacyPolicy => 'Política de privacidad',
      };

  static ConsentType? of(Object? code) => values.where((t) => t.code == '$code').firstOrNull;
}

/// One row of the history the backend keeps (`ConsentimientoResource`).
class ConsentRecord {
  const ConsentRecord({required this.type, required this.version, this.grantedAt, this.affirmativeAction, this.withdrawnAt});
  final ConsentType type;
  final String version;
  final String? grantedAt;

  /// How it was recorded: `CASILLA_REGISTRO`, `BOTON_ACEPTAR`, `BOTON_RECONSENTIR` (D6), `CONSTANCIA_DE_LECTURA`,
  /// `CASILLA_SIN_VERSION_CONFIRMADA` or `CASILLA_SIN_DOCUMENTO_APROBADO`.
  final String? affirmativeAction;
  final String? withdrawnAt;

  /// The participation was recorded without an approved informed consent: the
  /// backend keeps the row but it is not valid evidence of informed consent.
  bool get withoutApprovedDocument => affirmativeAction == 'CASILLA_SIN_DOCUMENTO_APROBADO';

  /// The privacy policy was recorded as "informed", not as accepted.
  bool get acknowledgement => affirmativeAction == 'CONSTANCIA_DE_LECTURA';
}

/// D6: what the backend computes about a new version of the informed consent
/// (`studyReconsent` of `EstadoResource`, Backend #126). The app never infers
/// it by comparing versions: an editorial change, a withdrawn account or an
/// account without a valid earlier consent are never asked.
enum StudyReconsentStatus {
  /// Not a participant, withdrawn, inactive or without a valid earlier consent.
  notApplicable,

  /// Up to date, or the current version does not require a new consent.
  notRequired,

  /// The current version requires a new consent and it has not been given.
  pending;

  /// An unknown value is treated as «nothing to ask» (never a prompt by mistake).
  static StudyReconsentStatus of(Object? raw) => switch ('$raw') {
        'PENDING' => pending,
        'NOT_REQUIRED' => notRequired,
        _ => notApplicable,
      };
}

class StudyReconsent {
  const StudyReconsent({required this.status, this.acceptedVersion, this.currentVersion, this.requiredSince, this.deadline});
  final StudyReconsentStatus status;
  final String? acceptedVersion;
  final String? currentVersion;

  /// `effective-from` of the version that requires the new consent.
  final DateTime? requiredSince;

  /// Last day of the approved grace period (it still counts); null without one.
  final DateTime? deadline;

  /// Null when the backend does not send the field (before Backend #126).
  static StudyReconsent? fromJson(Object? json) {
    if (json is! Map) return null;
    DateTime? day(Object? v) => v is String && v.trim().isNotEmpty ? DateTime.tryParse(v.trim()) : null;
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    return StudyReconsent(
      status: StudyReconsentStatus.of(json['status']),
      acceptedVersion: text(json['acceptedVersion']),
      currentVersion: text(json['currentVersion']),
      requiredSince: day(json['requiredSince']),
      deadline: day(json['deadline']),
    );
  }

  /// Something to accept: `PENDING` with a version to accept.
  bool get isPending => status == StudyReconsentStatus.pending && currentVersion != null;

  /// The approved grace period is over ([today] is after [deadline]).
  bool expiredOn(DateTime today) {
    final d = deadline;
    if (!isPending || d == null) return false;
    return DateTime(today.year, today.month, today.day).isAfter(DateTime(d.year, d.month, d.day));
  }
}

/// `GET /api/v1/users/me/consents` (`EstadoResource`).
class ConsentStatus {
  const ConsentStatus({required this.currentVersions, required this.enforcedOnSignup, required this.history, this.studyReconsent});

  /// Current approved version of each document; null while there is none.
  final Map<ConsentType, String?> currentVersions;
  final bool enforcedOnSignup;
  final List<ConsentRecord> history;

  /// D6, computed by the backend; null with a backend before #126.
  final StudyReconsent? studyReconsent;

  factory ConsentStatus.fromJson(Json json) {
    final versions = json['currentVersions'] is Map ? Map<String, dynamic>.from(json['currentVersions'] as Map) : const <String, dynamic>{};
    return ConsentStatus(
      currentVersions: {for (final t in ConsentType.values) t: versions[t.code] as String?},
      enforcedOnSignup: json['enforcedOnSignup'] == true,
      history: [
        for (final row in jsonRows(json['history']))
          if (ConsentType.of(row['type']) case final type?)
            ConsentRecord(type: type, version: '${row['documentVersion']}', grantedAt: row['grantedAt'] as String?,
                affirmativeAction: row['affirmativeAction'] as String?, withdrawnAt: row['withdrawnAt'] as String?),
      ],
      studyReconsent: StudyReconsent.fromJson(json['studyReconsent']),
    );
  }

  /// The version of [type] this person accepted and did not withdraw.
  String? acceptedVersion(ConsentType type) => accepted(type)?.version;

  /// The last row of [type] not withdrawn, as the backend has it.
  ConsentRecord? accepted(ConsentType type) => history.where((r) => r.type == type && r.withdrawnAt == null).lastOrNull;

  /// Terms and privacy with an approved version not accepted yet. Empty while
  /// no document is approved (current state of the study): nothing is asked.
  List<ConsentType> get pendingDocuments => [
        for (final t in [ConsentType.termsOfService, ConsentType.privacyPolicy])
          if (currentVersions[t] != null && acceptedVersion(t) != currentVersions[t]) t,
      ];
}

class ConsentsRepository {
  ConsentsRepository(this._dio);
  final Dio _dio;
  static const path = '/users/me/consents';

  Future<ConsentStatus> status() async => ConsentStatus.fromJson(jsonMap((await _dio.get(path)).data));

  /// `POST /users/me/consents` `{type, documentVersion}`: only the current version.
  /// For `STUDY_PARTICIPATION` the backend accepts it only with `PENDING`
  /// (D6); a repeated request returns the same row (idempotent).
  Future<void> accept(ConsentType type, String version) => _dio.post(path, data: {'type': type.code, 'documentVersion': version});
}

final consentsRepositoryProvider = Provider((ref) => ConsentsRepository(ref.read(dioProvider)));

final consentStatusProvider = FutureProvider.autoDispose<ConsentStatus>((ref) => ref.read(consentsRepositoryProvider).status());
