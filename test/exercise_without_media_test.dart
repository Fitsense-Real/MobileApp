// M-06: Kora without exercise media. The build for participants has no
// third-party media until a licence is documented, so the routine, the
// exercise screen and a whole session must work with text alone, and the
// disabled mode must not load Gym visual media through any route.
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitsense_mobile/core/api/json.dart';
import 'package:fitsense_mobile/core/providers/dio_provider.dart';
import 'package:fitsense_mobile/features/workouts/presentation/exercise_detail_page.dart';
import 'package:fitsense_mobile/features/workouts/presentation/exercise_media.dart';
import 'package:fitsense_mobile/features/workouts/presentation/planned_workout_page.dart';
import 'package:fitsense_mobile/shared/theme/app_theme.dart';
import 'support/fake_backend.dart';

const notice = '© Gym visual — https://gymvisual.com/';

/// An exercise with no media at all (what every build shows once the backend
/// sends nothing), or with every media field the current backend and a
/// hypothetical misconfigured one could send (`thirdParty`).
Json ex(int i, {bool thirdParty = false}) => {
      'plannedExerciseId': 700 + i, 'exerciseId': 2000 + i, 'exerciseName': 'Ejercicio $i', 'exerciseOrder': i,
      'prescriptionType': 'SETS_REPS', 'plannedSets': 2, 'plannedReps': 10, 'plannedDurationSeconds': null, 'targetLoadKg': null,
      'restSeconds': 60, 'equipment': 'body weight', 'bodyPart': 'upper legs', 'safetyBlockReason': null,
      if (thirdParty) ...{
        'gifPath': 'videos/1688-K9VL0Jq.gif', 'imagePath': 'images/1688-K9VL0Jq.jpg', 'mediaAttribution': notice,
        'gifUrl': 'https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/main/videos/1688-K9VL0Jq.gif',
        'imageUrl': 'https://gymvisual.com/img/p/1/6/8/8/1688.jpg',
      },
    };

class Server {
  Server(this.exercises);
  final List<Json> exercises;
  Json? session;
  final puts = <int>[];
  Json? finished;

  Json get workout => {
        'plannedWorkoutId': 21, 'workoutName': 'Cuerpo completo', 'status': session == null ? 'SCHEDULED' : 'IN_PROGRESS',
        'scheduledDate': '2030-01-07', 'expiresAt': '2030-01-07T23:59:00-05:00', 'exercises': exercises,
      };

  FakeAnswer handle(RequestOptions o) {
    final route = '${o.method} ${o.path}';
    if (route == 'GET /users/me/plan/current') return (status: 200, body: {'planId': 3, 'workouts': [workout]});
    if (route == 'GET /sessions/current') return session == null ? (status: 204, body: null) : (status: 200, body: session);
    if (route == 'POST /workouts/21/start') {
      session = {'sessionId': 8, 'plannedWorkoutId': 21, 'startedAt': DateTime.now().toUtc().toIso8601String(), 'exercises': <Json>[]};
      return (status: 201, body: session);
    }
    final put = RegExp(r'^PUT /sessions/8/exercises/(\d+)$').firstMatch(route);
    if (put != null) {
      final id = int.parse(put.group(1)!);
      puts.add(id);
      final record = {...Map<String, dynamic>.from(o.data as Map), 'plannedExerciseId': id, 'status': 'COMPLETED', 'completionPercentage': 100};
      session = {...session!, 'exercises': [...jsonRows(session!['exercises']).where((r) => r['plannedExerciseId'] != id), record]};
      return (status: 200, body: session);
    }
    if (route == 'POST /sessions/8/finish') {
      finished = Map<String, dynamic>.from(o.data as Map);
      return (status: 200, body: {...session!, 'status': 'COMPLETED', 'completionPercentage': 100});
    }
    final detail = RegExp(r'^GET /catalog/exercises/(\d+)$').firstMatch(route);
    if (detail != null) {
      final id = int.parse(detail.group(1)!);
      return (status: 200, body: {'exerciseId': id, 'name': 'Ejercicio ${id - 2000}', 'targetMuscle': 'quads', 'instructions': 'Instrucción del ejercicio ${id - 2000}.'});
    }
    if (route == 'GET /users/me/pain-exclusions/effective' || route == 'GET /catalog/equipment-types') return (status: 200, body: []);
    return (status: 404, body: apiErrorBody(404, 'No encontrado'));
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() => ExerciseMediaPolicy.debugAuthorisedHosts = null);

  Future<Server> open(WidgetTester tester, List<Json> exercises) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = Server(exercises);
    await tester.pumpWidget(ProviderScope(overrides: [dioProvider.overrideWithValue(scriptedDio(ScriptedBackend(server.handle)))],
        child: MaterialApp(theme: AppTheme.light, home: PlannedWorkoutPage(workout: server.workout))));
    await tester.pumpAndSettle();
    return server;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Iterable<NetworkImage> networkImages(WidgetTester tester) =>
      tester.widgetList<Image>(find.byType(Image)).map((i) => i.image).whereType<NetworkImage>();

  testWidgets('without media: compact notice, no image, the routine keeps name, prescription and rest', (tester) async {
    await open(tester, [ex(1), ex(2)]);
    expect(find.byKey(const Key('exercise-no-media')), findsNWidgets(2));
    expect(networkImages(tester), isEmpty);
    expect(find.text(notice), findsNothing, reason: 'nothing to attribute');
    expect(find.text('Ejercicio 1'), findsOneWidget);
    expect(find.text('2 series · 10 repeticiones por serie'), findsNWidgets(2));
    expect(find.text('Descanso entre series: 1 min'), findsNWidgets(2));
    expect(find.text('Ver instrucciones'), findsNWidgets(2));
    await leave(tester);
  });

  testWidgets('without media: the exercise screen shows the instructions and moves through the routine', (tester) async {
    await open(tester, [ex(1), ex(2)]);
    await tap(tester, find.text('Ver instrucciones').first);
    expect(find.byType(ExerciseDetailPage), findsOneWidget);
    expect(find.byKey(const Key('exercise-no-media')), findsOneWidget);
    expect(find.text('Pausar animación'), findsNothing, reason: 'no controls for a missing animation');
    expect(find.text('Ampliar'), findsNothing);
    expect(find.text('Instrucción del ejercicio 1.'), findsOneWidget);
    expect(find.text('Ejercicio 1 de 2'), findsOneWidget);
    await tap(tester, find.byTooltip('Ejercicio siguiente'));
    expect(find.text('Ejercicio 2 de 2'), findsOneWidget);
    expect(find.text('Instrucción del ejercicio 2.'), findsOneWidget);
    await tap(tester, find.byTooltip('Volver a la rutina'));
    expect(find.byType(ExerciseDetailPage), findsNothing);
    expect(find.text('Cuerpo completo'), findsOneWidget);
    expect(networkImages(tester), isEmpty);
    await leave(tester);
  });

  testWidgets('without media: a whole session is recorded and finished', (tester) async {
    final server = await open(tester, [ex(1), ex(2)]);
    await tap(tester, find.text('Comenzar entrenamiento'));
    await tap(tester, find.byKey(const Key('mark-completed')));
    await tap(tester, find.text('Seleccionar todos'));
    await tap(tester, find.text('Confirmo que hice completos 2'));
    expect(server.puts, [701, 702]);
    await tap(tester, find.text('Finalizar sesión'));
    expect(find.byKey(const Key('finish-summary')), findsOneWidget);
    expect(find.text('Completados: 2'), findsOneWidget);
    await tap(tester, find.byType(DropdownButtonFormField<int>).first);
    await tap(tester, find.text('5').last);
    await tap(tester, find.text('Finalizar'));
    expect(server.finished?['sessionRpe'], 5);
    expect(networkImages(tester), isEmpty);
    await leave(tester);
  });

  group('disabled mode (EXERCISE_MEDIA_LEGACY_SOURCE=false; default in production builds)', () {
    const reason = 'only in builds without the dataset source: run with --dart-define=EXERCISE_MEDIA_LEGACY_SOURCE=false or KORA_ENV=production';

    test('no address from the dataset, Gym visual or any host the build did not authorise', () {
      for (final e in <Json>[
        ex(1, thirdParty: true),
        {'gifPath': 'https://github.com/hasaneyldrm/exercises-dataset/blob/main/videos/a.gif'},
        {'gifPath': 'https://cdn.jsdelivr.net/gh/hasaneyldrm/exercises-dataset/videos/a.gif'},
        {'gifUrl': 'https://gymvisual.com/a.gif', 'imageUrl': 'https://www.gymvisual.com/a.jpg'},
        {'gifUrl': 'https://medios.kora.test/a.gif'},
        {'gifUrl': 'http://medios.kora.test/a.gif'},
      ]) {
        expect(ExerciseMediaSource.of(e).isEmpty, isTrue, reason: '$e');
      }
    }, skip: legacyMediaSource ? reason : false);

    test('only https on the hosts authorised at build time; the attribution travels with it', () {
      ExerciseMediaPolicy.debugAuthorisedHosts = {'medios.kora.test'};
      final allowed = ExerciseMediaSource.of({'gifUrl': 'https://MEDIOS.kora.test/a.gif', 'mediaAttribution': notice, 'gifPath': 'videos/a.gif'});
      expect(allowed.gifUrl, 'https://medios.kora.test/a.gif');
      expect(allowed.attribution, notice);
      expect(ExerciseMediaSource.of({'gifUrl': 'http://medios.kora.test/a.gif'}).isEmpty, isTrue);
      expect(ExerciseMediaSource.of({'gifUrl': 'https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/main/videos/a.gif'}).isEmpty, isTrue);
      expect(ExerciseMediaSource.of({'gifPath': 'videos/a.gif', 'imagePath': 'images/a.jpg'}).isEmpty, isTrue);
    }, skip: legacyMediaSource ? reason : false);

    testWidgets('routine and exercise screen with every third-party field: no image is requested', (tester) async {
      await open(tester, [ex(1, thirdParty: true), ex(2, thirdParty: true)]);
      expect(networkImages(tester), isEmpty);
      expect(find.byKey(const Key('exercise-no-media')), findsNWidgets(2));
      expect(find.text(notice), findsNothing);
      await tap(tester, find.text('Ver instrucciones').first);
      expect(networkImages(tester), isEmpty);
      expect(find.text('Instrucción del ejercicio 1.'), findsOneWidget);
      await leave(tester);
    }, skip: legacyMediaSource);
  });
}
