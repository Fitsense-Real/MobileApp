// «Participación y privacidad»: withdrawing from the study and deleting the account are two separate
// decisions on one screen. Withdrawing is `POST /users/me/withdraw` (the account and the data stay);
// deleting opens the existing flow (`DELETE /users/me` with the password and an explicit confirmation).
// Every request goes to a simulated backend with the contract of Fitsense-Real/Backend `generation`.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:fitsense_mobile/app/router/app_routes.dart';
import 'package:fitsense_mobile/core/api/api_constants.dart';
import 'package:fitsense_mobile/core/providers/dio_provider.dart';
import 'package:fitsense_mobile/features/account/data/local_account_data.dart';
import 'package:fitsense_mobile/features/account/presentation/account_deletion_page.dart';
import 'package:fitsense_mobile/features/account/presentation/participation_privacy_page.dart';
import 'package:fitsense_mobile/features/account/presentation/study_withdrawal_controller.dart';
import 'package:fitsense_mobile/features/authentication/presentation/providers/auth_provider.dart';
import 'package:fitsense_mobile/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:fitsense_mobile/features/plans/domain/plan_eligibility.dart';
import 'package:fitsense_mobile/features/reminders/presentation/reminders_controller.dart';
import 'package:fitsense_mobile/shared/theme/app_theme.dart';
import 'account_deletion_test.dart' show FakeScheduler, userKeys, stored;
import 'kapi_navigation_accessibility_test.dart' show expectNoSplitWord;
import 'kapi_real_data_test.dart' show Account, planJson, metricsJson, settle, loadFonts;
import 'support/system_bars.dart';
import 'support/welcome_fakes.dart';

/// `POST /users/me/withdraw`, `DELETE /users/me` and `GET /legal-documents` as the backend answers them.
class PrivacyBackend implements HttpClientAdapter {
  PrivacyBackend({this.withdrawStatus = 200, this.withdrawOffline = false, this.deleteStatus = 200});
  int withdrawStatus;
  bool withdrawOffline;
  int deleteStatus;

  /// While set, the withdrawal waits for it (to see the loading state and repeated taps).
  Completer<void>? holdWithdrawal;
  final calls = <String>[];
  final bodies = <Object?>[];
  List<String> get writes => calls.where((c) => !c.startsWith('GET ')).toList();

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? stream, Future<void>? cancel) async {
    calls.add('${o.method} ${o.path}');
    bodies.add(o.data);
    final json = {Headers.contentTypeHeader: [Headers.jsonContentType]};
    ResponseBody answer(int status, Object body) => ResponseBody.fromString(jsonEncode(body), status, headers: json);
    switch ('${o.method} ${o.path}') {
      case 'POST /users/me/withdraw':
        await holdWithdrawal?.future;
        if (withdrawOffline) throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
        if (withdrawStatus != 200) {
          return answer(withdrawStatus, {'status': withdrawStatus, 'message': withdrawStatus == 422 ? 'La cuenta no participa en el estudio.' : 'Error interno', 'details': []});
        }
        return answer(200, {'userId': 7, 'email': 'ana7@example.com', 'firstName': 'Ana', 'lastName': 'Demo', 'timezone': 'America/Lima',
            'studyParticipant': true, 'participantCode': 'P-007', 'enrolledAt': '2026-11-20T00:00:00Z', 'withdrawnAt': '2026-11-27T15:00:00Z'});
      case 'DELETE /users/me':
        final body = o.data is Map ? o.data as Map : const {};
        if (body['confirm'] != true) return answer(400, {'status': 400, 'message': 'Falta la confirmacion', 'details': ['CONFIRMACION_REQUERIDA']});
        if (body['password'] != 'Kora12345') {
          return answer(403, {'status': 403, 'message': 'La contrasena no es correcta. La cuenta no se ha eliminado.', 'details': ['REAUTENTICACION_FALLIDA']});
        }
        return deleteStatus == 202
            ? answer(202, {'status': 'PENDING', 'deletionId': 'b29c96e1', 'requestedAt': '2026-11-27T15:01:00Z'})
            : answer(200, {'status': 'DELETED', 'deletionId': 'b29c96e1', 'requestedAt': '2026-11-27T15:01:00Z', 'completedAt': '2026-11-27T15:01:00Z'});
      case 'GET /legal-documents':
        return answer(200, {'enforcedOnSignup': true, 'privacyRecord': 'ACEPTACION', 'documents': [
          {'type': 'PRIVACY_POLICY', 'version': 'P-PRUEBA-1', 'title': 'Política de privacidad', 'url': 'https://docs.test/privacidad', 'status': 'PUBLISHED', 'effectiveFrom': '2026-11-01'},
          {'type': 'STUDY_PARTICIPATION', 'version': 'C-PRUEBA-1', 'title': 'Consentimiento informado', 'url': 'https://docs.test/consentimiento', 'status': 'PUBLISHED', 'effectiveFrom': '2026-11-01'},
        ]});
    }
    return answer(404, {'status': 404, 'message': 'no existe'});
  }

  @override
  void close({bool force = false}) {}
}

typedef Opened = ({PrivacyBackend backend, ProviderContainer container, FakeScheduler scheduler});

Future<Opened> openScreen(WidgetTester tester, {PrivacyBackend? backend, SignedIn Function()? user, Size size = const Size(390, 2400), double textScale = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = backend ?? PrivacyBackend();
  final scheduler = FakeScheduler();
  final router = GoRouter(initialLocation: AppRoutes.participationPrivacy, routes: [
    GoRoute(path: AppRoutes.participationPrivacy, builder: (_, __) => const ParticipationPrivacyPage()),
    GoRoute(path: AppRoutes.deleteAccount, builder: (_, __) => const AccountDeletionPage()),
    GoRoute(path: AppRoutes.login, builder: (_, __) => const Scaffold(body: Text('Pantalla de login'))),
    GoRoute(path: AppRoutes.dashboard, builder: (_, __) => const Scaffold(body: Text('Inicio'))),
  ]);
  addTearDown(router.dispose);
  final container = ProviderContainer(overrides: [
    dioProvider.overrideWithValue(Dio(BaseOptions(baseUrl: 'http://localhost:8080/api/v1'))..httpClientAdapter = api),
    authViewModelProvider.overrideWith(user ?? SignedIn.new),
    reminderSchedulerProvider.overrideWithValue(scheduler),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MediaQuery(data: edgeToEdge(size, textScale: textScale), child: MaterialApp.router(debugShowCheckedModeBanner: false, routerConfig: router, theme: AppTheme.light)),
  ));
  await tester.pumpAndSettle();
  return (backend: api, container: container, scheduler: scheduler);
}

final withdrawButton = find.byKey(const Key('withdraw-button'));
final openDeletion = find.byKey(const Key('open-deletion'));

Future<void> withdraw(WidgetTester tester, {bool confirm = true}) async {
  await tester.ensureVisible(withdrawButton);
  await tester.tap(withdrawButton);
  await tester.pumpAndSettle();
  expect(find.text('¿Retirarte del estudio?'), findsOneWidget);
  expect(find.textContaining('tus datos no se borran'), findsOneWidget, reason: 'the confirmation never suggests a deletion');
  await tester.tap(find.text(confirm ? 'Sí, retirarme' : 'Cancelar'));
  await tester.pumpAndSettle();
}

Future<void> deleteAccount(WidgetTester tester, {String password = 'Kora12345', bool confirm = true}) async {
  await tester.ensureVisible(openDeletion);
  await tester.tap(openDeletion);
  await tester.pumpAndSettle();
  expect(find.byType(AccountDeletionPage), findsOneWidget);
  await tester.enterText(find.byType(TextField), password);
  await tester.tap(find.byType(Checkbox));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Eliminar mi cuenta'));
  await tester.pumpAndSettle();
  expect(find.text('¿Eliminar tu cuenta?'), findsOneWidget);
  await tester.tap(find.text(confirm ? 'Eliminar' : 'Cancelar'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts); // the app's fonts: word widths need them
  setUp(() => FlutterSecureStorage.setMockInitialValues(Map.of(userKeys)));

  testWidgets('the screen: two separate sections, the texts of the study and the documents', (tester) async {
    await openScreen(tester);
    expect(find.text('Participación y privacidad'), findsOneWidget);
    expect(find.textContaining('son decisiones distintas'), findsOneWidget);
    final withdrawal = find.byKey(const Key('section-withdrawal'));
    final deletion = find.byKey(const Key('section-deletion'));
    expect(find.descendant(of: withdrawal, matching: find.textContaining('Puedes dejar de participar en el estudio cuando quieras')), findsOneWidget);
    expect(find.descendant(of: withdrawal, matching: find.textContaining('No se te asignarán nuevos entrenamientos como parte de la investigación')), findsOneWidget);
    expect(find.descendant(of: withdrawal, matching: find.textContaining('según el consentimiento informado y la política de privacidad')), findsOneWidget);
    expect(find.descendant(of: withdrawal, matching: find.text('Participas en el estudio · código P-007.')), findsOneWidget);
    // The backend's rules after a withdrawal (Backend #112): the account stays, no new plans, the current plan
    // can be used personally, and what is recorded afterwards is not research participation.
    expect(find.descendant(of: withdrawal, matching: find.text('Tu cuenta sigue activa y puedes consultar tu historial.')), findsOneWidget);
    expect(find.descendant(of: withdrawal, matching: find.text('Kora no te preparará planes nuevos ni adaptaciones.')), findsOneWidget);
    expect(find.descendant(of: withdrawal, matching: find.textContaining('Puedes seguir usando el plan que ya tienes para tu uso personal')), findsOneWidget);
    expect(find.descendant(of: withdrawal, matching: find.textContaining('no cuenta como participación en la investigación')), findsOneWidget);
    expect(find.descendant(of: withdrawal, matching: find.textContaining('Retirarte no borra tus datos')), findsOneWidget);
    expect(find.textContaining(RegExp('anonim|anónim', caseSensitive: false)), findsNothing, reason: 'P-xxx is pseudonymous: nothing is promised as anonymous');
    expect(find.descendant(of: deletion, matching: find.text('Eliminar mi cuenta y mis datos personales')), findsWidgets);
    expect(find.text('Leer el consentimiento informado'), findsOneWidget);
    expect(find.text('Leer la política de privacidad'), findsOneWidget);
  });

  group('withdrawal', () {
    testWidgets('1. success: one POST, the real result, the account and the data stay', (tester) async {
      final r = await openScreen(tester);
      await withdraw(tester);
      expect(r.backend.writes, ['POST ${ApiConstants.withdraw}']);
      expect(find.byKey(const Key('withdrawal-done')), findsOneWidget);
      expect(find.textContaining('El servidor registró tu retirada el 27/11/2026'), findsOneWidget);
      expect(find.textContaining('No se borró ningún dato'), findsOneWidget);
      expect(find.textContaining('Puedes seguir usando tu plan actual para tu uso personal, fuera de la investigación'), findsOneWidget);
      expect(find.text('Te retiraste del estudio el 27/11/2026.'), findsOneWidget);
      expect(withdrawButton, findsNothing, reason: 'nothing to withdraw from any more');
      final user = r.container.read(authViewModelProvider).user;
      expect(user, isNotNull, reason: 'the account is kept and the session stays');
      expect(user!.withdrawnAt, DateTime.utc(2026, 11, 27, 15));
      expect(await stored(), userKeys, reason: 'withdrawing deletes nothing on the phone');
      expect(find.text('Tu cuenta fue eliminada'), findsNothing);
    });

    testWidgets('2. backend error: says so, nothing changes, it can be tried again', (tester) async {
      final r = await openScreen(tester, backend: PrivacyBackend(withdrawStatus: 500));
      await withdraw(tester);
      expect(find.byKey(const Key('withdrawal-error')), findsOneWidget);
      expect(find.textContaining('No se registró tu retirada'), findsOneWidget);
      expect(find.byKey(const Key('withdrawal-done')), findsNothing);
      expect(r.container.read(authViewModelProvider).user!.withdrawnAt, isNull);
      expect(tester.widget<OutlinedButton>(withdrawButton).onPressed, isNotNull, reason: 'it can be tried again');
      r.backend.withdrawStatus = 200;
      await withdraw(tester);
      expect(find.byKey(const Key('withdrawal-done')), findsOneWidget);
      expect(find.byKey(const Key('withdrawal-error')), findsNothing);
    });

    testWidgets('2b. no connection: never «withdrawn»', (tester) async {
      final r = await openScreen(tester, backend: PrivacyBackend(withdrawOffline: true));
      await withdraw(tester);
      expect(find.textContaining('No se registró tu retirada'), findsOneWidget);
      expect(r.container.read(authViewModelProvider).user!.withdrawnAt, isNull);
    });

    testWidgets('3. cancelled: no request, nothing changes', (tester) async {
      final r = await openScreen(tester);
      await withdraw(tester, confirm: false);
      expect(r.backend.writes, isEmpty);
      expect(withdrawButton, findsOneWidget);
      expect(r.container.read(authViewModelProvider).user!.withdrawnAt, isNull);
    });

    testWidgets('7. after withdrawing: status with the date, no new plans, deletion still offered', (tester) async {
      final r = await openScreen(tester, user: () => SignedIn(7, true, DateTime.utc(2026, 11, 25, 12)));
      expect(find.text('Te retiraste del estudio el 25/11/2026.'), findsOneWidget);
      expect(withdrawButton, findsNothing);
      expect(find.text('Ya te retiraste del estudio: también puedes eliminar tu cuenta.'), findsOneWidget);
      expect(openDeletion, findsOneWidget);
      expect(planIneligibility(r.container.read(authViewModelProvider).user), PlanIneligibility.withdrawn,
          reason: 'the app never offers a new generation to a withdrawn person');
      expect(r.backend.writes, isEmpty);
    });

    testWidgets('7b. right after a withdrawal in the app, the account in memory is the withdrawn one', (tester) async {
      final r = await openScreen(tester);
      await withdraw(tester);
      expect(planIneligibility(r.container.read(authViewModelProvider).user), PlanIneligibility.withdrawn);
    });

    testWidgets('a person who does not participate: no withdrawal button, deletion available', (tester) async {
      final r = await openScreen(tester, user: () => SignedIn(7, false));
      expect(find.text('No participas en el estudio.'), findsOneWidget);
      expect(withdrawButton, findsNothing);
      expect(openDeletion, findsOneWidget);
      expect(r.backend.writes, isEmpty);
    });
  });

  group('deletion', () {
    testWidgets('4. success from this screen: one DELETE, signed out, local data of this account removed, back to the start', (tester) async {
      final r = await openScreen(tester);
      await deleteAccount(tester);
      expect(r.backend.writes, ['DELETE ${ApiConstants.deleteAccount}']);
      expect(r.backend.bodies.last, {'password': 'Kora12345', 'confirm': true});
      expect(find.text('Tu cuenta fue eliminada'), findsOneWidget);
      expect(r.container.read(authViewModelProvider).user, isNull);
      expect(r.scheduler.cancels, greaterThan(0));
      final left = await stored();
      for (final key in [...LocalAccountData.keysOf(7), 'access_token']) {
        expect(left.containsKey(key), isFalse, reason: key);
      }
      expect(left['kora_welcome_8'], '{"tourStep":3}', reason: 'another account on the same phone is kept');
      await tester.tap(find.text('Salir'));
      await tester.pumpAndSettle();
      expect(find.text('Pantalla de login'), findsOneWidget);
    });

    testWidgets('4b. 202: «Solicitud recibida», never «eliminada»', (tester) async {
      final r = await openScreen(tester, backend: PrivacyBackend(deleteStatus: 202));
      await deleteAccount(tester);
      expect(find.text('Solicitud recibida'), findsOneWidget);
      expect(find.text('Tu cuenta fue eliminada'), findsNothing);
      expect(r.container.read(authViewModelProvider).user, isNull);
    });

    testWidgets('5. wrong password: nothing deleted, the session and the data stay', (tester) async {
      final r = await openScreen(tester);
      await deleteAccount(tester, password: 'Equivocada1');
      expect(find.textContaining('La contraseña no es correcta'), findsOneWidget);
      expect(r.container.read(authViewModelProvider).user, isNotNull);
      expect(await stored(), userKeys);
    });

    testWidgets('6. cancelled: no DELETE; back to «Participación y privacidad»', (tester) async {
      final r = await openScreen(tester);
      await deleteAccount(tester, confirm: false);
      expect(r.backend.writes, isEmpty);
      expect(await stored(), userKeys);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.byType(ParticipationPrivacyPage), findsOneWidget);
    });

    testWidgets('the deletion screen explains the consequences and what the backend really deletes', (tester) async {
      await openScreen(tester);
      await tester.ensureVisible(openDeletion);
      await tester.tap(openDeletion);
      await tester.pumpAndSettle();
      expect(find.textContaining('Esta acción eliminará tu cuenta y los datos personales asociados almacenados por Kora'), findsOneWidget);
      expect(find.textContaining('Perderás el acceso a tus entrenamientos e historial. La eliminación es irreversible.'), findsOneWidget);
      expect(find.text('Qué se elimina'), findsOneWidget);
      expect(find.text('Qué queda'), findsOneWidget);
      expect(find.textContaining('sin tu correo, tu nombre ni tu código de participante'), findsOneWidget);
      expect(find.textContaining('Retirarte del estudio es distinto'), findsOneWidget);
      expect(find.textContaining(RegExp('anonim|anónim', caseSensitive: false)), findsNothing, reason: 'no promise of anonymization');
      expect(find.textContaining('P-'), findsNothing, reason: 'no option to keep the history under P-xxx');
    });

    testWidgets('8. withdraw first, delete later: both requests, in that order', (tester) async {
      final r = await openScreen(tester);
      await withdraw(tester);
      expect(find.byKey(const Key('withdrawal-done')), findsOneWidget);
      await deleteAccount(tester);
      expect(r.backend.writes, ['POST ${ApiConstants.withdraw}', 'DELETE ${ApiConstants.deleteAccount}']);
      expect(find.text('Tu cuenta fue eliminada'), findsOneWidget);
      expect(r.container.read(authViewModelProvider).user, isNull);
    });
  });

  group('9. no duplicated operations', () {
    testWidgets('the withdrawal button is disabled while waiting (with an accessible loading state)', (tester) async {
      final handle = tester.ensureSemantics();
      final api = PrivacyBackend()..holdWithdrawal = Completer<void>();
      final r = await openScreen(tester, backend: api);
      await tester.ensureVisible(withdrawButton);
      await tester.tap(withdrawButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, retirarme'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400)); // the dialog closes
      expect(tester.widget<OutlinedButton>(withdrawButton).onPressed, isNull, reason: 'no second request while the first is pending');
      expect(find.bySemanticsLabel('Registrando tu retirada'), findsOneWidget);
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.arrow_back)).onPressed, isNull, reason: 'no leaving halfway');
      await tester.tap(withdrawButton, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('¿Retirarte del estudio?'), findsNothing, reason: 'a tap while waiting asks nothing and sends nothing');
      api.holdWithdrawal!.complete();
      await tester.pumpAndSettle();
      expect(r.backend.writes, ['POST ${ApiConstants.withdraw}']);
      handle.dispose();
    });

    testWidgets('repeated and simultaneous calls send a single POST; once withdrawn, none', (tester) async {
      final r = await openScreen(tester);
      final notifier = r.container.read(studyWithdrawalProvider.notifier);
      await tester.runAsync(() => Future.wait([for (var i = 0; i < 3; i++) notifier.withdraw()]));
      expect(r.backend.writes, ['POST ${ApiConstants.withdraw}']);
      await tester.runAsync(notifier.withdraw);
      expect(r.backend.writes, ['POST ${ApiConstants.withdraw}'], reason: 'already withdrawn: nothing is sent again');
    });
  });

  group('10. accessibility and navigation', () {
    for (final (size, scale) in [(const Size(320, 640), 1.0), (const Size(320, 640), 2.0), (const Size(375, 667), 2.0), (const Size(640, 320), 2.0)]) {
      testWidgets('$size, text ${(scale * 100).round()} %: no overflow, every control reachable, the two actions far apart', (tester) async {
        final handle = tester.ensureSemantics();
        await openScreen(tester, size: size, textScale: scale);
        expect(tester.takeException(), isNull);
        for (final header in ['Participación y privacidad', 'Retirarme del estudio', 'Eliminar mi cuenta y mis datos personales']) {
          await tester.ensureVisible(find.text(header).first);
          await tester.pumpAndSettle();
          final node = tester.getSemantics(find.text(header).first);
          expect(node.flagsCollection.isHeader, isTrue, reason: '«$header» is announced as a heading');
        }
        final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
        await tester.ensureVisible(withdrawButton);
        await tester.pumpAndSettle();
        expect(withdrawButton.hitTestable(), findsOneWidget);
        final withdrawBottom = tester.getRect(withdrawButton).bottom + position.pixels; // in the content
        await tester.ensureVisible(openDeletion);
        await tester.pumpAndSettle();
        expect(openDeletion.hitTestable(), findsOneWidget);
        final deletionTop = tester.getRect(openDeletion).top + position.pixels;
        expect(tester.getSize(withdrawButton).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(openDeletion).height, greaterThanOrEqualTo(48));
        expect(deletionTop - withdrawBottom, greaterThan(100), reason: 'the destructive action is never next to the other one');
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }

    // No word of either screen, of their dialogs or of
    // their results is ever broken across lines, on small phones and in landscape with large text.
    for (final (size, scale) in [(const Size(320, 640), 2.0), (const Size(375, 667), 2.0), (const Size(667, 375), 2.0)]) {
      testWidgets('$size, text ${(scale * 100).round()} %: no word split in the whole flow (withdraw, then delete)', (tester) async {
        void noSplit(String where) {
          expect(tester.takeException(), isNull, reason: where);
          expectNoSplitWord(tester, find.byWidgetPredicate((w) => w is Text && (w.data ?? '').length > 3), where);
        }
        await openScreen(tester, size: size, textScale: scale);
        noSplit('Participación y privacidad');
        await tester.ensureVisible(withdrawButton);
        await tester.tap(withdrawButton);
        await tester.pumpAndSettle();
        noSplit('confirmation of the withdrawal');
        await tester.tap(find.text('Sí, retirarme'));
        await tester.pumpAndSettle();
        noSplit('withdrawal registered');
        await tester.ensureVisible(openDeletion);
        await tester.tap(openDeletion);
        await tester.pumpAndSettle();
        noSplit('deletion: explanation and form');
        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), 'Kora12345');
        await tester.ensureVisible(find.byType(Checkbox));
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(FilledButton));
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        noSplit('confirmation of the deletion');
        await tester.tap(find.text('Eliminar'));
        await tester.pumpAndSettle();
        expect(find.text('Tu cuenta fue eliminada'), findsOneWidget);
        noSplit('account deleted');
      });
    }

    testWidgets('the confirmation and the results are announced', (tester) async {
      final handle = tester.ensureSemantics();
      await openScreen(tester);
      await withdraw(tester);
      final done = tester.getSemantics(find.byKey(const Key('withdrawal-done')));
      expect(done.flagsCollection.isLiveRegion, isTrue, reason: 'TalkBack reads the result without moving the focus');
      handle.dispose();
    });

    testWidgets('Perfil → «Participación y privacidad» opens the screen', (tester) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final account = Account(plan: planJson(), metrics: metricsJson());
      final router = GoRouter(initialLocation: AppRoutes.dashboard, routes: [
        GoRoute(path: AppRoutes.dashboard, builder: (_, __) => const DashboardPage()),
        GoRoute(path: AppRoutes.participationPrivacy, builder: (_, __) => const ParticipationPrivacyPage()),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          authViewModelProvider.overrideWith(SignedIn.new),
          dioProvider.overrideWithValue(Dio(BaseOptions(baseUrl: 'http://localhost:8080/api/v1'))..httpClientAdapter = account),
        ],
        child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
      ));
      await settle(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Perfil'));
      await settle(tester);
      final row = find.text('Participación y privacidad');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await settle(tester);
      expect(find.byType(ParticipationPrivacyPage), findsOneWidget);
      expect(account.writes, isEmpty, reason: 'opening the screen changes nothing');
    });
  });
}
