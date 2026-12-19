import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/api/api_error.dart';
import '../../../core/config/study_config.dart';
import '../../../shared/widgets/kora_ui.dart';
import '../../account/presentation/study_withdrawal_controller.dart';
import '../../account/presentation/withdrawal_dialog.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../data/consents_repository.dart';
import '../domain/legal_documents.dart';
import 'document_acceptance.dart';
import 'document_reader_page.dart';

/// «Ahora no» on the D6 screen: not asked again until the app starts again.
/// Kept in memory only, so the question comes back on the next start.
class ReconsentPostponed extends Notifier<bool> {
  @override
  bool build() => false;
  void postpone() => state = true;
}

final reconsentPostponedProvider = NotifierProvider<ReconsentPostponed, bool>(ReconsentPostponed.new);

/// Whether the app should show [StudyReconsentPage] now: the build has the
/// feature on, the backend computes `PENDING` (never inferred here) and the
/// person did not choose «Ahora no» in this session. The backend already
/// answers `NOT_APPLICABLE` for withdrawn accounts and accounts without a valid
/// earlier consent; [withdrawn] is checked too, so a withdrawn person is never
/// asked even with a stale answer.
bool shouldAskReconsent(ConsentStatus status, {required bool withdrawn, required bool postponed}) =>
    StudyConfig.reconsentEnabled && !withdrawn && !postponed && (status.studyReconsent?.isPending ?? false);

/// D6 (docs/estudio/D6_RECONSENTIMIENTO.md §5.3): a new version of the
/// informed consent of the study, on its own screen. Never next to the terms or
/// the privacy policy, never pre-checked, and never a way to rejoin: accepting
/// only keeps an active participation going (`POST /users/me/consents`, which
/// the backend accepts only with `PENDING` and answers idempotently).
///
/// Alternatives always at hand: withdraw from the study (the existing flow,
/// which keeps the account), «Ahora no», «Participación y privacidad»
/// (withdrawal and account deletion) and «Cerrar sesión».
class StudyReconsentPage extends ConsumerStatefulWidget {
  const StudyReconsentPage({super.key, this.today});

  /// Tests only: the date used to tell whether the grace period is over.
  final DateTime? today;

  @override
  ConsumerState<StudyReconsentPage> createState() => _StudyReconsentPageState();
}

class _StudyReconsentPageState extends ConsumerState<StudyReconsentPage> {
  bool checked = false;

  /// The document was shown: only then can it be accepted.
  bool read = false;
  bool saving = false;

  /// The backend said this account cannot accept (`REINCORPORACION_NO_PERMITIDA`).
  bool refused = false;
  String? error;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(studyWithdrawalProvider.notifier).reset());
  }

  static String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String get _contact => StudyConfig.contact.trim().isEmpty ? 'al equipo del estudio que te invitó' : 'al equipo del estudio (${StudyConfig.contact.trim()})';

  Future<void> _accept(String version) async {
    if (saving) return; // repeated taps: one request
    setState(() { saving = true; error = null; });
    try {
      await ref.read(consentsRepositoryProvider).accept(ConsentType.studyParticipation, version);
      ref.invalidate(consentStatusProvider);
      if (mounted) context.go(AppRoutes.accountSetup);
    } catch (e) {
      if (!mounted) return;
      switch (apiErrorCode(e)) {
        case 'RECONSENTIMIENTO_NO_REQUERIDO':
          // Nothing is pending any more (accepted elsewhere, or the version changed): carry on.
          ref.invalidate(consentStatusProvider);
          context.go(AppRoutes.accountSetup);
          return;
        case 'VERSION_NO_VIGENTE':
          ref.invalidate(consentStatusProvider);
          ref.invalidate(publishedDocumentsProvider);
          setState(() {
            checked = false;
            read = false;
            error = 'Se publicó otra versión del consentimiento mientras la leías. Lee la versión vigente antes de aceptarla.';
          });
        case 'REINCORPORACION_NO_PERMITIDA':
          ref.invalidate(consentStatusProvider);
          setState(() {
            refused = true;
            checked = false;
            error = 'Tu participación no se puede reanudar desde la app. Si crees que es un error, escribe $_contact.';
          });
        default:
          setState(() => error = apiError(e));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _withdraw() async {
    if (!await confirmStudyWithdrawal(context)) return;
    await ref.read(studyWithdrawalProvider.notifier).withdraw();
    if (!mounted) return;
    final result = ref.read(studyWithdrawalProvider);
    if (result.status == WithdrawalStatus.done) {
      ref.invalidate(consentStatusProvider);
      context.go(AppRoutes.accountSetup);
    } else if (result.message != null) {
      setState(() => error = result.message);
    }
  }

  void _later() {
    ref.read(reconsentPostponedProvider.notifier).postpone();
    context.go(AppRoutes.accountSetup);
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(consentStatusProvider);
    final published = ref.watch(publishedDocumentsProvider).asData?.value ?? const PublishedDocuments();
    final withdrawing = ref.watch(studyWithdrawalProvider).status == WithdrawalStatus.inProgress;
    final busy = saving || withdrawing;
    return KoraPage(
      maxWidth: 560,
      child: status.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(padding: const EdgeInsets.all(24), children: [
          Text(apiError(e), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          KoraButton(label: 'Reintentar', onPressed: () => ref.invalidate(consentStatusProvider)),
          const SizedBox(height: 16),
          _exits(busy),
        ]),
        data: (data) {
          final reconsent = data.studyReconsent;
          final withdrawn = ref.watch(authViewModelProvider).user?.withdrawnAt != null;
          if (reconsent == null || !reconsent.isPending || withdrawn) {
            // Nothing to accept (already accepted, withdrawn, or not applicable).
            return ListView(padding: const EdgeInsets.all(24), children: [
              const Text('No tienes nada pendiente', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Kora.forest)),
              const SizedBox(height: 12),
              const Text('No hay ninguna versión nueva del consentimiento informado que debas aceptar.', style: TextStyle(color: Kora.muted, height: 1.45)),
              if (error != null) ...[const SizedBox(height: 12), Text(error!, key: const Key('reconsent-error'), style: TextStyle(color: Colors.red.shade800))],
              const SizedBox(height: 20),
              KoraButton(label: 'Continuar', onPressed: () => context.go(AppRoutes.accountSetup)),
              const SizedBox(height: 16),
              _exits(busy),
            ]);
          }
          final version = reconsent.currentVersion!;
          final found = published.find(ConsentType.studyParticipation, version);
          final doc = found != null && found.readable ? found : null;
          final today = widget.today ?? DateTime.now();
          final expired = reconsent.expiredOn(today);
          final deadline = reconsent.deadline;
          return ListView(padding: const EdgeInsets.all(24), children: [
            Semantics(
              header: true,
              child: const Text('Nueva versión del consentimiento informado', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Kora.forest)),
            ),
            const SizedBox(height: 10),
            Text(
              'El equipo del estudio publicó la versión $version del consentimiento informado'
              '${reconsent.acceptedVersion == null ? '' : ' (tú aceptaste la versión ${reconsent.acceptedVersion})'}. '
              'Para seguir participando, léela y, si estás de acuerdo, acéptala. Es tu decisión: también puedes retirarte del estudio.',
              style: const TextStyle(color: Kora.muted, height: 1.45),
            ),
            if (deadline != null) ...[
              const SizedBox(height: 10),
              Text(
                expired
                    ? 'El plazo para aceptarla terminó el ${_date(deadline)}. Mientras no la aceptes, Kora no prepara rutinas nuevas; puedes seguir consultando tu cuenta.'
                    : 'Puedes aceptarla hasta el ${_date(deadline)}.',
                key: const Key('reconsent-deadline'),
                style: const TextStyle(color: Kora.forest, fontWeight: FontWeight.w700, height: 1.45),
              ),
            ],
            const SizedBox(height: 16),
            DocumentAcceptance(
              type: ConsentType.studyParticipation,
              before: 'Acepto seguir participando en el estudio con la versión $version del ',
              after: '.',
              value: checked,
              checkboxKey: const Key('accept-reconsent'),
              onChanged: doc == null || !read || busy || refused ? null : (v) => setState(() => checked = v),
              onOpen: doc == null || busy ? null : () async {
                final shown = await DocumentReaderPage.open(context, doc);
                if (!mounted || shown == null) return;
                setState(() {
                  read = shown;
                  if (!shown) checked = false;
                });
              },
              note: doc == null
                  ? 'Este documento no está publicado para leerlo en la app, así que no se puede aceptar. Escribe $_contact.'
                  : !read
                      ? 'Abre el consentimiento informado para poder aceptarlo.'
                      : null,
              noteIsError: doc == null,
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, key: const Key('reconsent-error'), style: TextStyle(color: Colors.red.shade800)),
            ],
            const SizedBox(height: 16),
            KoraButton(
              key: const Key('reconsent-accept'),
              label: 'Aceptar y continuar',
              busy: saving,
              onPressed: checked && read && !busy && !refused ? () => _accept(version) : null,
            ),
            const SizedBox(height: 20),
            const Text(
              'Si no quieres aceptarla, puedes retirarte del estudio: tu cuenta y tus datos se conservan. '
              'Eliminar la cuenta es una decisión distinta, en «Participación y privacidad».',
              style: TextStyle(color: Kora.muted, height: 1.45),
            ),
            TextButton(
              key: const Key('reconsent-withdraw'),
              onPressed: busy ? null : _withdraw,
              child: const Text('Retirarme del estudio'),
            ),
            TextButton(
              key: const Key('reconsent-later'),
              onPressed: busy ? null : _later,
              child: const Text('Ahora no'),
            ),
            const SizedBox(height: 8),
            _exits(busy),
          ]);
        },
      ),
    );
  }

  Widget _exits(bool busy) => Column(
        key: const Key('reconsent-exits'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextButton(
            key: const Key('reconsent-participation-privacy'),
            onPressed: busy ? null : () => context.push(AppRoutes.participationPrivacy),
            child: const Text('Participación y privacidad'),
          ),
          TextButton(
            key: const Key('reconsent-sign-out'),
            onPressed: busy
                ? null
                : () async {
                    await ref.read(authViewModelProvider.notifier).logout();
                    if (mounted) context.go(AppRoutes.login);
                  },
            child: const Text('Cerrar sesión'),
          ),
        ],
      );
}
