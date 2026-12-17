// Kapi's tour is a help layer over the person's REAL screens: their plan, workouts, metrics and history, as Kora
// shows them. It never replaces them with empty or sample states, waits for data that is still loading, shows errors
// as they are, and never writes anything (no plan, no generation, no adaptation, no record).
import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:fitsense_mobile/core/providers/dio_provider.dart';
import 'package:fitsense_mobile/features/authentication/presentation/providers/auth_provider.dart';
import 'package:fitsense_mobile/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:fitsense_mobile/features/welcome/data/plan_generation_repository.dart';
import 'package:fitsense_mobile/features/welcome/data/welcome_store.dart';
import 'package:fitsense_mobile/features/welcome/presentation/first_plan_result_page.dart';
import 'package:fitsense_mobile/features/welcome/presentation/tour/tour_spotlight.dart';
import 'package:fitsense_mobile/features/welcome/presentation/tour/tour_steps.dart';
import 'package:fitsense_mobile/features/welcome/presentation/welcome_routes.dart';
import 'package:fitsense_mobile/features/welcome/presentation/welcome_tour_page.dart';
import 'package:fitsense_mobile/shared/theme/app_theme.dart';
import 'package:fitsense_mobile/core/network/auth_interceptor.dart';
import 'support/system_bars.dart';
import 'support/welcome_fakes.dart';

final today = DateTime.now().toIso8601String().substring(0, 10);

Map<String, dynamic> planJson({int id = 31}) => {
      'planId': id,
      'planVersion': 1,
      'weekStartDate': today,
      'weekEndDate': today,
      'workouts': [
        for (final (i, name, status) in [(1, 'Fuerza total', 'COMPLETED'), (2, 'Cardio en casa', 'PARTIAL'), (3, 'Movilidad suave', 'SCHEDULED')])
          {'plannedWorkoutId': id * 10 + i, 'workoutName': name, 'focusCode': 'FULL_BODY', 'scheduledDate': today, 'expectedDurationMinutes': 30, 'status': status, 'exercises': []},
      ],
    };

List<Map<String, dynamic>> metricsJson() => [
      {'weeklyMetricId': 2, 'planId': 31, 'weekStartDate': '2026-11-16', 'weekEndDate': '2026-11-22', 'weightedAdherencePct': 66.67, 'completedWorkouts': 2, 'scheduledWorkouts': 3,
          'skippedWorkouts': 0, 'totalTrainingMinutes': 75, 'calculatedAt': today},
      {'weeklyMetricId': 1, 'planId': 30, 'weekStartDate': '2026-11-09', 'weekEndDate': '2026-11-15', 'weightedAdherencePct': 37.5, 'completedWorkouts': 1, 'scheduledWorkouts': 3,
          'skippedWorkouts': 1, 'totalTrainingMinutes': 30, 'calculatedAt': today},
    ];

/// The person's account as the backend has it. Every request is recorded; any write is a failure of the tour.
class Account implements HttpClientAdapter {
  Account({this.plan, List<Map<String, dynamic>>? metrics, this.history = const []}) : metrics = metrics ?? const [];
  Map<String, dynamic>? plan;
  List<Map<String, dynamic>> metrics;
  final List<Map<String, dynamic>> history;

  /// A held answer: the request waits until the test completes it (loading state).
  final held = <String, Completer<void>>{};
  /// Paths that fail (temporary error) until removed.
  final failing = <String>{};
  final requests = <String>[];
  List<String> get writes => requests.where((r) => !r.startsWith('GET ')).toList();
  int count(String path) => requests.where((r) => r == 'GET $path').length;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? stream, Future<void>? cancel) async {
    final path = o.path;
    requests.add('${o.method} $path');
    if (held[path] case final gate?) await gate.future;
    if (failing.contains(path)) return _json(503, {'status': 503, 'message': 'Servicio no disponible temporalmente.', 'details': []});
    if (o.method != 'GET') return _json(500, {'status': 500, 'message': 'El recorrido no debe escribir', 'details': []});
    return switch (path) {
      '/users/me/plan/current' => plan == null ? _json(404, {'status': 404, 'message': 'Sin plan', 'details': []}) : _json(200, plan),
      '/users/me/metrics/weekly' => _json(200, metrics),
      '/users/me/plans' => _json(200, history),
      '/users/me/plan/adaptations' || '/users/me/interventions' || '/users/me/pain-exclusions/confirmation-requests' => _json(200, <Object>[]),
      '/users/me/plan/limitations' => _json(200, {'limitations': <Object>[]}),
      '/users/me/profile' => _json(200, {'goalText': 'Moverme más', 'daysPerWeek': 3, 'availableDays': [1, 3, 5], 'sessionMinutes': 45}),
      _ => _json(404, {'status': 404, 'message': 'No', 'details': []}),
    };
  }

  ResponseBody _json(int status, Object? body) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});

  @override
  void close({bool force = false}) {}
}

Future<void> settle(WidgetTester tester, [int frames = 14]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class Kapi {
  Kapi(this.tester, this.account, this.generation);
  final WidgetTester tester;
  final Account account;
  final FakeGeneration generation;

  Finder get onScreen => find.descendant(of: find.byType(DashboardPage), matching: find.byType(Text));
  /// Every text the real screen shows (behind Kapi's card), to compare it with the screen without the tour.
  List<String> get screenTexts => [for (final t in tester.widgetList<Text>(onScreen)) t.data ?? t.textSpan?.toPlainText() ?? ''];
  String get card => tester.widgetList<Text>(find.descendant(of: find.byType(TourCard), matching: find.byType(Text))).map((t) => t.data ?? '').join(' | ');
  Rect? get hole => tester.widget<TourSpotlight>(find.byType(TourSpotlight)).hole;
  int get step => int.parse(RegExp(r'PASO (\d+) DE').firstMatch(card)!.group(1)!) - 1;

  Future<void> next() async {
    await tester.tap(find.descendant(of: find.byType(TourCard), matching: find.byType(FilledButton)));
    await settle(tester);
  }

  Future<void> back() async {
    await tester.tap(find.descendant(of: find.byType(TourCard), matching: find.text('Atrás')));
    await settle(tester);
  }
}

Future<Kapi> pump(WidgetTester tester, Account account, {bool replay = true, Size size = const Size(420, 900), double textScale = 1, FakeGeneration? generation}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final gen = generation ?? FakeGeneration(finds: [operation('PROCESSING')]);
  final router = GoRouter(initialLocation: '/dashboard', routes: [
    GoRoute(path: '/dashboard', builder: (_, __) => const DashboardPage()),
    GoRoute(path: welcomeTourRoute, builder: (_, state) => WelcomeTourPage(replay: state.uri.queryParameters['repaso'] == '1')),
    GoRoute(path: welcomeResultRoute, builder: (_, __) => const FirstPlanResultPage()),
  ]);
  addTearDown(router.dispose);
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080/api/v1', contentType: Headers.jsonContentType))
    ..httpClientAdapter = account
    ..interceptors.add(AuthInterceptor());
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authViewModelProvider.overrideWith(SignedIn.new),
      dioProvider.overrideWithValue(dio),
      planGenerationRepositoryProvider.overrideWithValue(gen),
    ],
    child: MediaQuery(data: edgeToEdge(size, textScale: textScale), child: MaterialApp.router(routerConfig: router, theme: AppTheme.light)),
  ));
  await settle(tester);
  if (replay) {
    router.push(welcomeReplayRoute);
  } else {
    router.go(welcomeTourRoute);
  }
  await settle(tester);
  return Kapi(tester, account, gen);
}

/// The steps of the tour that highlight the person's data.
int stepOf(TourData data, {String? title}) => welcomeTourSteps.indexWhere((s) => s.data == data && (title == null || s.title == title));

/// The app's real fonts: word widths (a split word) are only meaningful with them.
Future<void> loadFonts() async {
  final font = FontLoader('Poppins');
  for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
    font.addFont(rootBundle.load('assets/fonts/Poppins-$w.ttf'));
  }
  await font.load();
  await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

void main() {
  setUpAll(loadFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('A · new account (first tour): no plan, no workouts, no adherence', () {
    testWidgets('the real empty states, explained as such; the whole tour; the first plan is requested once', (tester) async {
      final account = Account();
      final kapi = await pump(tester, account, replay: false);
      for (var i = 0; i < welcomeTourSteps.length; i++) {
        expect(kapi.step, i);
        final s = welcomeTourSteps[i];
        if (s.data != TourData.none) {
          expect(kapi.card, contains(s.message), reason: 'step ${i + 1}: the real empty state is explained');
          if (s.messageWithData != null) expect(kapi.card, isNot(contains(s.messageWithData!)));
        }
        if (i == stepOf(TourData.plan, title: 'Tu plan de la semana')) {
          expect(kapi.screenTexts, contains('Tu primera rutina se está preparando. Aquí aparecerá cuando esté lista.'), reason: 'true: the tour started its generation');
        }
        if (i == stepOf(TourData.metrics)) expect(kapi.screenTexts.join(' '), contains('Todavía no hay métricas semanales calculadas'));
        expect(tester.takeException(), isNull);
        await kapi.next();
      }
      expect(kapi.generation.startCalls, 1, reason: 'the first plan is requested once, never by the tour itself again');
      expect(account.writes, isEmpty, reason: 'the tour writes nothing');
      expect((await WelcomeStore().load(7)).tourStatus, TourStatus.completed);
    });
  });

  group('B · account with an active routine', () {
    testWidgets('the routine stays visible before, during and after the tour; Kapi explains it', (tester) async {
      final account = Account(plan: planJson(), history: [{'planId': 31, 'weekStartDate': today}]);
      final kapi = await pump(tester, account, replay: false);
      // During: the real plan card and the real routines.
      final planStep = stepOf(TourData.plan, title: 'Tu plan de la semana');
      while (kapi.step < planStep) {
        await kapi.next();
      }
      expect(kapi.card, contains(welcomeTourSteps[planStep].messageWithData));
      expect(kapi.screenTexts, contains('TU PLAN DE LA SEMANA'), reason: 'the real plan card, not an empty state');
      expect(kapi.screenTexts, isNot(contains('Tu primera rutina se está preparando. Aquí aparecerá cuando esté lista.')));
      expect(kapi.hole, isNotNull, reason: 'the real plan card is highlighted');
      while (kapi.step < stepOf(TourData.plan, title: 'Rutinas')) {
        await kapi.next();
      }
      for (final name in ['Fuerza total', 'Cardio en casa', 'Movilidad suave']) {
        expect(kapi.screenTexts.join(' '), contains(name), reason: 'the routine is shown during the tour');
      }
      expect(kapi.card, contains(welcomeTourSteps[stepOf(TourData.plan, title: 'Rutinas')].messageWithData));
      expect(kapi.generation.startCalls, 1);
      expect(account.writes, isEmpty);
    });
  });

  group('C · account with progress (complete and partial workouts, adherence, history)', () {
    testWidgets('the tour shows exactly the same values as the screen without it', (tester) async {
      final account = Account(plan: planJson(), metrics: metricsJson(), history: [{'planId': 31, 'weekStartDate': today}, {'planId': 30, 'weekStartDate': '2026-11-09'}]);
      final reference = await pump(tester, account, replay: false);
      final progressStep = stepOf(TourData.metrics);
      while (reference.step < progressStep) {
        await reference.next();
      }
      final inTour = reference.screenTexts;
      expect(reference.card, contains(welcomeTourSteps[progressStep].messageWithData), reason: 'Kapi explains the percentage Kora shows');
      expect(reference.hole, isNotNull);
      expect(inTour.join(' '), contains('66.7%'), reason: 'the real adherence (66.67 %), not a zero or a dash');
      expect(inTour.join(' '), isNot(contains('Todavía no hay métricas semanales calculadas')));
      // Without the tour: the same Progreso tab of the real dashboard.
      await tester.pumpWidget(const SizedBox());
      final plain = Account(plan: planJson(), metrics: metricsJson());
      await pumpDashboardAt(tester, plain, tab: 'Progreso');
      final withoutTour = [for (final t in tester.widgetList<Text>(find.descendant(of: find.byType(DashboardPage), matching: find.byType(Text)))) t.data ?? t.textSpan?.toPlainText() ?? ''];
      for (final value in withoutTour.where((t) => t.contains('%') || RegExp(r'\d+/\d+').hasMatch(t))) {
        expect(inTour, contains(value), reason: '«$value» is shown the same in the tour');
      }
      expect(reference.generation.startCalls, 1);
      expect(account.writes, isEmpty);
      expect(plain.writes, isEmpty);
    });
  });

  group('D · repeated tour (from Perfil)', () {
    testWidgets('open, finish, open again, back and forward, close before the end: nothing changes, nothing is written', (tester) async {
      final account = Account(plan: planJson(), metrics: metricsJson(), history: [{'planId': 31, 'weekStartDate': today}]);
      final kapi = await pump(tester, account);
      final dashboardBefore = account.count('/users/me/plan/current');
      // Complete replay.
      for (var i = 0; i < welcomeTourSteps.length; i++) {
        expect(kapi.step, i);
        expect(find.byKey(const Key('tour-close')), findsOneWidget, reason: 'the replay can be closed at any step');
        await kapi.next();
      }
      expect(find.byType(WelcomeTourPage), findsNothing, reason: 'back on the real dashboard');
      expect(find.text('TU PLAN DE LA SEMANA'), findsOneWidget, reason: 'the routine is still there after the tour');
      // Again: back and forward, then close before the last step.
      GoRouter.of(tester.element(find.byType(DashboardPage))).push(welcomeReplayRoute);
      await settle(tester);
      await kapi.next();
      await kapi.next();
      await kapi.back();
      expect(kapi.step, 1);
      expect(kapi.card, contains(welcomeTourSteps[1].messageWithData));
      for (var i = 0; i < 4; i++) {
        await kapi.next();
      }
      await tester.tap(find.byKey(const Key('tour-close')));
      await settle(tester);
      expect(find.byType(WelcomeTourPage), findsNothing);
      expect(find.text('TU PLAN DE LA SEMANA'), findsOneWidget);
      expect(account.writes, isEmpty, reason: 'no plan, generation, adaptation, record or profile is written');
      expect(kapi.generation.startCalls, 0, reason: 'the replay never generates');
      expect(account.count('/users/me/plan/current'), dashboardBefore, reason: 'no forced reload: the data already loaded is reused');
      expect((await WelcomeStore().load(7)).tourStatus, isNot(TourStatus.inProgress), reason: 'the replay saves no progress');
    });
  });

  group('E · connectivity', () {
    testWidgets('loading, then a temporary error: still loading (Kora retries on its own), never «no plan»; connection back: the real data', (tester) async {
      final account = Account(plan: planJson());
      final gate = account.held['/users/me/plan/current'] = Completer<void>();
      account.failing.add('/users/me/plan/current');
      final kapi = await pump(tester, account);
      final planStep = stepOf(TourData.plan, title: 'Tu plan de la semana');
      while (kapi.step < planStep) {
        await kapi.next();
      }
      // Still loading.
      expect(find.byKey(const Key('tour-loading')), findsOneWidget);
      expect(kapi.hole, isNull, reason: 'nothing is highlighted on a loading bar');
      expect(kapi.card, isNot(contains(welcomeTourSteps[planStep].messageWithData)));
      expect(find.descendant(of: find.byType(DashboardPage), matching: find.text('No tienes un plan disponible.')), findsNothing,
          reason: 'a pending answer is not «no plan»');
      // Temporary error: the app retries by itself, so it stays a loading state, never an empty one.
      gate.complete();
      account.held.clear();
      await settle(tester);
      expect(find.byKey(const Key('tour-loading')), findsOneWidget);
      expect(find.descendant(of: find.byType(DashboardPage), matching: find.text('No tienes un plan disponible.')), findsNothing);
      // Connection back: the next automatic retry brings the real plan; the highlight comes with it.
      account.failing.remove('/users/me/plan/current');
      for (var i = 0; i < 40 && find.byKey(const Key('tour-loading')).evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await settle(tester);
      expect(find.byKey(const Key('tour-loading')), findsNothing);
      expect(kapi.card, contains(welcomeTourSteps[planStep].messageWithData));
      expect(kapi.hole, isNotNull, reason: 'the highlight comes once the data is there');
      // The normal screen resumes, with the routine.
      await tester.tap(find.byKey(const Key('tour-close')));
      await settle(tester);
      expect(find.text('TU PLAN DE LA SEMANA'), findsOneWidget);
      expect(account.writes, isEmpty);
    });

    testWidgets('a persistent error: said as it is, «Reintentar» from Kapi\'s card, the tour can be closed', (tester) async {
      final account = Account(plan: planJson())..failing.add('/users/me/plan/current');
      final kapi = await pump(tester, account);
      final planStep = stepOf(TourData.plan, title: 'Tu plan de la semana');
      while (kapi.step < planStep) {
        await kapi.next();
      }
      for (var i = 0; i < 120 && find.byKey(const Key('tour-error')).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byKey(const Key('tour-error')), findsOneWidget, reason: 'once the automatic retries end, the error is shown');
      expect(kapi.card, contains('Servicio no disponible temporalmente.'));
      expect(kapi.hole, isNull);
      expect(find.byKey(const Key('tour-close')), findsOneWidget);
      account.failing.remove('/users/me/plan/current');
      await tester.tap(find.descendant(of: find.byType(TourCard), matching: find.text('Reintentar')));
      await settle(tester);
      expect(find.byKey(const Key('tour-error')), findsNothing);
      expect(kapi.card, contains(welcomeTourSteps[planStep].messageWithData));
      expect(kapi.hole, isNotNull);
      expect(account.writes, isEmpty);
    });

    testWidgets('first tour with a metrics error: said, and the tour can be closed (to the result screen)', (tester) async {
      final account = Account(plan: planJson())..failing.add('/users/me/metrics/weekly');
      final kapi = await pump(tester, account, replay: false);
      while (kapi.step < stepOf(TourData.metrics)) {
        await kapi.next();
      }
      for (var i = 0; i < 120 && find.byKey(const Key('tour-error')).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byKey(const Key('tour-error')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tour-close')));
      await settle(tester);
      expect(find.byType(FirstPlanResultPage), findsOneWidget);
      expect(kapi.generation.startCalls, 1, reason: 'closing does not request another generation');
    });
  });

  group('F · accessibility', () {
    for (final (size, scale) in [(const Size(320, 640), 1.0), (const Size(320, 640), 2.0), (const Size(640, 320), 1.3)]) {
      testWidgets('$size, text ${(scale * 100).round()} %: every step with real data fits, card on screen, controls reachable', (tester) async {
        final account = Account(plan: planJson(), metrics: metricsJson());
        final kapi = await pump(tester, account, size: size, textScale: scale);
        for (var i = 0; i < welcomeTourSteps.length; i++) {
          expect(tester.takeException(), isNull, reason: 'step ${i + 1}: no overflow');
          final card = tester.getRect(find.byType(TourCard));
          expect(card.top >= 0 && card.bottom <= size.height + 0.5, isTrue, reason: 'step ${i + 1}: the card is on screen');
          final next = find.descendant(of: find.byType(TourCard), matching: find.byType(FilledButton));
          expect(next.hitTestable(), findsOneWidget, reason: 'step ${i + 1}: «${welcomeTourSteps[i].nextLabel ?? 'Siguiente'}» reachable');
          expect(tester.getSize(next).height, greaterThanOrEqualTo(44));
          expect(find.byTooltip('Cerrar recorrido').hitTestable(), findsOneWidget, reason: 'step ${i + 1}: the replay can be closed');
          // Kapi's words are never split in the middle, however large the text.
          for (final text in tester.widgetList<Text>(find.descendant(of: find.byType(TourCard), matching: find.byType(Text))).where((t) => (t.data ?? '').length > 20)) {
            final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: find.byWidget(text), matching: find.byType(RichText)));
            expect(paragraph.getMinIntrinsicWidth(double.infinity), lessThanOrEqualTo(paragraph.size.width + 0.5), reason: 'step ${i + 1}: a word of «${text.data}» would be split');
          }
          if (i < welcomeTourSteps.length - 1) await kapi.next();
        }
        expect(account.writes, isEmpty);
      });
    }
  });
}

/// The real dashboard alone (no tour), on [tab].
Future<void> pumpDashboardAt(WidgetTester tester, Account account, {required String tab}) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080/api/v1', contentType: Headers.jsonContentType))
    ..httpClientAdapter = account
    ..interceptors.add(AuthInterceptor());
  await tester.pumpWidget(ProviderScope(
    overrides: [authViewModelProvider.overrideWith(SignedIn.new), dioProvider.overrideWithValue(dio)],
    child: MaterialApp(theme: AppTheme.light, home: const DashboardPage()),
  ));
  await settle(tester);
  await tester.tap(find.widgetWithText(NavigationDestination, tab));
  await settle(tester);
}
