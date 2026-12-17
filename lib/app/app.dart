import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/network/auth_interceptor.dart';
import '../features/authentication/presentation/providers/auth_provider.dart';
import '../features/pain/presentation/pain_confirmation_sheet.dart';
import '../features/push/presentation/push_controller.dart';
import '../features/reminders/data/reminder_scheduler.dart';
import '../features/reminders/presentation/reminders_controller.dart';

import '../shared/theme/app_theme.dart';
import 'router/app_router.dart';
import 'session_expiry.dart';
import '../core/api/api_config.dart';
import '../core/config/kora_environment.dart';

class FitSenseApp extends ConsumerStatefulWidget {
  const FitSenseApp({
    super.key,
  });

  @override
  ConsumerState<FitSenseApp> createState() =>
      _FitSenseAppState();
}

class _FitSenseAppState
    extends ConsumerState<FitSenseApp> {

  ThemeMode _themeMode =
      ThemeMode.light;

  // ============================================================
  // CAMBIAR TEMA
  // ============================================================

  @override
  void initState() {
    super.initState();
    // Any request rejected with 401 (expired JWT) ends the session here.
    AuthInterceptor.onSessionExpired = () => handleSessionExpired(
      auth: ref.read(authViewModelProvider.notifier),
      router: AppRouter.router,
    );
    // Push notifications (Firebase kora-fitpe): the device is registered for
    // the signed-in user and a tapped notification opens its screen.
    pushRouter = AppRouter.router.go;
    // Only a confirmed session (JWT stored): after login or a restored session,
    // not the account just created by register (no JWT yet).
    ref.listenManual(authViewModelProvider.select(pushSessionUserId),
        (_, userId) => ref.read(pushControllerProvider).onUser(userId), fireImmediately: true);
    // Back from the permission dialog, the phone settings or without network:
    // register what is still missing.
    _lifecycle = AppLifecycleListener(onResume: () => ref.read(pushControllerProvider).onResumed());
    // M-32: learn at once whether a reminder opened the app.
    final reminders = ref.read(reminderSchedulerProvider);
    if (reminders is LocalNotificationScheduler) reminders.warmUp();
    // The push permission explanation is shown at the end of the profile
    // setup, before the first plan (OnboardingPage), not on Inicio.
  }

  AppLifecycleListener? _lifecycle;

  @override
  void dispose() {
    AuthInterceptor.onSessionExpired = null;
    pushRouter = null;
    _lifecycle?.dispose();
    super.dispose();
  }

  void _setThemeMode(
      ThemeMode mode) {

    setState(() {
      _themeMode = mode;
    });
  }

  @override
  Widget build(
      BuildContext context) {

    return MaterialApp.router(

      debugShowCheckedModeBanner:
      false,

      title: 'Kora',
      scaffoldMessengerKey: rootMessengerKey,
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,

      // ==========================================================
      // TEMA CLARO
      // ==========================================================

      theme: AppTheme.light,

      // ==========================================================
      // TEMA OSCURO
      // ==========================================================

      darkTheme: AppTheme.dark,

      // ==========================================================
      // DEFAULT = OSCURO
      // ==========================================================

      themeMode: _themeMode,

      routerConfig:
      AppRouter.router,

      builder: (
          context,
          child,
          ) {

        return FitSenseThemeScope(
          themeMode: _themeMode,

          onThemeChanged:
          _setThemeMode,

          // O20: back from the background, the plan and the pain exclusions
          // are read again on every screen.
          child: PainSafetyResumeRefresher(
            child: StagingRibbon(child: child ?? const SizedBox.shrink()),
          ),
        );
      },
    );
  }
}

// ============================================================
// SCOPE GLOBAL DEL TEMA
// ============================================================
//
// Permite que cualquier pantalla pueda cambiar:
//
// ThemeMode.dark
//
// o:
//
// ThemeMode.light
//
// desde el menú de configuración.
//

class FitSenseThemeScope
    extends InheritedWidget {

  final ThemeMode themeMode;

  final ValueChanged<ThemeMode>
  onThemeChanged;

  const FitSenseThemeScope({
    super.key,

    required this.themeMode,

    required this.onThemeChanged,

    required super.child,
  });

  static FitSenseThemeScope
  of(BuildContext context) {

    final scope = context.dependOnInheritedWidgetOfExactType<
        FitSenseThemeScope>();

    assert(
    scope != null,
    'FitSenseThemeScope no encontrado en el árbol.',
    );

    return scope!;
  }

  @override
  bool updateShouldNotify(
      FitSenseThemeScope oldWidget) {

    return oldWidget.themeMode !=
        themeMode;
  }
}

/// The staging build (`KORA_ENV=develop`) wears a «PRUEBAS» ribbon on every
/// screen, so a tester never mistakes it for Kora with real data. Other
/// environments show the app unchanged.
class StagingRibbon extends StatelessWidget {
  const StagingRibbon({super.key, required this.child, this.environment});
  final Widget child;

  /// Defaults to the environment of this build.
  final KoraEnvironment? environment;

  @override
  Widget build(BuildContext context) {
    if ((environment ?? ApiConfig.current.environment) != KoraEnvironment.develop) return child;
    return Banner(
      message: 'PRUEBAS',
      location: BannerLocation.topStart,
      color: const Color(0xFFB3261E),
      child: child,
    );
  }
}

