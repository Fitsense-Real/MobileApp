import 'package:flutter/widgets.dart';
import '../../../../shared/widgets/mascot/kora_mascot.dart';
import '../../../dashboard/presentation/dashboard_tour_targets.dart';

/// The real data a step explains: the current plan or the weekly metrics.
enum TourData { none, plan, metrics }

/// One step of the welcome tour over the real dashboard.
class TourStep {
  const TourStep({
    required this.tab,
    required this.mood,
    required this.title,
    required this.message,
    this.target,
    this.goesToTab,
    this.nextLabel,
    this.showsResultChoices = false,
    this.replayMessage,
    this.data = TourData.none,
    this.messageWithData,
  });

  /// Dashboard tab shown during the step.
  final int tab;

  /// Element highlighted; null for a message without highlight.
  final GlobalKey Function(DashboardTourTargets)? target;

  /// Navigation step: tapping the highlighted tab (or "Siguiente") opens it.
  final int? goesToTab;

  final MascotMood mood;
  final String title;
  final String message;

  /// Text for the replay from Perfil, when the first plan already exists and
  /// [message] would describe a false state; null when [message] fits both.
  final String? replayMessage;
  final String? nextLabel;

  /// Small demonstration of the three real result options; no workout is
  /// created or shown.
  final bool showsResultChoices;

  /// The real data behind the highlighted element. The highlight waits until it
  /// is loaded; a pending answer is never taken for «no data».
  final TourData data;

  /// Text when the person already has that data (a plan, closed weeks): it
  /// explains what the screen really shows. [message] (or [replayMessage])
  /// explains the real empty state.
  final String? messageWithData;

  bool get interactive => goesToTab != null;
}

/// Long words carry soft hyphens (\u00AD) at a syllable: invisible, they only show as «-» when
/// the word does not fit the line with very large text on a small phone (instead of a broken word).
///
/// Ordered so a new user learns: plan → workouts → honest recording →
/// progress → reminders, and where to see this again. Texts describe only
/// features that exist; Kapi never says the plan is ready. Steps over real
/// data explain what the person really has ([TourStep.messageWithData]).
const welcomeTourSteps = <TourStep>[
  TourStep(
    tab: 0,
    mood: MascotMood.welcome,
    title: '¡Hola! Soy Kapi',
    message: '¡Qué alegría tenerte aquí! Te acompaño a conocer lo esencial de Kora en unos pocos pasos. ¡Vamos a tu ritmo!',
    replayMessage: 'Te muestro de nuevo lo esencial de Kora. Son solo unos pasos.',
    nextLabel: 'Empezar',
  ),
  TourStep(
    tab: 0,
    target: _planCard,
    mood: MascotMood.explain,
    title: 'Tu plan de la semana',
    message: 'Aquí verás tu plan semanal y los días que te quedan. ¡Cada semana es una nueva oportu\u00ADnidad!',
    replayMessage: 'Aquí verás tu plan semanal y los días que te quedan.',
    data: TourData.plan,
    messageWithData: 'Esta es tu rutina de la semana: sus entrena\u00ADmientos y los días que te quedan. ¡Cada semana es una nueva oportu\u00ADnidad!',
  ),
  TourStep(
    tab: 0,
    target: _navRoutines,
    goesToTab: 1,
    mood: MascotMood.explain,
    title: 'Tus entrena\u00ADmientos',
    message: 'Toca «Rutinas» para ver dónde estarán tus entrena\u00ADmientos.',
    nextLabel: 'Ir a Rutinas',
  ),
  TourStep(
    tab: 1,
    target: _routines,
    mood: MascotMood.explain,
    title: 'Rutinas',
    message: 'Aquí verás tus entrena\u00ADmientos con su día y su duración. Al abrir uno puedes empezarlo en vivo, con cronó\u00ADmetro y descansos, o regis\u00ADtrarlo si ya lo hiciste.',
    data: TourData.plan,
    messageWithData: 'Cada entrena\u00ADmiento muestra su día y su duración. Al abrirlo puedes empezarlo en vivo, con cronó\u00ADmetro y descansos, o regis\u00ADtrarlo si ya lo hiciste.',
  ),
  TourStep(
    tab: 1,
    mood: MascotMood.motivate,
    title: 'Registra lo que realmente hiciste',
    message: 'En cada ejercicio eliges una de estas opciones. Con tus registros, Kora podrá ajustar tu plan cuando corres\u00ADponda.',
    showsResultChoices: true,
  ),
  TourStep(
    tab: 1,
    target: _navProgress,
    goesToTab: 2,
    mood: MascotMood.explain,
    title: 'Tu progreso',
    message: 'Toca «Progreso».',
    nextLabel: 'Ir a Progreso',
  ),
  TourStep(
    tab: 2,
    target: _progress,
    mood: MascotMood.explain,
    title: 'Semana a semana',
    message: 'Aquí verás qué parte de tu plan cumpliste cada semana y los ajustes que haga Kora.',
    data: TourData.metrics,
    messageWithData: 'Este porcen\u00ADtaje es la parte de tu plan que cumpliste esa semana. Más abajo ves cómo vas semana a semana y los ajustes que hizo Kora.',
  ),
  TourStep(
    tab: 2,
    target: _navProfile,
    goesToTab: 3,
    mood: MascotMood.explain,
    title: 'Tu perfil',
    message: 'Toca «Perfil».',
    nextLabel: 'Ir a Perfil',
  ),
  TourStep(
    tab: 3,
    target: _reminders,
    mood: MascotMood.explain,
    title: 'Recorda\u00ADtorios',
    message: 'Activa avisos para los días que tienes entrena\u00ADmiento.',
  ),
  TourStep(
    tab: 3,
    target: _tourReplay,
    mood: MascotMood.motivate,
    title: '¡Ya conoces Kora!',
    message: 'Cuando quieras, desde aquí puedes volver a ver este recorrido.',
    nextLabel: 'Terminar',
  ),
];

GlobalKey _planCard(DashboardTourTargets t) => t.planCard;
GlobalKey _navRoutines(DashboardTourTargets t) => t.navRoutines;
GlobalKey _routines(DashboardTourTargets t) => t.routines;
GlobalKey _navProgress(DashboardTourTargets t) => t.navProgress;
GlobalKey _progress(DashboardTourTargets t) => t.progress;
GlobalKey _navProfile(DashboardTourTargets t) => t.navProfile;
GlobalKey _reminders(DashboardTourTargets t) => t.reminders;
GlobalKey _tourReplay(DashboardTourTargets t) => t.tourReplay;
