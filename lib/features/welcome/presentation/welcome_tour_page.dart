import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/widgets/kora_ui.dart';
import '../../../shared/widgets/mascot/kora_mascot.dart';
import '../../../core/api/api_error.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../../dashboard/data/dashboard_repository.dart';
import '../../dashboard/presentation/dashboard_tour_targets.dart';
import '../../plans/data/plan_repository.dart';
import '../../dashboard/presentation/pages/dashboard_page.dart';
import '../data/welcome_store.dart';
import 'first_plan_generation_controller.dart';
import 'kapi_precache.dart';
import 'welcome_routes.dart';
import 'tour/tour_spotlight.dart';
import 'tour/tour_steps.dart';


/// Welcome tour over the real dashboard, while the first plan is generated.
///
/// Kapi is a help layer over the person's real screens: their plan, workouts,
/// metrics and history, as Kora shows them (read-only). A highlight waits until
/// its data is loaded; an error is shown as it is, with «Reintentar».
///
/// First time ([replay] false): mandatory (no skip, except after a loading
/// error), progress saved per user at every step and marked completed only on
/// the last one; the generation is started (or resumed) on entry and checked
/// again when the tour ends. Replay: same steps from Perfil, nothing is saved
/// or generated, and it can be closed at any step.
class WelcomeTourPage extends ConsumerStatefulWidget {
  const WelcomeTourPage({super.key, this.replay = false, this.steps = welcomeTourSteps});
  final bool replay;
  final List<TourStep> steps;

  @override
  ConsumerState<WelcomeTourPage> createState() => _WelcomeTourPageState();
}

class _WelcomeTourPageState extends ConsumerState<WelcomeTourPage> {
  final targets = DashboardTourTargets();
  final tab = ValueNotifier<int>(0);
  final _stackKey = GlobalKey();
  int step = 0;
  bool loaded = false;
  Rect? hole;

  TourStep get current => widget.steps[step];
  int? get _userId => ref.read(authViewModelProvider).user?.id;

  @override
  void initState() {
    super.initState();
    tab.addListener(_onTabChanged);
    // Before any connection problem: the result screens must show Kapi offline too.
    precacheKapi();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    tab.removeListener(_onTabChanged);
    tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    var start = 0;
    final userId = _userId;
    if (!widget.replay && userId != null) {
      // The plan is requested at the same time the tour starts, never after.
      ref.read(firstPlanGenerationProvider.notifier).start();
      final saved = await ref.read(welcomeStoreProvider).load(userId);
      if (saved.tourStatus == TourStatus.inProgress) start = saved.tourStep.clamp(0, widget.steps.length - 1);
      await ref.read(welcomeStoreProvider).update(userId, (p) => p.copyWith(tourStatus: TourStatus.inProgress, tourStep: start));
    }
    if (!mounted) return;
    setState(() {
      loaded = true;
      step = start;
    });
    tab.value = current.tab;
    _measureAfterFrame();
  }

  void _onTabChanged() {
    if (!loaded) return;
    final goes = current.goesToTab;
    if (goes != null && tab.value == goes) {
      _go(step + 1);
    } else if (tab.value != current.tab) {
      // Only the highlighted tab may be opened during the tour.
      tab.value = current.tab;
    }
  }

  Future<void> _go(int next) async {
    if (next < 0) return;
    if (next >= widget.steps.length) return _finish();
    setState(() {
      step = next;
      hole = null;
    });
    if (tab.value != current.tab) tab.value = current.tab;
    final userId = _userId;
    if (!widget.replay && userId != null) {
      await ref.read(welcomeStoreProvider).update(userId, (p) => p.copyWith(tourStatus: TourStatus.inProgress, tourStep: next));
    }
    _measureAfterFrame();
  }

  void _next() {
    final goes = current.goesToTab;
    if (goes != null) {
      tab.value = goes; // same as tapping the highlighted tab
    } else {
      _go(step + 1);
    }
  }

  Future<void> _finish() async {
    if (widget.replay) {
      context.canPop() ? context.pop() : context.go('/dashboard');
      return;
    }
    final userId = _userId;
    if (userId != null) {
      await ref.read(welcomeStoreProvider).update(userId, (p) => p.copyWith(tourStatus: TourStatus.completed, tourStep: widget.steps.length - 1));
    }
    if (mounted) context.go(welcomeResultRoute);
  }

  void _measureAfterFrame() => WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

  /// The real data of a step: whether the person has it, still loading, or an error.
  /// A refresh keeps the value already shown.
  /// [watch] only from build; elsewhere the value is read.
  AsyncValue<bool>? _dataOf(TourStep s, {bool watch = false}) => switch (s.data) {
        TourData.plan => (watch ? ref.watch(currentPlanProvider) : ref.read(currentPlanProvider)).whenData((plan) => plan != null),
        TourData.metrics => (watch ? ref.watch(weeklyMetricsProvider) : ref.read(weeklyMetricsProvider)).whenData((rows) => rows.isNotEmpty),
        TourData.none => null,
      };

  bool _waiting(AsyncValue<bool>? data) => data != null && !data.hasValue && !data.hasError;

  void _retry() {
    switch (current.data) {
      case TourData.plan:
        ref.invalidate(currentPlanProvider);
      case TourData.metrics:
        ref.invalidate(weeklyMetricsProvider);
      case TourData.none:
        break;
    }
  }

  Future<void> _measure() async {
    if (!mounted) return;
    // The highlight is placed only on loaded data, never on a loading bar.
    if (_waiting(_dataOf(current))) {
      if (hole != null) setState(() => hole = null);
      return;
    }
    final key = current.target?.call(targets);
    final targetContext = key?.currentContext;
    if (targetContext == null) {
      if (hole != null) setState(() => hole = null);
      return;
    }
    final reduce = MediaQuery.disableAnimationsOf(context);
    await Scrollable.ensureVisible(targetContext, alignment: .35, duration: reduce ? Duration.zero : const Duration(milliseconds: 250));
    // The new scroll offset is laid out in the next frame: measure after it,
    // or the ring lands on whatever was there before scrolling.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || key!.currentContext == null) return;
    final box = key.currentContext!.findRenderObject() as RenderBox?;
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || stack == null || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero, ancestor: stack) & box.size;
    if (rect != hole) setState(() => hole = rect);
  }

  @override
  Widget build(BuildContext context) {
    // When the plan or the metrics arrive (or are refreshed), the highlight is placed again.
    ref.listen(currentPlanProvider, (_, _) => _measureAfterFrame());
    ref.listen(weeklyMetricsProvider, (_, _) => _measureAfterFrame());
    final data = loaded ? _dataOf(current, watch: true) : null;
    final hasData = data?.asData?.value == true;
    final failed = data != null && data.hasError && !data.hasValue;
    return PopScope(
      canPop: false,
      // System back / predictive back gesture (Android 16): one step back.
      // On the first step the user is never trapped: the replay returns to
      // Perfil, and the mandatory first tour leaves the app with its progress
      // saved (it resumes on the same step when Kora is opened again).
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (step > 0) {
          _go(step - 1);
        } else if (widget.replay) {
          _finish();
        } else {
          SystemNavigator.pop();
        }
      },
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _measureAfterFrame();
          return false;
        },
        child: SizeChangedLayoutNotifier(
          child: Stack(key: _stackKey, children: [
            // Keyboard and screen readers act on the card only: the real screen behind
            // the scrim cannot take focus or semantic actions (they bypass the touch
            // barrier). The card's button does what tapping the highlight does.
            ExcludeFocus(child: ExcludeSemantics(child: DashboardPage(tourTargets: targets, tabController: tab, tourReplay: widget.replay))),
            if (loaded)
              TourSpotlight(
                hole: hole,
                passThrough: current.interactive,
                card: TourCard(
                  step: step,
                  total: widget.steps.length,
                  data: current,
                  replay: widget.replay,
                  hasData: hasData,
                  loading: _waiting(data),
                  error: failed ? apiError(data.error!) : null,
                  onRetry: failed ? _retry : null,
                  onClose: widget.replay || failed ? _finish : null,
                  onBack: step > 0 ? () => _go(step - 1) : null,
                  onNext: _next,
                ),
              )
            else
              const Positioned.fill(child: ColoredBox(color: Color(0xB80F2E25))),
          ]),
        ),
      ),
    );
  }
}

/// Kapi's message for a step, with progress and navigation.
class TourCard extends StatelessWidget {
  const TourCard({super.key, required this.step, required this.total, required this.data, required this.onNext, this.onBack, this.replay = false,
      this.hasData = false, this.loading = false, this.error, this.onRetry, this.onClose});
  final int step, total;
  final TourStep data;
  final bool replay;
  final VoidCallback onNext;
  final VoidCallback? onBack;

  /// The person has the data this step explains (a plan, closed weeks).
  final bool hasData;

  /// That data is still loading: the message stays neutral and nothing is highlighted yet.
  final bool loading;

  /// The data could not be loaded: said as it is, with a retry.
  final String? error;
  final VoidCallback? onRetry;

  /// Leaves the tour (the replay at any step; the first tour only after an error).
  final VoidCallback? onClose;

  String get message => hasData && data.messageWithData != null ? data.messageWithData! : replay ? data.replayMessage ?? data.message : data.message;

  @override
  Widget build(BuildContext context) {
    // Very large text (from 160 %): the text keeps the size the person chose; Kapi goes above the
    // message, the card and the bubble give it more width and «Atrás» becomes an icon with its label
    // for screen readers, so the message has room and both buttons stay in view.
    final large = MediaQuery.textScalerOf(context).scale(10) >= 16;
    return Material(
      color: Kora.ivory,
      borderRadius: BorderRadius.circular(26),
      elevation: 6,
      shadowColor: const Color(0x330F2E25),
      // The close button sits in the card's corner, over its margin: it keeps a 44 px
      // target without making the card taller (landscape phones, large text).
      child: Stack(children: [
      Padding(
        padding: large ? const EdgeInsets.fromLTRB(12, 14, 12, 10) : const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: EdgeInsets.only(right: onClose != null ? 36 : 0), child: Row(children: [
            Expanded(
              child: Semantics(
                label: 'Paso ${step + 1} de $total',
                child: ExcludeSemantics(
                  child: Text('PASO ${step + 1} DE $total',
                      style: const TextStyle(color: Kora.muted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                ),
              ),
            ),
          ])),
          const SizedBox(height: 6),
          Padding(padding: EdgeInsets.only(right: onClose != null ? 36 : 0), child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: (step + 1) / total, minHeight: 5, color: Kora.forest, backgroundColor: Colors.white),
          )),
          const SizedBox(height: 10),
          // Only the message scrolls when the card is limited (large text, small screen), with a
          // visible scrollbar: the rest of the message is never hidden, nor under the buttons.
          // With very large text Kapi stays outside the scrolling area, always visible: above the message
          // on a narrow card (portrait phone), beside it on a wide one (landscape), so the message keeps
          // its height. With normal text Kapi speaks from beside the bubble, as everywhere in Kora.
          Flexible(
            child: LayoutBuilder(builder: (context, constraints) {
              final beside = large && constraints.maxWidth >= 420;
              final stacked = large && !beside;
              final scroll = _MessageScroll(
                  key: ValueKey(step),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (stacked) ...[
                      Align(alignment: Alignment.centerLeft, child: KoraMascot(mood: data.mood, size: 44)),
                      const SizedBox(height: 6),
                    ],
                    MascotMessage(mood: data.mood, title: data.title, message: message,
                        mascotSize: large ? 0 : 76, bubblePadding: large ? const EdgeInsets.all(12) : const EdgeInsets.fromLTRB(16, 14, 16, 14)),
                    if (loading)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Semantics(
                          label: 'Cargando tus datos',
                          child: const ExcludeSemantics(child: LinearProgressIndicator(key: Key('tour-loading'), minHeight: 3, color: Kora.sage, backgroundColor: Colors.white)),
                        ),
                      ),
                    if (error != null) ...[
                      const SizedBox(height: 10),
                      Text('No se pudo cargar esta parte de Kora. $error', key: const Key('tour-error'), style: TextStyle(color: Colors.red.shade900, fontSize: 14, height: 1.4)),
                      if (onRetry != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(onPressed: onRetry, style: TextButton.styleFrom(foregroundColor: Kora.forest, minimumSize: const Size(0, 44)), child: const Text('Reintentar')),
                        ),
                    ],
                    if (data.showsResultChoices) ...[
                      const SizedBox(height: 10),
                      const ResultChoicesDemo(),
                    ],
                  ]),
                );
              if (!beside) return scroll;
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 4), child: KoraMascot(mood: data.mood, size: 56)),
                const SizedBox(width: 8),
                Expanded(child: scroll),
              ]);
            }),
          ),
          const SizedBox(height: 10),
          // Side by side when they fit; stacked on narrow screens or large text.
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.end,
            overflowSpacing: 4,
            children: [
            if (large)
              IconButton(
                onPressed: onBack,
                tooltip: 'Atrás',
                icon: const Icon(Icons.arrow_back),
                color: Kora.forest,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              )
            else
              TextButton.icon(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Atrás'),
                style: TextButton.styleFrom(foregroundColor: Kora.forest, minimumSize: const Size(0, 44),
                    textStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            FilledButton(
              onPressed: onNext,
              // The app theme makes buttons full width; inside this row they size to their label.
              style: FilledButton.styleFrom(backgroundColor: Kora.forest, foregroundColor: Kora.lime, shape: const StadiumBorder(),
                  minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 20),
                  textStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800, fontSize: 14)),
              child: Text(data.nextLabel ?? 'Siguiente'),
            ),
            ],
          ),
        ]),
      ),
      if (onClose != null)
        Positioned(
          top: 2,
          right: 2,
          child: IconButton(
            key: const Key('tour-close'),
            onPressed: onClose,
            tooltip: 'Cerrar recorrido',
            icon: const Icon(Icons.close, size: 20, color: Kora.forest),
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          ),
        ),
      ]),
    );
  }
}

/// Kapi's message area: scrolls when the card is limited, and then shows its scrollbar.
class _MessageScroll extends StatefulWidget {
  const _MessageScroll({super.key, required this.child});
  final Widget child;

  @override
  State<_MessageScroll> createState() => _MessageScrollState();
}

class _MessageScrollState extends State<_MessageScroll> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _controller,
          // Room for the scrollbar, so it never covers the text.
          padding: const EdgeInsets.only(right: 10),
          child: widget.child,
        ),
      );
}

/// The three result options of the real exercise dialog, as an illustration.
/// Not interactive and not tied to any workout.
class ResultChoicesDemo extends StatelessWidget {
  const ResultChoicesDemo({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Opciones al registrar un ejercicio: Lo completé, Lo hice parcialmente, No lo hice',
    child: IgnorePointer(
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        // Pills whose label can wrap by words (a Chip keeps one line and cut «parcialmente» with large text).
        for (final (label, selected) in const [('Lo completé', true), ('Lo hice parcial\u00ADmente', false), ('No lo hice', false)])
          DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? Kora.lime : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0x1F0F2E25)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(label, style: const TextStyle(fontSize: 12, color: Kora.forest)),
            ),
          ),
      ]),
    ),
  );
}
