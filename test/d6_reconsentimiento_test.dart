import 'package:dio/dio.dart';
import 'package:fitsense_mobile/app/router/app_routes.dart';
import 'package:fitsense_mobile/features/authentication/presentation/providers/auth_provider.dart';
import 'package:fitsense_mobile/features/consents/data/consents_repository.dart';
import 'package:fitsense_mobile/features/consents/data/document_text_repository.dart';
import 'package:fitsense_mobile/features/consents/domain/legal_documents.dart';
import 'package:fitsense_mobile/features/consents/presentation/consent_page.dart';
import 'package:fitsense_mobile/shared/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'support/consents_fakes.dart';
import 'support/welcome_fakes.dart';

/// D6-RECONSENTIMIENTO (docs/estudio/D6_RECONSENTIMIENTO.md, §6).
///
/// These tests pin what stays true for the screen of terms and privacy
/// (`/consentimientos`) whatever happens with the study consent: it never asks
/// for nor sends STUDY_PARTICIPATION. The D6 re-consent of Backend #126 has its
/// own screen and its own tests (test/d6_reconsent_contract_test.dart).
///
/// All versions are synthetic (`prueba-…`); none is an approved document.
Map<String, dynamic> _row(String type, String version, {String action = 'CASILLA_REGISTRO', String? withdrawnAt}) =>
    {'type': type, 'documentVersion': version, 'grantedAt': '2026-11-20T03:19:40Z', 'affirmativeAction': action, 'source': 'APP', 'withdrawnAt': withdrawnAt};

/// A participant who accepted `prueba-estudio-1` at sign-up; the backend now
/// publishes `prueba-estudio-2` (and, optionally, new terms).
Map<String, dynamic> _newStudyVersion({String? terms, String? privacy, bool withdrawn = false, List<Map<String, dynamic>> extra = const []}) => {
      'currentVersions': {'STUDY_PARTICIPATION': 'prueba-estudio-2', 'TERMS_OF_SERVICE': terms, 'PRIVACY_POLICY': privacy},
      'approvedDocuments': {'STUDY_PARTICIPATION': true, 'TERMS_OF_SERVICE': terms != null, 'PRIVACY_POLICY': privacy != null},
      'enforcedOnSignup': true,
      'history': [
        _row('STUDY_PARTICIPATION', 'prueba-estudio-1', withdrawnAt: withdrawn ? '2026-12-01T10:00:00Z' : null),
        ...extra,
      ],
    };

class _Texts extends DocumentTextRepository {
  _Texts() : super(Dio());
  @override
  Future<String> fetchRaw(String url) async => 'Texto sintético de prueba ($url). No es un documento aprobado.';
}

/// Signed-in account whose sign-out is only recorded (no storage, no network).
class _Account extends SignedIn {
  _Account({DateTime? withdrawnAt}) : super(7, true, withdrawnAt);
  static int logouts = 0;
  @override
  Future<void> logout() async => logouts++;
}

const _published = PublishedDocuments(enforcedOnSignup: true, documents: [
  LegalDocument(type: ConsentType.termsOfService, title: 'Condiciones de uso', url: 'https://docs.test/terminos', version: 'prueba-terminos-2'),
  LegalDocument(type: ConsentType.privacyPolicy, title: 'Política de privacidad', url: 'https://docs.test/privacidad', version: 'prueba-privacidad-1'),
  LegalDocument(type: ConsentType.studyParticipation, title: 'Consentimiento informado', url: 'https://docs.test/estudio', version: 'prueba-estudio-2'),
]);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    _Account.logouts = 0;
  });

  group('current contract: a new study consent version never re-enrols anybody', () {
    test('R-01 an active participant with an older study version is not asked anything by the app', () {
      final status = ConsentStatus.fromJson(_newStudyVersion());
      expect(status.currentVersions[ConsentType.studyParticipation], 'prueba-estudio-2');
      expect(status.acceptedVersion(ConsentType.studyParticipation), 'prueba-estudio-1', reason: 'the history keeps what was accepted');
      expect(status.pendingDocuments, isEmpty,
          reason: 'pendingDocuments covers terms and privacy only; the re-consent is decided by the backend (studyReconsent), never inferred');
    });

    test('R-02 a withdrawn participant is never asked to accept the study again', () {
      final status = ConsentStatus.fromJson(_newStudyVersion(withdrawn: true, terms: 'prueba-terminos-2'));
      expect(status.accepted(ConsentType.studyParticipation), isNull, reason: 'the withdrawn row is not an active consent');
      expect(status.pendingDocuments, [ConsentType.termsOfService], reason: 'only the service documents; never the research consent');
      expect(status.pendingDocuments, isNot(contains(ConsentType.studyParticipation)));
    });

    test('R-03 terms, privacy and research participation stay three separate authorisations', () {
      expect(ConsentType.values.map((t) => t.code).toSet(), {'TERMS_OF_SERVICE', 'PRIVACY_POLICY', 'STUDY_PARTICIPATION'});
      final status = ConsentStatus.fromJson(_newStudyVersion(terms: 'prueba-terminos-2', privacy: 'prueba-privacidad-1', extra: [
        _row('TERMS_OF_SERVICE', 'prueba-terminos-1', action: 'BOTON_ACEPTAR'),
        _row('PRIVACY_POLICY', 'prueba-privacidad-1', action: 'CONSTANCIA_DE_LECTURA'),
      ]));
      expect(status.pendingDocuments, [ConsentType.termsOfService], reason: 'each type is compared with its own current version');
      expect(status.accepted(ConsentType.privacyPolicy)!.acknowledgement, isTrue);
      expect(status.accepted(ConsentType.studyParticipation)!.version, 'prueba-estudio-1');
    });

    test('R-04 a new research consent alone does not stop the account at sign-in', () {
      // AccountSetupPage only sends to /consentimientos when pendingDocuments is not empty.
      expect(ConsentStatus.fromJson(_newStudyVersion()).pendingDocuments, isEmpty);
      expect(ConsentStatus.fromJson(_newStudyVersion(withdrawn: true)).pendingDocuments, isEmpty);
    });
  });

  group('screen of new versions: never asks for the study and never a dead end', () {
    Future<(ConsentsStub, GoRouter)> open(WidgetTester tester, Map<String, dynamic> json, {DateTime? withdrawnAt, bool fails = false}) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final stub = ConsentsStub(json, fails: fails);
      final router = GoRouter(initialLocation: AppRoutes.consents, routes: [
        GoRoute(path: AppRoutes.consents, builder: (_, __) => const ConsentPage()),
        GoRoute(path: AppRoutes.accountSetup, builder: (_, __) => const Scaffold(body: Text('Preparando cuenta'))),
        GoRoute(path: AppRoutes.participationPrivacy, builder: (_, __) => const Scaffold(body: Text('Pantalla de retirada y eliminación'))),
        GoRoute(path: AppRoutes.login, builder: (_, __) => const Scaffold(body: Text('Pantalla de acceso'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(overrides: [
        authViewModelProvider.overrideWith(() => _Account(withdrawnAt: withdrawnAt)),
        consentsRepositoryProvider.overrideWithValue(stub),
        publishedDocumentsProvider.overrideWith((ref) async => _published),
        documentTextRepositoryProvider.overrideWithValue(_Texts()),
      ], child: MaterialApp.router(routerConfig: router, theme: AppTheme.light)));
      await tester.pumpAndSettle();
      return (stub, router);
    }

    testWidgets('R-05 new terms and a new study version: one box (terms), never one for the study', (tester) async {
      final (stub, _) = await open(tester, _newStudyVersion(terms: 'prueba-terminos-2'));
      expect(find.byType(Checkbox), findsOneWidget);
      expect(find.byKey(const Key('accept-TERMS_OF_SERVICE')), findsOneWidget);
      expect(find.byKey(const Key('accept-STUDY_PARTICIPATION')), findsNothing);
      expect(find.textContaining('prueba-estudio-2', findRichText: true), findsNothing);
      await tester.tap(find.byKey(const Key('accept-TERMS_OF_SERVICE')));
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(stub.accepted, ['TERMS_OF_SERVICE=prueba-terminos-2'], reason: 'nothing is ever sent for STUDY_PARTICIPATION');
    });

    testWidgets('R-06 withdrawal and account deletion stay reachable without accepting anything', (tester) async {
      final (stub, router) = await open(tester, _newStudyVersion(terms: 'prueba-terminos-2'));
      expect(find.byKey(const Key('consent-exits')), findsOneWidget);
      expect(find.textContaining('puedes retirarte del estudio o eliminar tu cuenta'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('consent-participation-privacy')));
      await tester.tap(find.byKey(const Key('consent-participation-privacy')));
      await tester.pumpAndSettle();
      expect(find.text('Pantalla de retirada y eliminación'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('accept-TERMS_OF_SERVICE')), findsOneWidget, reason: 'back on the same screen, nothing accepted');
      expect(stub.accepted, isEmpty);
    });

    testWidgets('R-07 a withdrawn participant can leave by signing out; nothing is accepted and no re-enrolment is offered', (tester) async {
      final (stub, _) = await open(tester, _newStudyVersion(terms: 'prueba-terminos-2', withdrawn: true), withdrawnAt: DateTime.utc(2026, 12, 1));
      expect(find.byKey(const Key('accept-STUDY_PARTICIPATION')), findsNothing);
      expect(find.textContaining('participar', findRichText: true), findsNothing, reason: 'no invitation to rejoin');
      await tester.ensureVisible(find.byKey(const Key('consent-sign-out')));
      await tester.tap(find.byKey(const Key('consent-sign-out')));
      await tester.pumpAndSettle();
      expect(_Account.logouts, 1);
      expect(find.text('Pantalla de acceso'), findsOneWidget);
      expect(stub.accepted, isEmpty);
    });

    testWidgets('R-08 if the consents check fails, the exits are still there next to «Reintentar»', (tester) async {
      await open(tester, _newStudyVersion(terms: 'prueba-terminos-2'), fails: true);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.byKey(const Key('consent-participation-privacy')), findsOneWidget);
      expect(find.byKey(const Key('consent-sign-out')), findsOneWidget);
    });
  });
}
