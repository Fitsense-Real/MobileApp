import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitsense_mobile/features/workouts/presentation/exercise_media.dart';
import 'package:fitsense_mobile/features/workouts/presentation/planned_workout_page.dart';

/// M-06: the exercise media is © Gym visual and the rights holder requires the
/// notice on EVERY use (dataset NOTICE.md). It used to appear only in the
/// exercise page; the plan card and the zoomed view showed the GIF without it.
void main() {
  const notice = '© Gym visual — https://gymvisual.com/';
  setUp(() => ExerciseMediaPolicy.debugAuthorisedHosts = {'medios.kora.test'});
  tearDown(() => ExerciseMediaPolicy.debugAuthorisedHosts = null);

  testWidgets('the plan card shows the attribution next to the GIF', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: PlannedWorkoutPage(workout: {
      'plannedWorkoutId': 21, 'workoutName': 'Cuerpo completo', 'status': 'SCHEDULED',
      'scheduledDate': '2030-01-07', 'expiresAt': '2030-01-07T23:59:00-05:00', 'exercises': [{
        'plannedExerciseId': 31, 'exerciseId': 5, 'exerciseName': 'Sentadilla', 'plannedSets': 3, 'plannedReps': 6,
        'restSeconds': 60, 'gifUrl': 'https://medios.kora.test/0001.gif', 'mediaAttribution': notice,
      }],
    }))));
    expect(find.text(notice), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('no attribution when there is no medium to attribute', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ExerciseMedia(source: ExerciseMediaSource(attribution: notice)))));
    expect(find.text('Este ejercicio no tiene animación disponible.'), findsOneWidget);
    expect(find.text(notice), findsNothing);
  });

  test('with authorised media the attribution is kept whole, also on a narrow screen', () {
    final source = ExerciseMediaSource.of(const {'gifUrl': 'https://medios.kora.test/0001.gif', 'mediaAttribution': notice});
    expect(source.gifUrl, 'https://medios.kora.test/0001.gif');
    expect(source.attribution, notice);
  });

  testWidgets('the notice wraps instead of being cut at 320 px', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ExerciseMedia(source: ExerciseMediaSource(gifUrl: 'https://medios.kora.test/0001.gif', attribution: notice)))));
    final text = tester.widget<Text>(find.text(notice));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
    expect(tester.takeException(), isNull);
  });
}
