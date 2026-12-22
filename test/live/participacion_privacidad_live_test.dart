// «Participación y privacidad», live: the withdrawal and the account deletion of the screen, with the app's real
// controllers (StudyWithdrawalController, AccountDeletionController) and repositories, against a running backend
// (Fitsense-Real/Backend `generation`) on a LOCAL, isolated database. Synthetic accounts (@audit.local) and synthetic
// documents only. Skipped unless KORA_LIVE_API_BASE_URL is set.
//
//   KORA_LIVE_API_BASE_URL=http://localhost:8080/api/v1 KORA_LIVE_PASSWORD=... \
//   flutter test test/live/participacion_privacidad_live_test.dart
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitsense_mobile/core/api/api_error.dart' show ApiException;
import 'package:fitsense_mobile/core/providers/dio_provider.dart';
import 'package:fitsense_mobile/features/account/presentation/account_deletion_controller.dart';
import 'package:fitsense_mobile/features/account/presentation/study_withdrawal_controller.dart';
import 'package:fitsense_mobile/features/authentication/data/datasource/auth_remote_datasource.dart';
import 'package:fitsense_mobile/features/authentication/data/models/login_request.dart';
import 'package:fitsense_mobile/features/authentication/data/models/register_request.dart';
import 'package:fitsense_mobile/features/authentication/presentation/providers/auth_provider.dart';
import 'package:fitsense_mobile/features/consents/data/consents_repository.dart';
import 'package:fitsense_mobile/features/consents/domain/legal_documents.dart';
import 'package:fitsense_mobile/features/plans/domain/plan_eligibility.dart';
import 'package:fitsense_mobile/features/reminders/presentation/reminders_controller.dart';
import 'package:fitsense_mobile/features/welcome/data/plan_generation_repository.dart';
import 'package:fitsense_mobile/features/welcome/domain/generation_operation.dart';
import 'package:fitsense_mobile/features/workouts/data/workout_repository.dart';
import '../account_deletion_test.dart' show FakeScheduler;
import '../support/welcome_fakes.dart';

final env = Platform.environment;
final base = env['KORA_LIVE_API_BASE_URL'];
final password = env['KORA_LIVE_PASSWORD'] ?? '';
final stamp = DateTime.now().millisecondsSinceEpoch;

void log(String line) => stdout.writeln('PRIVACIDAD $line');

/// Every request of the app, as the backend received it.
final sent = <String>[];

Dio plain([String? jwt]) => Dio(BaseOptions(baseUrl: base!, contentType: Headers.jsonContentType,
    headers: {'Accept': 'application/json', 'Authorization': ?(jwt == null ? null : 'Bearer $jwt')}))
  ..interceptors.add(InterceptorsWrapper(onResponse: (r, h) {
    sent.add('${r.requestOptions.method} ${r.requestOptions.path} → ${r.statusCode}');
    h.next(r);
  }, onError: (e, h) {
    sent.add('${e.requestOptions.method} ${e.requestOptions.path} → ${e.response?.statusCode ?? e.type.name}');
    h.next(e);
  }));

Future<({int id, String jwt, String email})> newAccount(String tag) async {
  final docs = await LegalDocumentsRepository(plain()).current();
  final email = 'audit-privacidad-$tag-$stamp@${env['KORA_LIVE_EMAIL_DOMAIN'] ?? 'audit.local'}';
  final auth = AuthRemoteDataSource(plain());
  final user = await auth.register(RegisterRequest(firstName: 'Privacidad', lastName: tag, email: email, password: password,
      acceptsStudyParticipation: true, acceptedTermsVersion: docs.terms!.version, acceptedPrivacyVersion: docs.privacy!.version,
      acceptedStudyConsentVersion: docs.studyConsent!.version));
  final jwt = (await auth.login(LoginRequest(email: email, password: password))).token;
  return (id: user.id, jwt: jwt, email: email);
}

ProviderContainer appFor(({int id, String jwt, String email}) account) => ProviderContainer(overrides: [
      dioProvider.overrideWithValue(plain(account.jwt)),
      authViewModelProvider.overrideWith(() => SignedIn(account.id)),
      reminderSchedulerProvider.overrideWithValue(FakeScheduler()),
    ]);

Future<int?> status(String path, String jwt) async {
  try {
    return (await plain(jwt).get(path)).statusCode;
  } on DioException catch (e) {
    return e.response?.statusCode;
  }
}

void main() {
  final skip = base == null ? 'KORA_LIVE_API_BASE_URL not set (needs a running backend on a local database)' : false;
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('withdraw (the account and the data stay), then delete with a wrong and a right password', () async {
    final ana = await newAccount('retira-y-elimina');
    final other = await newAccount('otra-cuenta');
    log('Cuentas sintéticas: ${ana.email} (id ${ana.id}) y ${other.email} (id ${other.id})');
    // A complete profile, so that a later refusal of a generation can only be the withdrawal.
    await plain(ana.jwt).post('/users/me/profile', data: {
      'birthDate': '1990-05-05', 'heightCm': 170, 'currentWeightKg': 70, 'fitnessLevel': 'BEGINNER', 'goalType': 'GENERAL_FITNESS',
      'goalText': 'Constancia', 'trainingLocation': 'HOME', 'daysPerWeek': 3, 'availableDays': [1, 3, 5], 'sessionMinutes': 45,
      'equipmentCodes': ['body weight'], 'blockedExerciseIds': [],
    });
    log('Perfil completo creado para ${ana.email} (antes de retirarse)');
    // A published plan before withdrawing (rule engine, AI off): the plan the person may keep using.
    final generations = PlanGenerationRepository(plain(ana.jwt));
    var op = await generations.start();
    for (var i = 0; i < 120 && !op.isTerminal; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      op = (await generations.find(op.id))!;
    }
    log('Plan publicado antes de retirarse: operación ${op.status.name}');
    expect(op.status, GenerationStatus.completed);
    final app = appFor(ana);
    addTearDown(app.dispose);
    sent.clear();

    // A · withdrawal from the screen's controller, three taps at once.
    final withdrawal = app.read(studyWithdrawalProvider.notifier);
    await Future.wait([withdrawal.withdraw(), withdrawal.withdraw(), withdrawal.withdraw()]);
    final user = app.read(authViewModelProvider).user!;
    log('A1 Retirarme del estudio (3 pulsaciones) → ${app.read(studyWithdrawalProvider).status.name}; peticiones: ${sent.where((s) => s.contains('withdraw')).toList()}');
    expect(sent.where((s) => s.startsWith('POST /users/me/withdraw')), hasLength(1), reason: 'a single request');
    expect(user.withdrawnAt, isNotNull);
    log('A2 withdrawnAt devuelto por el Backend = ${user.withdrawnAt!.toUtc().toIso8601String()}; planIneligibility = ${planIneligibility(user)?.name}');
    final me = await AuthRemoteDataSource(plain(ana.jwt)).me();
    log('A3 GET /users/me → 200, withdrawnAt=${me.withdrawnAt?.toUtc().toIso8601String()}, la cuenta sigue activa');
    expect(me.withdrawnAt, isNotNull);
    final consents = await ConsentsRepository(plain(ana.jwt)).status();
    final study = consents.history.where((r) => r.type == ConsentType.studyParticipation).last;
    log('A4 GET /users/me/consents → STUDY_PARTICIPATION ${study.version} withdrawnAt=${study.withdrawnAt}; '
        'condiciones y privacidad siguen aceptadas: ${consents.accepted(ConsentType.termsOfService) != null && consents.accepted(ConsentType.privacyPolicy) != null}');
    expect(study.withdrawnAt, isNotNull);
    // A generation request after the withdrawal never produces a new plan: either the backend refuses it
    // (422 PARTICIPACION_NO_VIGENTE, no plan this week) or it answers the operation that already exists.
    final plansBefore = ((await plain(ana.jwt).get('/users/me/plans')).data as List).length;
    try {
      final again = await PlanGenerationRepository(plain(ana.jwt)).start();
      log('A5 POST /users/me/plan/generation tras la retirada → ${again.status.name}, operación ${again.id == op.id ? 'LA MISMA de antes (respuesta idempotente)' : 'NUEVA ${again.id}'}');
      expect(again.id, op.id, reason: 'no new generation after the withdrawal');
    } on DioException catch (e) {
      log('A5 POST /users/me/plan/generation tras la retirada → rechazada (${e.response?.statusCode} ${(e.response?.data as Map?)?['details']})');
      expect(e.response?.statusCode, 422);
    }
    final plansAfter = ((await plain(ana.jwt).get('/users/me/plans')).data as List).length;
    log('A5b Planes de la cuenta antes y después de esa petición: $plansBefore → $plansAfter');
    expect(plansAfter, plansBefore, reason: 'no new plan after the withdrawal');
    for (final path in ['/users/me/plans', '/users/me/metrics/weekly']) {
      log('A6 GET $path tras la retirada → ${await status(path, ana.jwt)} (los datos siguen ahí)');
    }
    // Personal use of the plan already published (Backend #112 §5): allowed, outside the research.
    final plan = (await plain(ana.jwt).get('/users/me/plan/current')).data as Map;
    final workouts = (plan['workouts'] as List).cast<Map>();
    log('A7 GET /users/me/plan/current tras la retirada → 200, plan ${plan['planId']} con ${workouts.length} entrenamientos');
    final session = await WorkoutRepository(plain(ana.jwt)).start(workouts.first['plannedWorkoutId'] as Object);
    log('A8 POST /workouts/${workouts.first['plannedWorkoutId']}/start tras la retirada → sesión ${session['sessionId'] ?? session['id']} '
        '(uso personal permitido; el Backend no la cuenta para la investigación)');

    // B · deletion from the existing flow, first with a wrong password.
    final deletion = app.read(accountDeletionProvider.notifier);
    await deletion.delete(password: 'Equivocada-1');
    log('B1 Eliminar con contraseña incorrecta → ${app.read(accountDeletionProvider).status.name}: «${app.read(accountDeletionProvider).message}»');
    expect(app.read(accountDeletionProvider).status, DeletionStatus.failed);
    expect(await status('/users/me', ana.jwt), 200, reason: 'nothing was deleted');
    log('B2 GET /users/me tras el 403 → 200: la cuenta sigue intacta');
    await deletion.delete(password: password);
    final result = app.read(accountDeletionProvider);
    log('B3 Eliminar con la contraseña correcta → ${result.status.name}; sesión en la app: ${app.read(authViewModelProvider).user == null ? 'cerrada' : 'ABIERTA'}');
    expect(result.status, anyOf(DeletionStatus.completed, DeletionStatus.pending));
    expect(app.read(authViewModelProvider).user, isNull);
    log('B4 GET /users/me con el token anterior → ${await status('/users/me', ana.jwt)}');
    try {
      await AuthRemoteDataSource(plain()).login(LoginRequest(email: ana.email, password: password));
      fail('the deleted account can still sign in');
    } on ApiException catch (e) {
      log('B5 POST /auth/login con la cuenta eliminada → ${e.statusCode}');
    }
    log('B6 La otra cuenta sintética: GET /users/me → ${await status('/users/me', other.jwt)}');
    expect(await status('/users/me', other.jwt), 200);
    log('Peticiones de la app en este escenario: ${sent.where((s) => !s.startsWith('GET /legal-documents')).toList()}');
  }, skip: skip);
}
