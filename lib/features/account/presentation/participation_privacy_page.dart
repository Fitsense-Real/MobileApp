import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/router/app_routes.dart';
import '../../../core/config/app_links.dart';
import '../../../core/config/study_config.dart';
import '../../../shared/widgets/kora_ui.dart';
import '../../authentication/domain/entities/user.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../../consents/domain/legal_documents.dart';
import '../../consents/presentation/document_reader_page.dart';
import '../../dashboard/presentation/pages/dashboard_page.dart' show TabHeading;
import 'study_withdrawal_controller.dart';

/// Perfil → «Participación y privacidad»: the person's two independent
/// decisions, side by side and never mixed up.
///
/// * **Retirarme del estudio** (`POST /users/me/withdraw`): the account stays,
///   nothing is deleted, Kora stops preparing new plans.
/// * **Eliminar mi cuenta y mis datos personales**: opens the existing deletion
///   flow ([AppRoutes.deleteAccount]: password, explicit confirmation,
///   `DELETE /users/me`).
///
/// It is also possible to withdraw first and delete the account later.
class ParticipationPrivacyPage extends ConsumerStatefulWidget {
  const ParticipationPrivacyPage({super.key});

  @override
  ConsumerState<ParticipationPrivacyPage> createState() => _ParticipationPrivacyPageState();
}

class _ParticipationPrivacyPageState extends ConsumerState<ParticipationPrivacyPage> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(studyWithdrawalProvider.notifier).reset());
  }

  Future<void> _confirmWithdrawal() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Retirarte del estudio?'),
        content: const SingleChildScrollView(
          child: Text(
            'Dejarás de participar en el estudio: Kora no te preparará planes nuevos ni adaptaciones. '
            'Tu cuenta sigue activa y tus datos no se borran. Puedes seguir usando el plan que ya tienes para tu uso personal; '
            'lo que registres después no cuenta como participación en la investigación.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sí, retirarme')),
        ],
      ),
    );
    if (ok == true) await ref.read(studyWithdrawalProvider.notifier).withdraw();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authViewModelProvider).user;
    final withdrawal = ref.watch(studyWithdrawalProvider);
    final busy = withdrawal.status == WithdrawalStatus.inProgress;
    final documents = ref.watch(publishedDocumentsProvider).asData?.value;
    return KoraPage(
      maxWidth: 620,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Volver',
                icon: const Icon(Icons.arrow_back),
                onPressed: busy ? null : () => context.canPop() ? context.pop() : context.go(AppRoutes.dashboard),
              ),
            ),
            const SizedBox(height: 4),
            // The adaptive title of the tabs: no word is ever split with large text (PR #42).
          Semantics(header: true, child: const TabHeading(title: 'Participación y privacidad')),
            const SizedBox(height: 10),
            const Text(
              'Retirarte del estudio y eliminar tu cuenta son decisiones distintas. Puedes tomar una, la otra o las dos, cuando quieras.',
              style: _body,
            ),
            if (documents?.studyConsent != null || documents?.privacy != null) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                children: [
                  if (documents?.studyConsent case final consent?)
                    TextButton(onPressed: () => DocumentReaderPage.open(context, consent), child: const Text('Leer el consentimiento informado')),
                  if (documents?.privacy case final privacy?)
                    TextButton(onPressed: () => DocumentReaderPage.open(context, privacy), child: const Text('Leer la política de privacidad')),
                ],
              ),
            ],
            const SizedBox(height: 20),
            _withdrawalSection(user, withdrawal),
            // A wide gap and a separator: the destructive action is never next to the other one.
            const SizedBox(height: 28),
            const Divider(),
            const SizedBox(height: 28),
            _deletionSection(user),
          ],
        ),
      ),
    );
  }

  Widget _withdrawalSection(User? user, StudyWithdrawalState withdrawal) {
    final busy = withdrawal.status == WithdrawalStatus.inProgress;
    final withdrawnAt = user?.withdrawnAt;
    final participant = user?.studyParticipant ?? false;
    final status = user == null
        ? 'Inicia sesión para ver tu participación.'
        : !participant
        ? 'No participas en el estudio.'
        : withdrawnAt != null
        ? 'Te retiraste del estudio el ${_date(withdrawnAt)}.'
        : 'Participas en el estudio${user.participantCode == null ? '' : ' · código ${user.participantCode}'}.';
    return KoraCard(
      key: const Key('section-withdrawal'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(Icons.directions_walk, 'Retirarme del estudio'),
          const SizedBox(height: 10),
          Text(
            status,
            key: const Key('study-status'),
            style: const TextStyle(color: Kora.forest, fontWeight: FontWeight.w700, height: 1.4),
          ),
          const SizedBox(height: 10),
          const Text(
            'Puedes dejar de participar en el estudio cuando quieras. No se te asignarán nuevos entrenamientos como parte de la investigación. '
            'La información recogida anteriormente se tratará según el consentimiento informado y la política de privacidad.',
            style: _body,
          ),
          const SizedBox(height: 10),
          // The backend's rules after a withdrawal (Backend #112, 10_RETIRADA_PRIVACIDAD_ELIMINACION_WEB §5).
          _point('Tu cuenta sigue activa y puedes consultar tu historial.'),
          _point('Kora no te preparará planes nuevos ni adaptaciones.'),
          _point('Puedes seguir usando el plan que ya tienes para tu uso personal. Lo que registres después de retirarte no cuenta como participación en la investigación.'),
          _point('Retirarte no borra tus datos. Para eso está «Eliminar mi cuenta y mis datos personales», más abajo.'),
          if (withdrawal.status == WithdrawalStatus.done && withdrawnAt != null) ...[
            const SizedBox(height: 8),
            _notice(
              key: const Key('withdrawal-done'),
              icon: Icons.check_circle_outline,
              text:
                  'El servidor registró tu retirada el ${_date(withdrawnAt)}. Kora ya no te preparará planes nuevos. '
                  'Puedes seguir usando tu plan actual para tu uso personal, fuera de la investigación. '
                  'No se borró ningún dato: si también quieres eliminarlos, puedes hacerlo abajo.',
            ),
          ],
          if (withdrawal.status == WithdrawalStatus.failed && withdrawal.message != null) ...[
            const SizedBox(height: 8),
            _notice(key: const Key('withdrawal-error'), icon: Icons.error_outline, text: withdrawal.message!, error: true),
          ],
          if (participant && withdrawnAt == null) ...[
            const SizedBox(height: 16),
            OutlinedButton(
              key: const Key('withdraw-button'),
              onPressed: busy ? null : _confirmWithdrawal,
              style: OutlinedButton.styleFrom(
                foregroundColor: Kora.forest,
                side: const BorderSide(color: Kora.forest, width: 1.4),
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800, fontSize: 15),
              ),
              child: busy
                  ? Semantics(
                      label: 'Registrando tu retirada',
                      child: const ExcludeSemantics(
                        child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Kora.forest)),
                      ),
                    )
                  : const Text('Retirarme del estudio', textAlign: TextAlign.center),
            ),
          ],
        ],
      ),
    );
  }

  Widget _deletionSection(User? user) {
    final contact = StudyConfig.contact.trim();
    return KoraCard(
      key: const Key('section-deletion'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(Icons.delete_outline, 'Eliminar mi cuenta y mis datos personales', danger: true),
          const SizedBox(height: 10),
          const Text(
            'Elimina tu cuenta y los datos personales asociados que guarda Kora: perfil, planes, entrenamientos e historial. Es irreversible.',
            style: _body,
          ),
          if (user?.withdrawnAt != null) ...[
            const SizedBox(height: 8),
            const Text('Ya te retiraste del estudio: también puedes eliminar tu cuenta.', style: _body),
          ],
          const SizedBox(height: 16),
          if (AppLinks.accountDeletionEnabled)
            OutlinedButton.icon(
              key: const Key('open-deletion'),
              onPressed: () => context.push(AppRoutes.deleteAccount),
              icon: const Icon(Icons.chevron_right),
              iconAlignment: IconAlignment.end,
              label: const Text('Eliminar mi cuenta y mis datos personales'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade800,
                side: BorderSide(color: Colors.red.shade800, width: 1.4),
                minimumSize: const Size.fromHeight(52),
                alignment: Alignment.centerLeft,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800, fontSize: 15),
              ),
            )
          else
            Text(
              contact.isEmpty
                  ? 'En esta versión la eliminación no se puede solicitar desde la app. Escribe al equipo del estudio que te invitó, indicando el correo de tu cuenta.'
                  : 'En esta versión la eliminación no se puede solicitar desde la app. Escribe al equipo del estudio: $contact.',
              key: const Key('deletion-unavailable'),
              style: _body,
            ),
        ],
      ),
    );
  }

  Widget _sectionHeader(IconData icon, String text, {bool danger = false}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(icon, color: danger ? Colors.red.shade800 : Kora.forest, size: 22),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Semantics(header: true, child: Text(text, style: _subtitle)),
      ),
    ],
  );

  Widget _point(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExcludeSemantics(
          child: Text(
            '•  ',
            style: TextStyle(color: Kora.forest, fontWeight: FontWeight.w900),
          ),
        ),
        Expanded(child: Text(text, style: _body)),
      ],
    ),
  );

  Widget _notice({required Key key, required IconData icon, required String text, bool error = false}) => Semantics(
        key: key,
        liveRegion: true,
        container: true,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: error ? Colors.red.shade50 : Kora.ivory,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: error ? Colors.red.shade200 : const Color(0x1F0F2E25)),
          ),
          child: Builder(builder: (context) {
            final iconWidget = ExcludeSemantics(child: Icon(icon, size: 20, color: error ? Colors.red.shade800 : Kora.forest));
            final message = Text(text, style: TextStyle(color: error ? Colors.red.shade900 : Kora.forest, height: 1.45));
            // With very large text the icon goes above, so the message keeps the whole width.
            if (MediaQuery.textScalerOf(context).scale(10) >= 16) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [iconWidget, const SizedBox(height: 6), message]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [iconWidget, const SizedBox(width: 10), Expanded(child: message)]);
          }),
        ),
      );

  static String _date(DateTime value) {
    final local = value.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  static const _subtitle = TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Kora.forest);
  static const _body = TextStyle(color: Kora.muted, height: 1.45);
}
