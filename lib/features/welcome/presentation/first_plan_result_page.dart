import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/router/app_routes.dart';
import '../../../core/config/study_config.dart';
import '../../../core/api/api_error.dart';
import '../../../core/api/json.dart';
import '../../../shared/widgets/kora_ui.dart';
import '../../../shared/widgets/mascot/kora_mascot.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../../dashboard/presentation/pages/dashboard_page.dart' show displayDate;
import '../../plans/data/plan_repository.dart';
import '../../plans/domain/plan_eligibility.dart';
import '../domain/generation_operation.dart';
import 'first_plan_generation_controller.dart';
import 'kapi_precache.dart';

/// After the tour: shows the real state of the first-plan generation.
/// Never shows percentages or promised times, and always offers a way out.
class FirstPlanResultPage extends ConsumerStatefulWidget {
  const FirstPlanResultPage({super.key});
  @override
  ConsumerState<FirstPlanResultPage> createState() => _FirstPlanResultPageState();
}

class _FirstPlanResultPageState extends ConsumerState<FirstPlanResultPage> {
  Json? plan;
  String? planError;
  bool loadingPlan = false;

  /// Whether this is the user's first plan, from the backend's plan history
  /// (`GET /users/me/plans`). Null while unknown or if the history cannot be
  /// read: then the neutral wording is used, never «primera».
  bool? firstPlan;

  @override
  void initState() {
    super.initState();
    precacheKapi();
    Future.microtask(() => ref.read(firstPlanGenerationProvider.notifier).start());
    Future.microtask(_resolveFirstPlan);
  }

  /// First plan = the history has no plan of another week. A new version of
  /// the same week (e.g. regenerated) does not make it a returning user.
  Future<void> _resolveFirstPlan() async {
    try {
      final history = await ref.read(planRepositoryProvider).history();
      if (!mounted) return;
      final week = plan?['weekStartDate'];
      setState(() => firstPlan = history.every((p) => week != null && '${p['weekStartDate']}' == '$week'));
    } catch (_) {
      if (mounted) setState(() => firstPlan = null);
    }
  }

  Future<void> _loadPlan(int planId) async {
    if (loadingPlan || plan != null) return;
    setState(() { loadingPlan = true; planError = null; });
    try {
      final loaded = await ref.read(planRepositoryProvider).byId(planId);
      if (!mounted) return;
      ref.read(generatedPlanProvider.notifier).setPlan(loaded);
      ref.invalidate(currentPlanProvider);
      setState(() => plan = loaded);
      // Now the new plan's week is known: plans of other weeks mean it is not the first.
      await _resolveFirstPlan();
    } catch (e) {
      if (mounted) setState(() => planError = apiError(e));
    } finally {
      if (mounted) setState(() => loadingPlan = false);
    }
  }

  Future<void> _openPlan() async {
    await ref.read(firstPlanGenerationProvider.notifier).consume();
    if (mounted) context.go(AppRoutes.dashboard);
  }

  bool _checkingParticipation = false;

  /// The backend refused or closed the generation because the account is no
  /// longer an active participant (e.g. withdrew while the plan was being
  /// prepared: Backend PR #96 does not publish it). Read the account again and,
  /// if it is not eligible, show its real state (withdrawn / not a participant)
  /// instead of «Algo salió mal». Never asks for another generation.
  Future<void> _checkParticipation() async {
    if (_checkingParticipation) return;
    _checkingParticipation = true;
    try {
      await ref.read(authViewModelProvider.notifier).loadCurrentUser();
    } catch (_) {}
    if (!mounted) return;
    if (planIneligibility(ref.read(authViewModelProvider).user) != null) {
      await ref.read(firstPlanGenerationProvider.notifier).consume();
      if (mounted) context.go(AppRoutes.accountSetup);
    }
  }

  /// HTTP 409: the plan changed or a generation is already running. Nothing
  /// obsolete is shown and nothing is retried automatically: the account setup
  /// reads the current plan (and resumes the existing operation if there is none).
  Future<void> _consultCurrentPlan() async {
    await ref.read(firstPlanGenerationProvider.notifier).consume();
    ref.invalidate(currentPlanProvider);
    if (mounted) context.go(AppRoutes.accountSetup);
  }

  Future<void> _logout() async {
    await ref.read(authViewModelProvider.notifier).logout();
    if (mounted) context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(firstPlanGenerationProvider);
    final operation = state.operation;
    if (operation?.status == GenerationStatus.completed && operation?.planId != null && plan == null && planError == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadPlan(operation!.planId!));
    }
    final closed = state.participationEnded || (operation?.status == GenerationStatus.failed && !operation!.retryable);
    if (closed && !_checkingParticipation) WidgetsBinding.instance.addPostFrameCallback((_) => _checkParticipation());
    final view = _view(state);
    return PopScope(
      canPop: false,
      // Back leaves the app instead of doing nothing: the generation keeps
      // running on the server and this screen comes back on the next start.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) SystemNavigator.pop();
      },
      child: KoraPage(
        maxWidth: 560,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: KoraMascot(mood: view.mood, size: 168)),
              const SizedBox(height: 20),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(view.title, textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Kora.forest, letterSpacing: -.6)),
              ),
              const SizedBox(height: 10),
              Text(view.message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.5, color: Kora.muted)),
              if (view.waiting) ...[
                const SizedBox(height: 24),
                // Indeterminate on purpose: the backend gives no progress, so none is invented.
                const Center(child: SizedBox(width: 160, child: LinearProgressIndicator(color: Kora.forest, backgroundColor: Colors.white))),
              ],
              const SizedBox(height: 28),
              ...view.actions,
            ]),
          ),
        ),
      ),
    );
  }

  _ResultView _view(FirstPlanGenerationState state) {
    final operation = state.operation;
    if (state.reconsentPending) {
      // D6: an approved grace period ended without accepting the new version.
      // The participation is not over; accepting it restores the plans.
      return _ResultView(
        mood: MascotMood.error,
        title: 'Falta aceptar la versión nueva del consentimiento',
        message: '${state.error!}\n\nEl equipo del estudio publicó una versión nueva del consentimiento informado y el plazo para aceptarla terminó.'
            '${StudyConfig.reconsentEnabled ? ' Puedes leerla y decidir ahora.' : ' Escribe al equipo del estudio para saber cómo aceptarla.'}',
        actions: [
          if (StudyConfig.reconsentEnabled)
            KoraButton(label: 'Revisar el consentimiento', onPressed: () => context.go(AppRoutes.studyReconsent))
          else
            KoraButton(label: 'Continuar', onPressed: () => context.go(AppRoutes.accountSetup)),
          TextButton(onPressed: _logout, child: const Text('Cerrar sesión')),
        ],
      );
    }
    if (state.participationEnded) {
      return _ResultView(
        mood: MascotMood.error,
        title: 'Tu participación no está activa',
        message: state.error!,
        actions: [
          KoraButton(label: 'Continuar', onPressed: () => context.go(AppRoutes.accountSetup)),
          TextButton(onPressed: _logout, child: const Text('Cerrar sesión')),
        ],
      );
    }
    if (state.planConflict) {
      return _ResultView(
        mood: MascotMood.error,
        title: 'Tu plan cambió',
        message: '${state.error!}\n\nNo se muestra ninguna rutina anterior: consulta tu plan actual.',
        actions: [
          KoraButton(label: 'Consultar mi plan actual', onPressed: _consultCurrentPlan),
          TextButton(onPressed: _logout, child: const Text('Cerrar sesión')),
        ],
      );
    }
    if (state.error != null) {
      return _ResultView(
        mood: MascotMood.error,
        title: 'No pudimos pedir tu rutina',
        message: state.error!,
        actions: [
          KoraButton(label: 'Intentar de nuevo', onPressed: () => ref.read(firstPlanGenerationProvider.notifier).retry()),
          TextButton(onPressed: _logout, child: const Text('Cerrar sesión')),
        ],
      );
    }
    switch (operation?.status) {
      case GenerationStatus.completed:
        final summary = plan == null ? null : _summary(plan!);
        return _ResultView(
          mood: MascotMood.success,
          title: firstPlan == true ? '¡Tu primera rutina está lista!' : '¡Tu rutina está lista!',
          message: planError ?? summary ?? 'Estamos abriendo tu plan…',
          waiting: plan == null && planError == null,
          actions: [
            if (plan != null) KoraButton(label: 'Ver mi plan', onPressed: _openPlan),
            if (planError != null) KoraButton(label: 'Reintentar', onPressed: () => _loadPlan(operation!.planId!)),
          ],
        );
      case GenerationStatus.noFactible:
        return _ResultView(
          mood: MascotMood.error,
          title: 'No encontramos una rutina compatible',
          message: '${operation!.message ?? 'Con tus condiciones actuales no fue posible preparar una semana válida.'}\n\n'
              'Kora no relaja tus restricciones para conseguir una rutina. Si crees que tu perfil necesita cambios, contacta al equipo del estudio.',
          actions: [
            KoraButton(label: 'Contactar al equipo', onPressed: _contact),
            TextButton(onPressed: _logout, child: const Text('Cerrar sesión')),
          ],
        );
      case GenerationStatus.failed:
        return _ResultView(
          mood: MascotMood.error,
          title: 'Algo salió mal',
          message: operation!.message ?? 'No pudimos preparar tu rutina.',
          actions: [
            if (operation.retryable)
              KoraButton(label: 'Intentar de nuevo', onPressed: () => ref.read(firstPlanGenerationProvider.notifier).retry())
            else
              KoraButton(label: 'Contactar al equipo', onPressed: _contact),
            TextButton(onPressed: _logout, child: const Text('Cerrar sesión')),
          ],
        );
      default:
        final problem = switch (state.problem) {
          CheckProblem.connection => 'No hay conexión para consultar el estado. Tu rutina se sigue preparando en el servidor; lo intentaremos de nuevo.',
          CheckProblem.server => 'El servidor no responde por ahora. Tu rutina no se pierde; lo intentaremos de nuevo.',
          CheckProblem.none => null,
        };
        return _ResultView(
          mood: problem == null ? MascotMood.waiting : MascotMood.error,
          title: problem == null ? '¡Ya conoces Kora!' : 'Seguimos intentando',
          message: problem ??
              'Estamos terminando de preparar ${firstPlan == true ? 'tu primera rutina' : 'tu rutina'}. Puede tardar unos minutos; si cierras la app, la seguiremos preparando.',
          waiting: true,
          actions: [
            if (problem != null)
              OutlinedButton(onPressed: () => ref.read(firstPlanGenerationProvider.notifier).refresh(), child: const Text('Consultar ahora')),
          ],
        );
    }
  }

  String _summary(Json plan) {
    final workouts = jsonRows(plan['workouts']).length;
    return 'Semana del ${displayDate(plan['weekStartDate'])} · $workouts ${workouts == 1 ? 'entrenamiento' : 'entrenamientos'}.';
  }

  void _contact() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Equipo del estudio'),
      content: const Text('Escríbele al equipo del estudio FitSense indicando tu correo. Revisarán tu perfil contigo.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Entendido'))],
    ),
  );
}

class _ResultView {
  const _ResultView({required this.mood, required this.title, required this.message, this.actions = const [], this.waiting = false});
  final MascotMood mood;
  final String title;
  final String message;
  final List<Widget> actions;
  final bool waiting;
}
