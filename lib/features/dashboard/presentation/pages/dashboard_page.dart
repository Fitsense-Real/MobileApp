import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../../../core/storage/secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../shared/widgets/kora_ui.dart';
import '../../../../core/api/api_error.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import '../../../plans/data/plan_repository.dart';
import '../../../workouts/domain/workout_rules.dart';
import '../../../workouts/presentation/planned_workout_page.dart';
import '../../../pain/presentation/pain_exclusions_sheet.dart';
import '../../../reminders/presentation/reminders_controller.dart';
import '../../../reminders/presentation/reminders_sheet.dart';
import '../../../push/presentation/push_preferences_sheet.dart';
import '../../../pain/domain/pain_safety.dart' show notFeasibleExplanation;
import '../../../pain/presentation/pain_safety_notices.dart';
import '../../../welcome/presentation/welcome_routes.dart';
import '../dashboard_tour_targets.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../core/config/app_links.dart';
import '../../../consents/data/consents_repository.dart';
import '../../../../core/config/study_config.dart';
import '../../../help/presentation/help_sheet.dart';
import '../../../consents/domain/legal_documents.dart';
import '../../../consents/presentation/document_reader_page.dart';
import '../../domain/plan_week_label.dart';
import '../../../plans/domain/adaptation_text.dart';
import '../widgets/plan_history_sheet.dart';
import '../../data/dashboard_repository.dart';

/// Dates (yyyy-MM-dd) are shown as sent; timestamps with an offset are shown
/// in local time so a 23:59-05:00 value never moves to the next day in UTC.
DateTime? parseDate(dynamic value) {
  final date = DateTime.tryParse('$value');
  return date != null && date.isUtc ? date.toLocal() : date;
}

String displayDate(dynamic value) {
  final date = parseDate(value);
  return date == null
      ? 'Sin fecha'
      : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}

String trainingDay(dynamic value) {
  final date = parseDate(value);
  if (date == null) return 'Sin fecha';
  const days = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  return '${days[date.weekday - 1]} · ${displayDate(value)}';
}

String metricValue(dynamic value, {String suffix = ''}) => value is num
    ? '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}$suffix'
    : '—';
String workoutStatus(dynamic status) => workoutStatusLabel(status);

const movementLabels = {
  'allowHighImpact': 'saltos y alto impacto',
  'allowFloorExercises': 'ejercicios en el suelo',
  'allowKneelingExercises': 'ejercicios de rodillas',
  'allowHangingExercises': 'ejercicios colgado',
  'allowOverheadExercises': 'brazos sobre la cabeza',
};

/// Movements the profile excludes (`allow* = false`, V25), as a profile line.
String avoidedMovements(Json profile) {
  final avoided = [for (final e in movementLabels.entries) if (profile[e.key] == false) e.value];
  return avoided.isEmpty ? '' : '\nEvitas: ${avoided.join(', ')}';
}

/// Style of the title of each tab («Rutinas», «Tu Evolución», «Perfil»…).
const headingStyle = TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -.8);

/// Width of the widest word of [text] in [style] with [scaler].
double widestWord(String text, TextStyle style, TextScaler scaler) {
  var widest = 0.0;
  for (final word in text.split(RegExp(r'\s+'))) {
    final painter = TextPainter(text: TextSpan(text: word, style: style),
        textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)
      ..layout();
    widest = painter.width > widest ? painter.width : widest;
    painter.dispose();
  }
  return widest;
}

/// Title of a tab with its buttons on the right («Actualizar datos», «Buscar rutinas»).
///
/// With large text on a narrow phone, a word of the title may be wider than the room left beside
/// the buttons: at 200 % on 320 px, «Evolución» is 246 px wide and only 228 px remain beside the
/// refresh button, so it was broken inside the word («Evolució» / «n»). Then the title takes the
/// whole width (in as many lines as it needs, words never split) and the buttons go just under it,
/// on the right: nothing overlaps and the text keeps the size the person chose. Only if a word is
/// wider than the whole screen is the title reduced, just enough, and never below its 100 % size.
class TabHeading extends StatelessWidget {
  const TabHeading({super.key, required this.title, this.actions = const []});

  final String title;
  final List<Widget> actions;

  /// Room taken by each button beside the title (Material's minimum touch target).
  static const actionWidth = kMinInteractiveDimension;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final scaler = MediaQuery.textScalerOf(context);
    final width = constraints.maxWidth;
    final word = widestWord(title, DefaultTextStyle.of(context).style.merge(headingStyle), scaler);
    final userScale = scaler.scale(100) / 100;
    var text = Text(title, style: headingStyle);
    if (word > width && userScale > 1) {
      final fitted = (userScale * width / word).clamp(1.0, userScale).toDouble();
      text = Text(title, style: headingStyle, textScaler: TextScaler.linear(fitted));
    }
    final beside = width - actions.length * actionWidth;
    if (actions.isEmpty || word <= beside) {
      return Row(children: [Expanded(child: text), ...actions]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      text,
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
    ]);
  });
}

/// Text scale of the bottom navigation labels: the person's [userScale], or the largest part of it
/// with which the longest label fits [slotWidth] (the width of one destination) on one line, so no
/// word is ever broken. From 115 % the letter spacing tightens to leave the text more room.
({double scale, double letterSpacing}) navLabelScale(double userScale, double slotWidth,
    {List<String> labels = const ['Inicio', 'Rutinas', 'Progreso', 'Perfil']}) {
  double spacing(double scale) => scale > 1.15 ? .2 : 1;
  bool fits(double scale) => labels.every((label) {
        final painter = TextPainter(
          text: TextSpan(text: label, style: TextStyle(fontFamily: 'Poppins', fontSize: 12, letterSpacing: spacing(scale), fontWeight: FontWeight.w800)),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale),
          maxLines: 1,
        )..layout();
        final fit = painter.width <= slotWidth;
        painter.dispose();
        return fit;
      });
  if (userScale <= 1 || fits(userScale)) return (scale: userScale, letterSpacing: spacing(userScale));
  var scale = userScale;
  while (scale > 1 && !fits(scale)) {
    scale -= .05;
  }
  scale = scale < 1 ? 1.0 : scale;
  return (scale: scale, letterSpacing: spacing(scale));
}


/// M-15: the dropout risk is shown only while the study keeps it visible.
const showDropoutRisk = StudyConfig.showDropoutRisk;

const riskLevelLabels = {'LOW': 'Bajo', 'MODERATE': 'Moderado', 'HIGH': 'Alto', 'CRITICAL': 'Crítico'};

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key, this.initialTab = 0, this.tourTargets, this.tabController, this.tourReplay = false});
  final int initialTab;

  /// Inside the welcome tour: the real screen, with these keys on the
  /// highlighted elements and without the user's data (the first plan is
  /// still being prepared and is presented only after the tour).
  final DashboardTourTargets? tourTargets;

  /// Lets the tour drive and observe the selected tab.
  final ValueNotifier<int>? tabController;

  /// Tour replayed from Perfil: the first plan already exists, so the sample
  /// screen must not say it is being prepared.
  final bool tourReplay;

  bool get tourMode => tourTargets != null;
  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  late int _tab = widget.initialTab.clamp(0, 3);
  int get tab => widget.tabController?.value ?? _tab;
  set tab(int value) {
    if (widget.tabController != null) {
      widget.tabController!.value = value;
    } else {
      _tab = value;
    }
  }

  void _onExternalTab() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.tabController?.addListener(_onExternalTab);
  }

  @override
  void dispose() {
    widget.tabController?.removeListener(_onExternalTab);
    super.dispose();
  }
  bool searching = false, favoritesOnly = false;
  String category = 'Todos', query = '';
  String? selectedWeek;
  final favorites = <String>{};
  int? favoritesUser;
  bool favoritesLoaded = false;
  Future<void> loadFavorites(int? userId) async {
    if (favoritesLoaded && favoritesUser == userId) return;
    favoritesLoaded = true;
    favoritesUser = userId;
    favorites.clear();
    if (userId == null) return;
    try {
      final stored = await appSecureStorage.read(
        key: 'kora_favorites_$userId',
      );
      if (mounted && favoritesUser == userId && stored != null) {
        setState(
          () => favorites.addAll((jsonDecode(stored) as List).cast<String>()),
        );
      }
    } catch (_) {
      if (mounted) favoritesLoaded = false;
    }
  }

  Future<void> toggleFavorite(Json workout) async {
    final id = '${workout['plannedWorkoutId']}';
    final userId = ref.read(authViewModelProvider).user?.id;
    if (userId == null) return;
    final next = {...favorites};
    next.contains(id) ? next.remove(id) : next.add(id);
    try {
      await appSecureStorage.write(
        key: 'kora_favorites_$userId',
        value: jsonEncode(next.toList()),
      );
      if (mounted && ref.read(authViewModelProvider).user?.id == userId) {
        setState(() {
          favorites.clear();
          favorites.addAll(next);
        });
      }
    } catch (e) {
      if (mounted) {
        showInfo(
          'Favoritos',
          'No se pudo guardar el favorito. Inténtalo nuevamente.',
        );
      }
    }
  }

  Future<void> refresh() async {
    ref.invalidate(currentPlanProvider);
    ref.invalidate(weeklyMetricsProvider);
    ref.invalidate(interventionsProvider);
    ref.invalidate(dashboardProfileProvider);
    ref.invalidate(planAdaptationsProvider);
    ref.invalidate(planLimitationsProvider);
    // Each section renders its own error instead of hiding successful sections.
    await Future.wait<void>([
      ref
          .read(currentPlanProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace __) {}),
      ref
          .read(weeklyMetricsProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace __) {}),
      ref
          .read(interventionsProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace __) {}),
      ref
          .read(dashboardProfileProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace __) {}),
    ]);
  }

  Widget section<T>(
    AsyncValue<T> value,
    Widget Function(T) body,
    VoidCallback retry,
  ) => value.when(
    loading: () => const Padding(
      padding: EdgeInsets.all(20),
      child: LinearProgressIndicator(),
    ),
    error: (e, _) => KoraCard(
      child: Column(
        children: [
          Text(apiError(e)),
          TextButton(onPressed: retry, child: const Text('Reintentar')),
        ],
      ),
    ),
    data: body,
  );
  void showInfo(String title, String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(message)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    ),
  );
  Widget heading(String text) => Text(text, style: headingStyle);
  Widget label(String text, {Color color = Kora.muted}) => Text(
    text.toUpperCase(),
    style: TextStyle(
      color: color,
      fontSize: 12,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.7,
    ),
  );
  Widget surface(
    Widget child, {
    Color color = Colors.white,
    EdgeInsets padding = const EdgeInsets.all(22),
  }) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: const Color(0x0D0F2E25)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x050F2E25),
          offset: Offset(0, 2),
          blurRadius: 2,
        ),
      ],
    ),
    child: child,
  );
  /// Card of tappable rows (Perfil). ListTile paints its ink on the nearest
  /// Material; inside the decorated card that Material must be the card's own
  /// (transparent, clipped to the inner radius) or the splashes are hidden
  /// under the white background (Flutter 3.50 asserts it).
  Widget menuSurface(Widget rows) => surface(
    Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(29),
      clipBehavior: Clip.antiAlias,
      child: rows,
    ),
    padding: EdgeInsets.zero,
  );
  Widget tool(IconData icon, String tooltip, VoidCallback action) => IconButton(
    tooltip: tooltip,
    onPressed: action,
    icon: Icon(icon, size: 19),
    style: IconButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: Kora.sage,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
    ),
  );
  /// Category chip from planning `WorkoutFocus`; unknown focus is General.
  String categoryOf(Json workout) => workoutFocusLabels['${workout['focusCode']}'] ?? 'General';

  String photo(Json workout) => switch ('${workout['focusCode']}') {
    'FULL_BODY' => 'full_body',
    'UPPER_BODY' || 'PUSH' || 'PULL' => 'strength',
    'LOWER_BODY' || 'LEGS' => 'home_body',
    'CORE' => 'mobility',
    _ => 'full_body',
  };
  List<Json> workoutsOf(Json? plan) => jsonRows(
    plan?['workouts'] ?? [],
  )..sort((a, b) => '${a['scheduledDate']}'.compareTo('${b['scheduledDate']}'));
  Future<void> openWorkout(Json workout) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlannedWorkoutPage(workout: workout, effortGuidance: ref.read(currentPlanProvider).asData?.value?['effortGuidance']),
      ),
    );
    if (mounted) await refresh();
  }

  Widget routineCard(Json workout, {bool large = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openWorkout(workout),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (large)
              Stack(
                children: [
                  Image.asset(
                    'assets/images/kora/${photo(workout)}.jpg',
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
                  Positioned(
                    left: 18,
                    top: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Kora.lime,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        categoryOf(workout).toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  if (!large) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.asset(
                        'assets/images/kora/${photo(workout)}.jpg',
                        width: 78,
                        height: 86,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Kora.forest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            metricValue(
                              workout['expectedDurationMinutes'],
                              suffix: ' MIN',
                            ),
                            style: const TextStyle(
                              color: Kora.lime,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          '${workout['workoutName'] ?? 'Entrenamiento'}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          workoutStatus(workout['status']),
                          style: const TextStyle(
                            fontSize: 12,
                            letterSpacing: .6,
                            color: Kora.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Opciones de rutina',
                    icon: const Icon(
                      Icons.more_horiz,
                      size: 18,
                      color: Kora.sage,
                    ),
                    onSelected: (_) => toggleFavorite(workout),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'favorite',
                        child: Text(
                          favorites.contains('${workout['plannedWorkoutId']}')
                              ? 'Quitar de favoritos'
                              : 'Guardar en favoritos',
                        ),
                      ),
                    ],
                  ),
                  const Icon(Icons.chevron_right, size: 16, color: Kora.sage),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
  // Really no plan. During the first tour that is because the first plan is
  // being prepared (the tour starts its generation); otherwise, the usual state.
  Widget emptyPlan() => surface(
    widget.tourMode && !widget.tourReplay
        ? const Text('Tu primera rutina se está preparando. Aquí aparecerá cuando esté lista.')
        : Column(
            children: [
              const Text('No tienes un plan disponible.'),
              TextButton(
                onPressed: () => context.go('/account-setup'),
                child: const Text('Preparar mi plan'),
              ),
            ],
          ),
  );
  Widget heroPlan(Json? plan) {
    if (plan == null) return emptyPlan();
    final weekLabel = planWeekLabel(weekStartDate: plan['weekStartDate'], weekEndDate: plan['weekEndDate'], now: DateTime.now());
    return ClipRRect(
      borderRadius: BorderRadius.circular(34),
      child: ColoredBox(
        color: Kora.forest,
        child: CustomPaint(
          painter: const KoraPattern(color: Color(0x183E6A33)),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Kora.lime,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const KoraLogo(width: 48),
                    ),
                    const SizedBox(width: 8),
                    // Label and week on two lines: side by side, a 12 px label
                    // broke inside a word («SEMA/NA») on 320 px phones.
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label(
                            (plan['planVersion'] as num? ?? 1) > 1
                                ? 'Tu plan de la semana · v${plan['planVersion']}'
                                : 'Tu plan de la semana',
                            color: Kora.lime,
                          ),
                          if (weekLabel != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              weekLabel,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Scales down instead of breaking a word («Muévet/e» at 320 px).
                          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: const Text.rich(
                            TextSpan(
                              text: 'Muévete\n',
                              children: [
                                TextSpan(
                                  text: 'a tu ritmo',
                                  style: TextStyle(color: Kora.lime),
                                ),
                              ],
                            ),
                            style: TextStyle(
                              fontSize: 27,
                              height: 1.1,
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -.8,
                            ),
                          )),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => setState(() {
                              tab = 1;
                              favoritesOnly = false;
                            }),
                            style: FilledButton.styleFrom(
                              backgroundColor: Kora.lime,
                              foregroundColor: Kora.forest,
                              minimumSize: const Size(48, 48),
                              tapTargetSize: MaterialTapTargetSize.padded,
                              shape: const StadiumBorder(),
                            ),
                            child: const FittedBox(fit: BoxFit.scaleDown, child: Text(
                              'VER PLAN  ›',
                              softWrap: false,
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                              )),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.asset(
                        'assets/images/kora/challenge.jpg',
                        width: 110,
                        height: 120,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Withdrawn from the study: no weekly summaries are prepared any more, so
  /// texts that promise them would be wrong. Metrics already calculated are shown.
  bool get withdrawnFromStudy => ref.watch(authViewModelProvider).user?.withdrawnAt != null;

  Widget compactProgress(List<Json> rows) {
    final metric = rows.firstOrNull;
    final percent = metric?['weightedAdherencePct'] as num?;
    return InkWell(
      onTap: () => setState(() => tab = 2),
      borderRadius: BorderRadius.circular(30),
      child: surface(
        Row(
          children: [
            SizedBox(
              width: 49,
              height: 49,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: percent == null
                          ? 0
                          : (percent / 100).clamp(0, 1).toDouble(),
                      color: Kora.lime,
                      backgroundColor: Kora.ivory,
                      strokeWidth: 4,
                    ),
                  ),
                  Text(
                    metricValue(percent, suffix: '%'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tu progreso',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  Text(
                    metric == null
                        ? (withdrawnFromStudy ? 'Sin resúmenes semanales desde tu retirada' : 'Tus datos aparecerán al cerrar tu primera semana')
                        : '${metricValue(metric['completedWorkouts'])}/${metricValue(metric['scheduledWorkouts'])} entrenamientos',
                    style: const TextStyle(fontSize: 12, color: Kora.muted),
                  ),
                  if (metric != null)
                    Text(
                      'Semana del ${displayDate(metric['weekStartDate'])}',
                      style: const TextStyle(fontSize: 12, color: Kora.muted),
                    ),
                ],
              ),
            ),
            const CircleAvatar(
              radius: 18,
              backgroundColor: Kora.ivory,
              child: Icon(Icons.arrow_forward, size: 16, color: Kora.forest),
            ),
          ],
        ),
      ),
    );
  }

  Widget todayRoutines(Json? plan) {
    if (plan == null) return const SizedBox.shrink();
    final all = workoutsOf(plan);
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final todayRows = all.where((w) => w['scheduledDate'] == today).toList();
    final future = all
        .where((w) => '${w['scheduledDate']}'.compareTo(today) > 0)
        .toList();
    final rows = todayRows.isNotEmpty ? todayRows : future;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                todayRows.isNotEmpty ? 'Rutinas para hoy' : 'Próximas rutinas',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                tab = 1;
                favoritesOnly = false;
              }),
              child: label('Explorar todas'),
            ),
          ],
        ),
        if (rows.isEmpty)
          surface(
            const Text(
              'No tienes entrenamientos programados para hoy o los próximos días.',
            ),
          ),
        for (final workout in rows.take(2)) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              trainingDay(workout['scheduledDate']),
              style: const TextStyle(color: Kora.muted, fontSize: 12),
            ),
          ),
          routineCard(workout, large: true),
        ],
      ],
    );
  }

  Widget routines(Json? plan) {
    if (plan == null) return emptyPlan();
    final all = workoutsOf(plan);
    final categories = [
      'Todos',
      ...all.map(categoryOf).toSet(),
    ];
    final activeCategory = categories.contains(category) ? category : 'Todos';
    final rows = all
        .where(
          (w) =>
              (activeCategory == 'Todos' || categoryOf(w) == activeCategory) &&
              '${w['workoutName']}'.toLowerCase().contains(
                query.toLowerCase(),
              ) &&
              (!favoritesOnly ||
                  favorites.contains('${w['plannedWorkoutId']}')),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (searching)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: TextField(
              onChanged: (value) => setState(() => query = value),
              decoration: const InputDecoration(
                hintText: 'Buscar en mi plan',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final value in categories)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: Text(
                      value.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    selected: activeCategory == value,
                    onSelected: (_) => setState(() => category = value),
                    selectedColor: Kora.lime,
                    backgroundColor: Colors.white,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final day in rows.map((w) => w['scheduledDate']).toSet()) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              trainingDay(day),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Kora.muted,
              ),
            ),
          ),
          for (final workout in rows.where((w) => w['scheduledDate'] == day))
            routineCard(workout),
        ],
        if (rows.isEmpty)
          surface(
            Text(
              favoritesOnly
                  ? 'No tienes rutinas favoritas en este plan y filtro.'
                  : 'No hay rutinas para este filtro.',
            ),
          ),
      ],
    );
  }

  Widget progress(List<Json> rows, List<Json> interventions, [List<Json>? adaptations]) {
    if (rows.isEmpty) {
      return surface(
        Text(withdrawnFromStudy
            ? 'No hay métricas semanales calculadas. Desde tu retirada del estudio Kora ya no prepara resúmenes semanales.'
            : 'Todavía no hay métricas semanales calculadas. Aparecerán cuando termine tu primera semana con plan: se calculan cada lunes con lo que registraste.'),
      );
    }
    final metric =
        rows.where((r) => r['weekStartDate'] == selectedWeek).firstOrNull ??
        rows.first;
    final index = rows.indexOf(metric);
    final previous = index + 1 < rows.length
        ? rows[index + 1]['weightedAdherencePct'] as num?
        : null;
    final pct = metric['weightedAdherencePct'] as num?;
    final change = pct == null || previous == null ? null : pct - previous;
    final chart = rows.take(7).toList().reversed.toList();
    // generation: GET /users/me/plan/adaptations says whether the plan that
    // came out of an adaptation really changed (`resultado`). Without that
    // record, fall back to interventions: the backend stores one every week,
    // NONE included, so only a real adjustment counts.
    final adaptation = metric['planId'] == null
        ? null
        : adaptations?.where((a) => a['resultingPlanId'] == metric['planId']).firstOrNull;
    final adjusted = adaptation != null
        ? appliedAdaptationResults.contains(adaptation['resultado'])
        : metric['planId'] != null &&
            interventions.any(
              (r) =>
                  r['resultingPlanId'] == metric['planId'] &&
                  ((r['adjustmentTypes'] as List?) ?? const [])
                      .any((t) => t != 'NONE'),
            );
    final coverage = metric['registrationCoveragePct'] as num?;
    final observed = metric['observedAdherencePct'] as num?;
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: DropdownButton<String>(
            value: '${metric['weekStartDate']}',
            underline: const SizedBox.shrink(),
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            // With large text «Semana del dd/mm/aaaa» did not fit its row (it overflowed at 200 %):
            // the selector takes the width it has and the selected week wraps, still on the right.
            isExpanded: true,
            itemHeight: null,
            selectedItemBuilder: (context) => [
              for (final r in rows)
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'Semana del ${displayDate(r['weekStartDate'])}',
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontSize: 12, color: Kora.muted),
                  ),
                ),
            ],
            items: [
              for (final r in rows)
                DropdownMenuItem(
                  value: '${r['weekStartDate']}',
                  child: Text(
                    'Semana del ${displayDate(r['weekStartDate'])}',
                    style: const TextStyle(fontSize: 12, color: Kora.muted),
                  ),
                ),
            ],
            onChanged: (v) => setState(() => selectedWeek = v),
          ),
        ),
        surface(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: label('Adherencia semanal')),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Kora.lime,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.bar_chart, size: 21),
                  ),
                ],
              ),
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    metricValue(pct, suffix: '%'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 30,
                    ),
                  ),
                  if (change != null)
                    Text(
                      '${change >= 0 ? '+' : ''}${metricValue(change)} puntos frente a la semana anterior',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: Kora.muted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 160,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final r in chart)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Semantics(
                                label:
                                    'Semana del ${displayDate(r['weekStartDate'])}: ${metricValue(r['weightedAdherencePct'], suffix: '%')}',
                                child: Container(
                                  height: r['weightedAdherencePct'] is num
                                      ? ((r['weightedAdherencePct'] as num)
                                                    .clamp(0, 100) /
                                                100 *
                                                110)
                                            .toDouble()
                                      : 0,
                                  constraints: const BoxConstraints(
                                    maxWidth: 36,
                                  ),
                                  decoration: BoxDecoration(
                                    color: r == metric
                                        ? Kora.lime
                                        : Kora.forest,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                displayDate(r['weekStartDate']).substring(0, 5),
                                style: const TextStyle(
                                  color: Kora.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              label('Por semana · últimos ${chart.length} registros'),
            ],
          ),
        ),
        const SizedBox(height: 20),
        // Two cards side by side, stacked on narrow phones so no word is split.
        LayoutBuilder(builder: (context, box) {
          final sessions = surface(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label('Sesiones'),
                      const SizedBox(height: 18),
                      Text.rich(
                        TextSpan(
                          text: metricValue(metric['completedWorkouts']),
                          style: const TextStyle(
                            fontSize: 32,
                            color: Kora.lime,
                            fontWeight: FontWeight.w900,
                          ),
                          children: [
                            TextSpan(
                              text:
                                  ' / ${metricValue(metric['scheduledWorkouts'])}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${metricValue(metric['totalTrainingMinutes'])} min entrenados',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  color: Kora.forest,
                );
          final adaptationCard = surface(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label('Adaptación'),
                      const SizedBox(height: 18),
                      Text(
                        adjusted
                            ? 'Plan adaptado a ti'
                            : 'Sin ajustes registrados',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Icon(Icons.auto_awesome, size: 20),
                    ],
                  ),
                  color: Kora.lime,
                );
          if (box.maxWidth < 360) return Column(children: [sessions, const SizedBox(height: 16), adaptationCard]);
          return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: sessions), const SizedBox(width: 16), Expanded(child: adaptationCard),
          ]));
        }),
        const SizedBox(height: 12),
        Text(
          [
            'Actualizado el ${displayDate(metric['calculatedAt'])}',
            if (showDropoutRisk && riskLevelLabels[metric['riskLevel']] != null)
              'Riesgo de abandono: ${riskLevelLabels[metric['riskLevel']]}',
          ].join(' · '),
          style: const TextStyle(color: Kora.muted, fontSize: 12),
        ),
        // V30: how much of the week has a record. A low value means missing
        // data, not 0 % adherence, so the observed value is shown apart.
        if (coverage != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              [
                'Registraste ${metricValue(metric['recordedWorkouts'])} de ${metricValue(metric['scheduledWorkouts'])} entrenamientos (${metricValue(coverage, suffix: '%')})',
                if (coverage < 100 && observed != null)
                  'De lo que registraste, cumpliste el ${metricValue(observed, suffix: '%')}',
              ].join(' · '),
              style: const TextStyle(color: Kora.muted, fontSize: 12),
            ),
          ),
        if (notFeasibleExplanation(adaptation) case final text?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(text, style: const TextStyle(color: Kora.muted, fontSize: 12)),
          )
        else if (adaptation?['motivoTexto'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('${adaptation!['motivoTexto']}', style: const TextStyle(color: Kora.muted, fontSize: 12)),
          ),
      ],
    );
  }

  /// Every weekly adaptation, newest first, in plain words (GET /users/me/plan/adaptations).
  Widget adaptationHistory(List<Json> rows) => Column(
    key: const Key('adaptation-history'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      label('Historial de adaptaciones'),
      const SizedBox(height: 12),
      if (rows.isEmpty)
        const Text('Todavía no hay semanas cerradas con su adaptación.', style: TextStyle(fontSize: 12, color: Kora.muted)),
      for (final row in adaptationHistoryOf(rows))
        Padding(padding: const EdgeInsets.only(bottom: 10), child: AdaptationCard(adaptation: row, showWeek: true)),
    ],
  );

  Widget adjustments(List<Json> rows) => surface(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label('♧  Resumen de ajustes'),
        const SizedBox(height: 16),
        if (rows.isEmpty)
          const Text(
            'Tu plan aún no tiene ajustes registrados.',
            style: TextStyle(fontSize: 12, color: Kora.muted),
          ),
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const Divider(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CircleAvatar(
                radius: 20,
                backgroundColor: Kora.ivory,
                child: Icon(Icons.trending_up, color: Kora.sage, size: 18),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ajuste del ${displayDate(row['appliedAt'])}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${row['messageShown'] ?? 'Ajuste aplicado al plan.'}',
                      style: const TextStyle(
                        color: Kora.muted,
                        fontSize: 12,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
  void notifications() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => Consumer(
      builder: (context, ref, _) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .65,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading('Novedades de tu plan'),
                const SizedBox(height: 20),
                section(
                  ref.watch(interventionsProvider),
                  adjustments,
                  () => ref.invalidate(interventionsProvider),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  Widget avatar(String name, {bool large = false}) => Container(
    width: large ? 104 : 38,
    height: large ? 104 : 38,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(large ? 30 : 14),
      border: Border.all(color: Kora.lime, width: 2),
    ),
    child: Container(
      decoration: BoxDecoration(
        color: const Color(0xFFE4EBD6),
        borderRadius: BorderRadius.circular(large ? 24 : 10),
      ),
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? 'K' : name[0].toUpperCase(),
        style: TextStyle(
          fontSize: large ? 44 : 18,
          fontWeight: FontWeight.w800,
          color: Kora.forest,
        ),
      ),
    ),
  );
  Widget menuRow(
    IconData icon,
    String text,
    VoidCallback action, {
    bool danger = false,
    Key? key,
  }) => ListTile(
    key: key,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18),
    leading: Icon(icon, color: danger ? Colors.redAccent : Kora.sage, size: 20),
    title: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: danger ? Colors.redAccent : Kora.forest,
      ),
    ),
    trailing: danger ? null : const Icon(Icons.chevron_right, size: 16),
    onTap: action,
  );
  /// GET /users/me/plan/limitations. Informative: hidden while loading or on
  /// error so it never blocks the routines below.
  Widget planLimitations() {
    final items = jsonRows(ref.watch(planLimitationsProvider).asData?.value['limitations']);
    if (items.isEmpty) return const SizedBox.shrink();
    // M-14: informative notes of the plan, folded so they never hide the
    // routines; pain and safety notices stay above, always open.
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: surface(
        Material(
          type: MaterialType.transparency,
          child: ExpansionTile(
            key: const Key('plan-limitations'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            shape: const Border(),
            collapsedShape: const Border(),
            title: Text(items.length == 1 ? 'Tu plan tiene 1 nota' : 'Tu plan tiene ${items.length} notas', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            subtitle: const Text('Lo que tu plan de esta semana no puede cubrir. Toca para leerlas.', style: TextStyle(color: Kora.muted, fontSize: 13)),
            children: [
              for (final item in items) ...[
                const SizedBox(height: 10),
                Text('${item['title'] ?? 'Nota del plan'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                if (item['message'] != null)
                  Text('${item['message']}', style: const TextStyle(color: Kora.muted, fontSize: 13, height: 1.5)),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
        color: Kora.ivory,
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
      ),
    );
  }

  void reminders() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const SafeArea(child: RemindersSheet()),
  );

  void pushPreferences() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const SafeArea(child: PushPreferencesSheet()),
  );

  void painExclusions() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .7,
        child: const PainExclusionsSheet(),
      ),
    ),
  );

  void planHistory() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .7,
        child: const PlanHistorySheet(),
      ),
    ),
  );

  Widget studyStatus() => Consumer(builder: (context, ref, _) {
    final user = ref.watch(authViewModelProvider).user;
    if (user == null) return const SizedBox.shrink();
    if (!user.studyParticipant) {
      return const Text('No participas en el estudio.', style: TextStyle(color: Kora.muted));
    }
    if (user.withdrawnAt != null) {
      return Text('Te retiraste del estudio el ${displayDate(user.withdrawnAt!.toIso8601String())}.', style: const TextStyle(color: Kora.muted));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Participas en el estudio${user.participantCode == null ? '' : ' · código ${user.participantCode}'}.'),
      TextButton(
        onPressed: () => withdraw(context),
        style: TextButton.styleFrom(foregroundColor: Colors.redAccent, padding: EdgeInsets.zero),
        child: const Text('Retirarme del estudio'),
      ),
    ]);
  });

  /// What the backend has recorded for this person (`GET /users/me/consents`),
  /// one line per kind of document: the research consent, the terms and the
  /// privacy policy are different things. Nothing is shown that is not in the
  /// server's history; nothing at all if the check fails.
  Widget consentsSummary() => Consumer(builder: (context, ref, _) {
    final status = ref.watch(consentStatusProvider).asData?.value;
    if (status == null) return const SizedBox.shrink();
    final published = ref.watch(publishedDocumentsProvider).asData?.value ?? const PublishedDocuments();
    Widget row(ConsentType type) {
      final record = status.accepted(type);
      final current = status.currentVersions[type];
      final date = record?.grantedAt == null ? '' : ' el ${displayDate(record!.grantedAt!)}';
      final text = switch (type) {
        ConsentType.studyParticipation => record == null
            ? 'Consentimiento del estudio: no hay ninguno registrado.'
            : record.withoutApprovedDocument
                ? 'Participación en el estudio registrada$date sin un consentimiento informado publicado (etiqueta ${record.version}, no es un documento aprobado).'
                : 'Consentimiento del estudio: aceptado$date (versión ${record.version}).',
        _ => record == null
            ? (current == null ? '${type.label}: todavía sin versión publicada.' : '${type.label}: pendiente de aceptar (versión $current).')
            : record.acknowledgement
                ? '${type.label}: informada$date (versión ${record.version}).'
                : current != null && record.version != current
                    ? '${type.label}: aceptaste la versión ${record.version}$date; la vigente es la $current.'
                    : '${type.label}: aceptada$date (versión ${record.version}).',
      };
      final document = record == null ? null : published.find(type, record.version);
      return Row(children: [
        Expanded(child: Text(text, style: const TextStyle(color: Kora.muted, height: 1.5))),
        if (document != null)
          TextButton(
            onPressed: () => DocumentReaderPage.open(context, document),
            child: const Text('Leer'),
          ),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Documentos', style: TextStyle(fontWeight: FontWeight.w800)),
        row(ConsentType.studyParticipation),
        row(ConsentType.termsOfService),
        row(ConsentType.privacyPolicy),
      ]),
    );
  });

  Future<void> withdraw(BuildContext sheetContext) async {
    final confirmed = await showDialog<bool>(
      context: sheetContext,
      builder: (context) => AlertDialog(
        title: const Text('Retirarme del estudio'),
        content: const Text('Dejarás de participar en el estudio. Los datos que ya registraste no se borran. '
            'Desde ese momento Kora no prepara rutinas nuevas: podrás consultar tu historial y el plan de la semana en curso.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Retirarme')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(authViewModelProvider.notifier).withdrawFromStudy();
    } catch (e) {
      if (mounted) showInfo('Retirarme del estudio', apiError(e));
    }
  }

  Future<void> logout() async {
    try {
      await ref.read(authViewModelProvider.notifier).logout();
      if (mounted) context.go('/login');
    } catch (e) {
      if (mounted) showInfo('Cerrar sesión', apiError(e));
    }
  }

  Widget profileBody(
    String name,
    String email,
    AsyncValue<Json?> profile,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 22),
      Center(child: avatar(name, large: true)),
      const SizedBox(height: 18),
      Center(
        child: Text(
          name,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
        ),
      ),
      const SizedBox(height: 7),
      Center(
        child: Text(
          email,
          style: const TextStyle(fontSize: 12, color: Kora.muted),
        ),
      ),
      const SizedBox(height: 34),
      label('Actividad'),
      const SizedBox(height: 16),
      menuSurface(
        Column(
          children: [
            menuRow(
              Icons.favorite_border,
              'Mis favoritos',
              () => setState(() {
                tab = 1;
                favoritesOnly = true;
                category = 'Todos';
                query = '';
              }),
            ),
            const Divider(height: 1),
            menuRow(Icons.notifications_none, 'Novedades de tu plan', notifications),
            const Divider(height: 1),
            menuRow(Icons.alarm, 'Recordatorios', reminders, key: widget.tourTargets?.reminders),
            const Divider(height: 1),
            menuRow(Icons.phone_android, 'Avisos en el teléfono', pushPreferences),
            const Divider(height: 1),
            menuRow(Icons.history, 'Historial de planes', planHistory),
            const Divider(height: 1),
            menuRow(Icons.healing_outlined, 'Ejercicios excluidos por dolor', painExclusions),
          ],
        ),
      ),
      const SizedBox(height: 30),
      label('Configuración'),
      const SizedBox(height: 16),
      menuSurface(
        Column(
          children: [
            menuRow(
              Icons.person_outline,
              'Cuenta',
              () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                builder: (_) => SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        heading('Mi cuenta'),
                        Text(email),
                        const SizedBox(height: 20),
                        section(
                          profile,
                          (data) => Text(
                            data == null
                                ? 'No hay perfil registrado.'
                                : '${data['goalText'] ?? ''}\nCumpleaños: ${displayDate(data['birthDate'])}\nEstatura: ${metricValue(data['heightCm'], suffix: ' cm')}\nPeso: ${metricValue(data['currentWeightKg'], suffix: ' kg')}\n${metricValue(data['daysPerWeek'])} días · ${metricValue(data['sessionMinutes'], suffix: ' min')}${avoidedMovements(data)}',
                          ),
                          () => ref.invalidate(dashboardProfileProvider),
                        ),
                        const SizedBox(height: 20),
                        const Text('Perfil de solo lectura: se mantiene durante todo el estudio.', style: TextStyle(color: Kora.muted)),
                        const SizedBox(height: 20),
                        studyStatus(),
                        consentsSummary(),
                        // Deleting the account is not withdrawing from the study: it has
                        // its own screen, and only appears when the backend service exists.
                        if (AppLinks.accountDeletionEnabled) ...[
                          const SizedBox(height: 12),
                          const Divider(),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              context.push(AppRoutes.deleteAccount);
                            },
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Eliminar mi cuenta'),
                            style: TextButton.styleFrom(foregroundColor: Colors.red.shade800, padding: EdgeInsets.zero),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            menuRow(
              Icons.help_outline,
              'Ayuda y soporte',
              () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                builder: (_) => const SafeArea(child: HelpSheet()),
              ),
            ),
            const Divider(height: 1),
            menuRow(
              Icons.pets_outlined,
              'Ver recorrido de Kora',
              () => context.push(welcomeReplayRoute),
              key: widget.tourTargets?.tourReplay,
            ),
            const Divider(height: 1),
            menuRow(Icons.logout, 'Cerrar sesión', logout, danger: true),
          ],
        ),
      ),
      const SizedBox(height: 28),
      surface(
        const Row(
          children: [
            Expanded(
              child: Text(
                'Tu rutina también cuenta.\nSigue adelante.',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
            Icon(Icons.eco_outlined, color: Kora.lime),
          ],
        ),
        color: Kora.ivory,
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authViewModelProvider).user;
    if (!favoritesLoaded || favoritesUser != user?.id) {
      Future.microtask(() => loadFavorites(user?.id));
    }
    // Kapi's tour is only a layer over this same screen: the person's real plan,
    // metrics, history and profile (read-only), with their real loading and
    // error states. Nothing is replaced by an empty or sample state.
    final tour = widget.tourMode;
    final plan = ref.watch(currentPlanProvider);
    final metrics = ref.watch(weeklyMetricsProvider);
    final interventions = ref.watch(interventionsProvider);
    final profile = ref.watch(dashboardProfileProvider);
    // Keeps workout reminders in sync with the plan (best effort, no UI).
    // Not during the tour: it would ask for the notification permission mid-way.
    if (!tour) ref.watch(reminderSyncProvider);
    return KoraPage(
      patternColor: const Color(0x0AD9FF59),
      maxWidth: 600,
      // Labels grow with the person's text up to the width each destination has: never a word
      // broken in two («Progres/o»). Each destination keeps its tooltip (shown full size on a long
      // press) and its label for screen readers.
      bottomNavigationBar: LayoutBuilder(builder: (context, constraints) {
        final nav = navLabelScale(MediaQuery.textScalerOf(context).scale(1), constraints.maxWidth / 4 - 2);
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: nav.scale,
          child: NavigationBarTheme(
        data: NavigationBarThemeData(
          height: 76 + (nav.scale - 1) * 16,
          backgroundColor: Colors.white,
          indicatorColor: Kora.lime,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              fontFamily: 'Poppins',
              fontSize: 12,
              letterSpacing: nav.letterSpacing,
              fontWeight: FontWeight.w800,
              color: states.contains(WidgetState.selected)
                  ? Kora.forest
                  : Kora.muted,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              size: 22,
              color: states.contains(WidgetState.selected)
                  ? Kora.forest
                  : Kora.muted,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (value) => setState(() {
            tab = value;
            favoritesOnly = false;
          }),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              label: 'Inicio',
            ),
            NavigationDestination(
              key: widget.tourTargets?.navRoutines,
              icon: const Icon(Icons.fitness_center),
              label: 'Rutinas',
            ),
            NavigationDestination(
              key: widget.tourTargets?.navProgress,
              icon: const Icon(Icons.bar_chart),
              label: 'Progreso',
            ),
            NavigationDestination(
              key: widget.tourTargets?.navProfile,
              icon: const Icon(Icons.person_outline),
              label: 'Perfil',
            ),
          ],
        ),
          ),
        );
      }),
      child: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          key: ValueKey(tab),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
          children: [
            if (tab == 0)
              Row(
                children: [
                  const Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: KoraLogo(width: 56),
                    ),
                  ),
                  tool(
                    Icons.notifications_none,
                    'Novedades de tu plan',
                    notifications,
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => setState(() => tab = 3),
                    child: avatar(user?.firstName ?? ''),
                  ),
                ],
              )
            else
              TabHeading(
                title: tab == 1
                    ? (favoritesOnly ? 'Mis favoritos' : 'Rutinas')
                    : tab == 2
                    ? 'Tu Evolución'
                    : 'Perfil',
                actions: [
                  if (tab == 1)
                    tool(
                      Icons.search,
                      'Buscar rutinas',
                      () => setState(() {
                        searching = !searching;
                        if (!searching) query = '';
                      }),
                    ),
                  if (tab == 2) tool(Icons.refresh, 'Actualizar datos', refresh),
                ],
              ),
            const SizedBox(height: 26),
            if (tab == 0) ...[
              heading(user == null ? 'Hola' : 'Hola, ${user.firstName}'),
              const SizedBox(height: 4),
              const Text(
                'Hoy también cuentas.',
                style: TextStyle(color: Kora.muted, fontSize: 12),
              ),
              const SizedBox(height: 26),
              // Withdrawn from the study: the plan of the week in course and the
              // history stay readable, but nothing new is prepared (same terms as
              // the withdrawal dialog). Never a generation request from here.
              if (user?.withdrawnAt case final withdrawnAt?) ...[
                KoraCard(
                  key: const Key('withdrawn-notice'),
                  child: Text(
                    'Te retiraste del estudio el ${displayDate(withdrawnAt.toIso8601String())}. Kora ya no prepara rutinas nuevas ni '
                    'resúmenes semanales; puedes consultar tu historial y el plan de la semana en curso.',
                    style: const TextStyle(fontSize: 14, height: 1.45),
                  ),
                ),
                const SizedBox(height: 18),
              ],
              KeyedSubtree(
                key: widget.tourTargets?.planCard,
                child: section(
                  plan,
                  heroPlan,
                  () => ref.invalidate(currentPlanProvider),
                ),
              ),
              const SizedBox(height: 26),
              section(
                metrics,
                compactProgress,
                () => ref.invalidate(weeklyMetricsProvider),
              ),
              const SizedBox(height: 22),
              if (plan.hasValue) todayRoutines(plan.value),
            ],
            if (tab == 1) ...[
              const PainSafetyNotices(),
              planLimitations(),
              KeyedSubtree(
                key: widget.tourTargets?.routines,
                child: section(
                  plan,
                  routines,
                  () => ref.invalidate(currentPlanProvider),
                ),
              ),
            ],
            if (tab == 2) ...[
              KeyedSubtree(
                key: widget.tourTargets?.progress,
                child: section(
                  metrics,
                  (rows) => progress(rows, interventions.asData?.value ?? [], ref.watch(planAdaptationsProvider).asData?.value),
                  () => ref.invalidate(weeklyMetricsProvider),
                ),
              ),
              const SizedBox(height: 24),
              section(
                interventions,
                adjustments,
                () => ref.invalidate(interventionsProvider),
              ),
              const SizedBox(height: 24),
              section(
                ref.watch(planAdaptationsProvider),
                adaptationHistory,
                () => ref.invalidate(planAdaptationsProvider),
              ),
              const SizedBox(height: 24),

            ],
            if (tab == 3)
              profileBody(
                user?.fullName ?? 'Mi cuenta',
                user?.email ?? '',
                profile,
              ),
          ],
        ),
      ),
    );
  }
}
