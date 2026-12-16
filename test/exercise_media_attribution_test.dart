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

  testWidgets('the plan card shows the attribution next to the GIF', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: PlannedWorkoutPage(workout: {
      'plannedWorkoutId': 21, 'workoutName': 'Cuerpo completo', 'status': 'SCHEDULED',
      'scheduledDate': '2030-01-07', 'expiresAt': '2030-01-07T23:59:00-05:00', 'exercises': [{
        'plannedExerciseId': 31, 'exerciseId': 5, 'exerciseName': 'Sentadilla', 'plannedSets': 3, 'plannedReps': 6,
        'restSeconds': 60, 'gifUrl': 'https://media.example.test/0001.gif', 'mediaAttribution': notice,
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

  test('without the legacy source only authorised https addresses are used', () {
    final source = ExerciseMediaSource.of(const {'gifPath': 'videos/0001-abc.gif', 'imagePath': 'images/0001-abc.jpg'}, legacy: false);
    expect(source.isEmpty, isTrue);
    final authorised = ExerciseMediaSource.of(const {'gifUrl': 'https://media.example.test/0001.gif', 'gifPath': 'videos/0001-abc.gif'}, legacy: false);
    expect(authorised.gifUrl, 'https://media.example.test/0001.gif');
    final legacy = ExerciseMediaSource.of(const {'gifPath': 'videos/0001-abc.gif'}, legacy: true);
    expect(legacy.gifUrl, startsWith('https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/'));
  });
}
