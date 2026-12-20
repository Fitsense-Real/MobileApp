import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fitsense_mobile/app/router/app_routes.dart';
import 'package:fitsense_mobile/core/api/api_error.dart';
import 'package:fitsense_mobile/core/config/study_config.dart';
import 'package:fitsense_mobile/features/authentication/domain/entities/user.dart';
import 'package:fitsense_mobile/features/authentication/presentation/providers/auth_provider.dart';
import 'package:fitsense_mobile/features/consents/data/consents_repository.dart';
import 'package:fitsense_mobile/features/consents/data/document_text_repository.dart';
import 'package:fitsense_mobile/features/consents/domain/legal_documents.dart';
import 'package:fitsense_mobile/features/consents/presentation/study_reconsent_page.dart';
import 'package:fitsense_mobile/features/onboarding/data/profile_repository.dart';
import 'package:fitsense_mobile/features/plans/data/plan_repository.dart';
import 'package:fitsense_mobile/features/plans/presentation/account_setup_page.dart';
import 'package:fitsense_mobile/features/welcome/data/plan_generation_repository.dart';
import 'package:fitsense_mobile/features/welcome/presentation/first_plan_generation_controller.dart';
import 'package:fitsense_mobile/shared/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'support/welcome_fakes.dart';

/// D6 integration with the contract Backend implemented (#126, generation
/// 9bbc1454; docs/FitSense/d6_reconsentimiento/PREPARACION_TECNICA_D6.md).
/// R-09…R-15 of docs/estudio/D6_RECONSENTIMIENTO.md §6.2 plus the contract
/// fixtures. Versions and accounts are synthetic; nothing reaches a server.

/// `GET /users/me/consents` exactly as Backend 9bbc1454 answered in its staging
/// rehearsal (evidencia/ensayo_staging/ia_apagada/consents.json, synthetic account).
const backendRehearsal =
    '{"currentVersions":{"STUDY_PARTICIPATION":"MVP-1.0","TERMS_OF_SERVICE":null,"PRIVACY_POLICY":null},'
    '"approvedDocuments":{"STUDY_PARTICIPATION":false,"TERMS_OF_SERVICE":false,"PRIVACY_POLICY":false},'
    '"enforcedOnSignup":false,"history":[{"type":"STUDY_PARTICIPATION","documentVersion":"MVP-1.0",'
    '"grantedAt":"2026-12-19T04:33:50.111985Z","affirmativeAction":"CASILLA_SIN_DOCUMENTO_APROBADO","source":"APP","withdrawnAt":null}],'
    '"studyReconsent":{"status":"NOT_APPLICABLE","acceptedVersion":null,"currentVersion":null,"requiredSince":null,"deadline":null}}';

/// A participant with a valid `prueba-estudio-1`; the backend computes PENDING for `prueba-estudio-2`.
Map<String, dynamic> pendingJson({String? deadline = '2027-03-31', String? terms, Object? reconsent = const {}}) => {
      'currentVersions': {'STUDY_PARTICIPATION': 'prueba-estudio-2', 'TERMS_OF_SERVICE': terms, 'PRIVACY_POLICY': null},
      'approvedDocuments': {'STUDY_PARTICIPATION': true, 'TERMS_OF_SERVICE': terms != null, 'PRIVACY_POLICY': false},
      'enforcedOnSignup': true,
      'history': [
        {'type': 'STUDY_PARTICIPATION', 'documentVersion': 'prueba-estudio-1', 'grantedAt': '2026-11-20T03:19:40Z', 'affirmativeAction': 'CASILLA_REGISTRO', 'source': 'APP', 'withdrawnAt': null},
      ],
      'studyReconsent': reconsent is Map && reconsent.isEmpty
          ? {'status': 'PENDING', 'acceptedVersion': 'prueba-estudio-1', 'currentVersion': 'prueba-estudio-2', 'requiredSince': '2027-03-01', 'deadline': deadline}
          : reconsent,
    };

DioException rejected(int status, String code, {String message = 'Rechazado.', Map<String, String>? headers}) {
  final options = RequestOptions(path: ConsentsRepository.path, method: 'POST');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response(
      requestOptions: options,
      statusCode: status,
      data: {'status': status, 'message': message, 'details': [code]},
      headers: Headers.fromMap({for (final e in (headers ?? const {}).entries) e.key: [e.value]}),
    ),
  );
}

class _Consents extends ConsentsRepository {
  _Consents(this.json, {this.failures = const []}) : super(Dio());
  Map<String, dynamic> json;
  final List<Object> failures;
  final accepted = <String>[];
  Completer<void>? hold;
  @override
  Future<ConsentStatus> status() async => ConsentStatus.fromJson(json);
  @override
  Future<void> accept(ConsentType type, String version) async {
    accepted.add('${type.code}=$version');
    if (hold != null) await hold!.future;
    if (accepted.length <= failures.length) throw failures[accepted.length - 1];
  }
}

class _Texts extends DocumentTextRepository {
  _Texts() : super(Dio());
  @override
  Future<String> fetchRaw(String url) async => 'Texto sintético de prueba ($url). No es un documento aprobado.';
}

class _Account extends SignedIn {
  _Account({DateTime? withdrawnAt}) : super(7, true, withdrawnAt);
  static int logouts = 0;
  static int withdrawals = 0;
  @override
  Future<void> logout() async => logouts++;
  @override
  Future<void> withdrawFromStudy() async {
    withdrawals++;
    final u = state.user!;
    state = state.copyWith(user: User(id: u.id, firstName: u.firstName, lastName: u.lastName, email: u.email, timezone: u.timezone,
        studyParticipant: true, participantCode: u.participantCode, enrolledAt: u.enrolledAt, withdrawnAt: DateTime.utc(2027, 3, 5)));
  }
}

const _published = PublishedDocuments(enforcedOnSignup: true, documents: [
  LegalDocument(type: ConsentType.studyParticipation, title: 'Consentimiento informado', url: 'https://docs.test/estudio-2', version: 'prueba-estudio-2'),
]);

class _Profile extends ProfileRepository {
  _Profile() : super(Dio());
  @override
  Future<Map<String, dynamic>?> fetch() async => {'birthDate': '1995-05-20'};
}

class _Plan extends PlanRepository {
  _Plan() : super(Dio());
  @override
  Future<Map<String, dynamic>?> current() async => {'planId': 1};
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    _Account.logouts = 0;
    _Account.withdrawals = 0;
    StudyConfig.debugReconsentEnabled = null;
  });
  tearDown(() => StudyConfig.debugReconsentEnabled = null);

  group('contract of Backend #126 (model)', () {
    test('C-01 the answer of the backend rehearsal parses: NOT_APPLICABLE, nothing to ask', () {
      final status = ConsentStatus.fromJson(jsonDecode(backendRehearsal) as Map<String, dynamic>);
      expect(status.studyReconsent, isNotNull);
      expect(status.studyReconsent!.status, StudyReconsentStatus.notApplicable);
      expect(status.studyReconsent!.isPending, isFalse);
      StudyConfig.debugReconsentEnabled = true;
      expect(shouldAskReconsent(status, withdrawn: false, postponed: false), isFalse);
    });

    test('R-09 a backend before #126 (no studyReconsent): exactly the previous behaviour', () {
      final json = pendingJson()..remove('studyReconsent');
      final status = ConsentStatus.fromJson(json);
      expect(status.studyReconsent, isNull);
      StudyConfig.debugReconsentEnabled = true;
      expect(shouldAskReconsent(status, withdrawn: false, postponed: false), isFalse, reason: 'never inferred from the versions');
      expect(status.pendingDocuments, isEmpty);
    });

    test('C-02 PENDING with its dates; the deadline day still counts; without a deadline it never expires', () {
      final r = ConsentStatus.fromJson(pendingJson()).studyReconsent!;
      expect(r.isPending, isTrue);
      expect((r.acceptedVersion, r.currentVersion), ('prueba-estudio-1', 'prueba-estudio-2'));
      expect(r.requiredSince, DateTime(2027, 3, 1));
      expect(r.deadline, DateTime(2027, 3, 31));
      expect(r.expiredOn(DateTime(2027, 3, 31, 23, 59)), isFalse);
      expect(r.expiredOn(DateTime(2027, 4, 1)), isTrue);
      expect(ConsentStatus.fromJson(pendingJson(deadline: null)).studyReconsent!.expiredOn(DateTime(2030)), isFalse);
    });

    test('C-03 an unknown status or PENDING without a version is never a prompt', () {
      expect(StudyReconsent.fromJson({'status': 'SOMETHING_NEW'})!.status, StudyReconsentStatus.notApplicable);
      expect(StudyReconsent.fromJson({'status': 'PENDING', 'currentVersion': null})!.isPending, isFalse);
      expect(StudyReconsent.fromJson('PENDING'), isNull);
    });

    test('C-04 off by default; on, only PENDING, never withdrawn, never after «Ahora no»', () {
      final pending = ConsentStatus.fromJson(pendingJson());
      expect(StudyConfig.reconsentEnabled, isFalse, reason: 'STUDY_RECONSENT_ENABLED is false unless the build turns it on');
      expect(shouldAskReconsent(pending, withdrawn: false, postponed: false), isFalse);
      StudyConfig.debugReconsentEnabled = true;
      expect(shouldAskReconsent(pending, withdrawn: false, postponed: false), isTrue);
      expect(shouldAskReconsent(pending, withdrawn: true, postponed: false), isFalse, reason: 'R-12');
      expect(shouldAskReconsent(pending, withdrawn: false, postponed: true), isFalse);
      final notRequired = ConsentStatus.fromJson(pendingJson(reconsent: {'status': 'NOT_REQUIRED', 'acceptedVersion': 'prueba-estudio-2', 'currentVersion': 'prueba-estudio-2'}));
      expect(shouldAskReconsent(notRequired, withdrawn: false, postponed: false), isFalse);
    });

    test('C-05 B6: details[1] RECONSENTIMIENTO_PENDIENTE is read; details[0] stays PARTICIPACION_NO_VIGENTE', () {
      final options = RequestOptions(path: '/users/me/plans/generate');
      final e = DioException(requestOptions: options, type: DioExceptionType.badResponse, response: Response(requestOptions: options, statusCode: 422,
          data: {'status': 422, 'message': 'Tu cuenta no tiene una participacion activa en el estudio.', 'details': ['PARTICIPACION_NO_VIGENTE', 'RECONSENTIMIENTO_PENDIENTE']}));
      expect(apiErrorCode(e), 'PARTICIPACION_NO_VIGENTE');
      expect(apiErrorReason(e), 'RECONSENTIMIENTO_PENDIENTE');
      expect(apiError(e), isNot(contains('RECONSENTIMIENTO_PENDIENTE')), reason: 'codes are for the app, not for people');
      expect(apiErrorReason(rejected(422, 'PARTICIPACION_NO_VIGENTE')), isNull, reason: 'older backend: no reason');
      const state = FirstPlanGenerationState(error: 'x', errorCode: 'PARTICIPACION_NO_VIGENTE', errorReason: 'RECONSENTIMIENTO_PENDIENTE');
      expect(state.reconsentPending, isTrue);
      expect(const FirstPlanGenerationState(error: 'x', errorCode: 'PARTICIPACION_NO_VIGENTE').reconsentPending, isFalse);
    });
  });

  group('re-consent screen', () {
    Future<(_Consents, GoRouter, ProviderContainer)> open(WidgetTester tester, _Consents consents, {DateTime? today, DateTime? withdrawnAt, PublishedDocuments documents = _published}) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      StudyConfig.debugReconsentEnabled = true;
      final router = GoRouter(initialLocation: AppRoutes.studyReconsent, routes: [
        GoRoute(path: AppRoutes.studyReconsent, builder: (_, __) => StudyReconsentPage(today: today ?? DateTime(2027, 3, 10))),
        GoRoute(path: AppRoutes.accountSetup, builder: (_, __) => const Scaffold(body: Text('Preparando cuenta'))),
        GoRoute(path: AppRoutes.participationPrivacy, builder: (_, __) => const Scaffold(body: Text('Pantalla de retirada y eliminación'))),
        GoRoute(path: AppRoutes.login, builder: (_, __) => const Scaffold(body: Text('Pantalla de acceso'))),
      ]);
      addTearDown(router.dispose);
      final container = ProviderContainer(overrides: [
        authViewModelProvider.overrideWith(() => _Account(withdrawnAt: withdrawnAt)),
        consentsRepositoryProvider.overrideWithValue(consents),
        publishedDocumentsProvider.overrideWith((ref) async => documents),
        documentTextRepositoryProvider.overrideWithValue(_Texts()),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp.router(routerConfig: router, theme: AppTheme.light)));
      await tester.pumpAndSettle();
      return (consents, router, container);
    }

    Checkbox box(WidgetTester tester) => tester.widget<Checkbox>(find.byKey(const Key('accept-reconsent')));
    FilledButton acceptButton(WidgetTester tester) => tester.widget<FilledButton>(find.descendant(of: find.byKey(const Key('reconsent-accept')), matching: find.byType(FilledButton)));

    Future<void> readDocument(WidgetTester tester) async {
      final sentence = find.byKey(const Key('read-STUDY_PARTICIPATION'));
      await tester.ensureVisible(sentence);
      await tester.tapOnText(find.textRange.ofSubstring('Consentimiento informado', descendentOf: sentence));
      await tester.pumpAndSettle();
      expect(find.text('Versión prueba-estudio-2'), findsOneWidget, reason: 'the exact version that will be accepted');
      await tester.tap(find.byTooltip('Volver').last);
      await tester.pumpAndSettle();
    }

    Future<void> tapKey(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('R-10 one unchecked box, disabled until the document is read; accepts exactly the current version', (tester) async {
      final (stub, _, _) = await open(tester, _Consents(pendingJson()));
      expect(find.byType(Checkbox), findsOneWidget, reason: 'only the research consent; never terms or privacy here');
      expect(box(tester).value, isFalse, reason: 'never pre-checked');
      expect(box(tester).onChanged, isNull, reason: 'read before accepting');
      expect(acceptButton(tester).onPressed, isNull);
      expect(find.textContaining('tú aceptaste la versión prueba-estudio-1'), findsOneWidget);
      expect(find.textContaining('Puedes aceptarla hasta el 31/03/2027'), findsOneWidget);
      await readDocument(tester);
      expect(box(tester).value, isFalse, reason: 'reading is not accepting');
      await tapKey(tester, 'accept-reconsent');
      await tapKey(tester, 'reconsent-accept');
      expect(stub.accepted, ['STUDY_PARTICIPATION=prueba-estudio-2']);
      expect(find.text('Preparando cuenta'), findsOneWidget);
    });

    testWidgets('idempotence on the app side: a double tap sends one request', (tester) async {
      final stub = _Consents(pendingJson())..hold = Completer<void>();
      await open(tester, stub);
      await readDocument(tester);
      await tapKey(tester, 'accept-reconsent');
      await tester.ensureVisible(find.byKey(const Key('reconsent-accept')));
      await tester.tap(find.byKey(const Key('reconsent-accept')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('reconsent-accept')), warnIfMissed: false);
      await tester.pump();
      expect(stub.accepted, hasLength(1));
      stub.hold!.complete();
      await tester.pumpAndSettle();
      expect(stub.accepted, hasLength(1));
    });

    testWidgets('R-11 VERSION_NO_VIGENTE: says so, unchecks and asks to read the current version again', (tester) async {
      final stub = _Consents(pendingJson(), failures: [rejected(422, 'VERSION_NO_VIGENTE', message: 'La version aceptada de STUDY_PARTICIPATION no es la vigente (prueba-estudio-3).')]);
      await open(tester, stub);
      await readDocument(tester);
      await tapKey(tester, 'accept-reconsent');
      await tapKey(tester, 'reconsent-accept');
      expect(find.textContaining('Se publicó otra versión'), findsOneWidget);
      expect(box(tester).value, isFalse);
      expect(box(tester).onChanged, isNull, reason: 'the new version has to be read first');
    });

    testWidgets('R-13 REINCORPORACION_NO_PERMITIDA: explains, no retry, exits stay', (tester) async {
      final stub = _Consents(pendingJson(), failures: [rejected(422, 'REINCORPORACION_NO_PERMITIDA')]);
      await open(tester, stub);
      await readDocument(tester);
      await tapKey(tester, 'accept-reconsent');
      await tapKey(tester, 'reconsent-accept');
      expect(find.textContaining('no se puede reanudar desde la app'), findsOneWidget);
      expect(acceptButton(tester).onPressed, isNull);
      expect(find.byKey(const Key('reconsent-sign-out')), findsOneWidget);
    });

    testWidgets('RECONSENTIMIENTO_NO_REQUERIDO: nothing pending any more, carry on', (tester) async {
      final stub = _Consents(pendingJson(), failures: [rejected(422, 'RECONSENTIMIENTO_NO_REQUERIDO')]);
      await open(tester, stub);
      await readDocument(tester);
      await tapKey(tester, 'accept-reconsent');
      await tapKey(tester, 'reconsent-accept');
      expect(find.text('Preparando cuenta'), findsOneWidget);
    });

    testWidgets('429 and no connection: the message, the box stays as it was, nothing accepted twice', (tester) async {
      final stub = _Consents(pendingJson(), failures: [
        rejected(429, 'DEMASIADAS_SOLICITUDES', message: 'Demasiadas solicitudes.', headers: {'retry-after': '120'}),
        DioException(requestOptions: RequestOptions(path: ConsentsRepository.path), type: DioExceptionType.connectionError),
      ]);
      await open(tester, stub);
      await readDocument(tester);
      await tapKey(tester, 'accept-reconsent');
      await tapKey(tester, 'reconsent-accept');
      expect(find.textContaining('Podrás intentarlo de nuevo en 2 minutos'), findsOneWidget);
      await tapKey(tester, 'reconsent-accept');
      expect(find.textContaining(connectionErrorMessage()), findsOneWidget);
      await tapKey(tester, 'reconsent-accept');
      expect(stub.accepted, hasLength(3));
      expect(find.text('Preparando cuenta'), findsOneWidget);
    });

    testWidgets('R-14 «Retirarme del estudio» uses the existing withdrawal (with its dialog), never the deletion', (tester) async {
      final (stub, _, _) = await open(tester, _Consents(pendingJson()));
      await tapKey(tester, 'reconsent-withdraw');
      expect(find.text('¿Retirarte del estudio?'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(_Account.withdrawals, 0, reason: 'nothing without confirmation');
      await tapKey(tester, 'reconsent-withdraw');
      await tester.tap(find.text('Sí, retirarme'));
      await tester.pumpAndSettle();
      expect(_Account.withdrawals, 1);
      expect(stub.accepted, isEmpty);
      expect(find.text('Preparando cuenta'), findsOneWidget);
    });

    testWidgets('R-14 deletion is reachable through «Participación y privacidad»; sign-out works; nothing accepted', (tester) async {
      final (stub, router, _) = await open(tester, _Consents(pendingJson()));
      await tapKey(tester, 'reconsent-participation-privacy');
      expect(find.text('Pantalla de retirada y eliminación'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      await tapKey(tester, 'reconsent-sign-out');
      expect(_Account.logouts, 1);
      expect(find.text('Pantalla de acceso'), findsOneWidget);
      expect(stub.accepted, isEmpty);
    });

    testWidgets('«Ahora no» is always there, also after the deadline, and is remembered until the app starts again', (tester) async {
      final (_, _, container) = await open(tester, _Consents(pendingJson()), today: DateTime(2027, 4, 2));
      expect(find.textContaining('El plazo para aceptarla terminó el 31/03/2027'), findsOneWidget);
      expect(find.textContaining('puedes seguir consultando tu cuenta'), findsOneWidget);
      await tapKey(tester, 'reconsent-later');
      expect(container.read(reconsentPostponedProvider), isTrue);
      expect(find.text('Preparando cuenta'), findsOneWidget);
    });

    testWidgets('a version not published as a readable document cannot be accepted', (tester) async {
      final (stub, _, _) = await open(tester, _Consents(pendingJson()), documents: const PublishedDocuments());
      expect(find.textContaining('no está publicado para leerlo en la app'), findsOneWidget);
      expect(box(tester).onChanged, isNull);
      expect(stub.accepted, isEmpty);
    });

    testWidgets('R-12 a withdrawn account opening the route sees nothing to accept', (tester) async {
      final (stub, _, _) = await open(tester, _Consents(pendingJson()), withdrawnAt: DateTime.utc(2027, 3, 2));
      expect(find.text('No tienes nada pendiente'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(stub.accepted, isEmpty);
    });
  });

  group('sign-in routing (AccountSetupPage)', () {
    Future<void> open(WidgetTester tester, Map<String, dynamic> json, {bool enabled = true, DateTime? withdrawnAt}) async {
      tester.view.physicalSize = const Size(1080, 4800);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      StudyConfig.debugReconsentEnabled = enabled;
      final router = GoRouter(initialLocation: AppRoutes.accountSetup, routes: [
        GoRoute(path: AppRoutes.accountSetup, builder: (_, __) => const AccountSetupPage()),
        GoRoute(path: AppRoutes.consents, builder: (_, __) => const Scaffold(body: Text('Condiciones y privacidad'))),
        GoRoute(path: AppRoutes.studyReconsent, builder: (_, __) => const Scaffold(body: Text('Reconsentimiento'))),
        GoRoute(path: '/dashboard', builder: (_, __) => const Scaffold(body: Text('Inicio'))),
        GoRoute(path: '/onboarding', builder: (_, __) => const Scaffold(body: Text('Crear perfil'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(overrides: [
        authViewModelProvider.overrideWith(() => _Account(withdrawnAt: withdrawnAt)),
        consentsRepositoryProvider.overrideWithValue(_Consents(json)),
        profileRepositoryProvider.overrideWithValue(_Profile()),
        planRepositoryProvider.overrideWithValue(_Plan()),
        planGenerationRepositoryProvider.overrideWithValue(FakeGeneration()),
      ], child: MaterialApp.router(routerConfig: router)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }

    testWidgets('R-09 off (default build): PENDING from the backend asks nothing; the account enters as before', (tester) async {
      await open(tester, pendingJson(), enabled: false);
      expect(find.text('Inicio'), findsOneWidget);
    });

    testWidgets('on: PENDING opens the re-consent screen', (tester) async {
      await open(tester, pendingJson());
      expect(find.text('Reconsentimiento'), findsOneWidget);
    });

    testWidgets('R-12 on: a withdrawn account is never asked, even with a stale PENDING', (tester) async {
      await open(tester, pendingJson(), withdrawnAt: DateTime.utc(2027, 3, 2));
      expect(find.text('Reconsentimiento'), findsNothing);
    });

    testWidgets('R-15 on: new terms and a re-consent at once: the terms first, on their own screen', (tester) async {
      await open(tester, pendingJson(terms: 'prueba-terminos-2'));
      expect(find.text('Condiciones y privacidad'), findsOneWidget);
      expect(find.text('Reconsentimiento'), findsNothing);
    });

    testWidgets('on: NOT_APPLICABLE (the backend rehearsal answer) asks nothing', (tester) async {
      await open(tester, jsonDecode(backendRehearsal) as Map<String, dynamic>);
      expect(find.text('Inicio'), findsOneWidget);
    });
  });
}
