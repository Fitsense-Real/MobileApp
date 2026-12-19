import 'package:material_ui/material_ui.dart';

/// The confirmation before withdrawing from the study, the same wherever it is
/// offered («Participación y privacidad», the D6 re-consent screen). True only
/// when the person confirms; withdrawing never deletes the account.
Future<bool> confirmStudyWithdrawal(BuildContext context) async {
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
  return ok == true;
}
