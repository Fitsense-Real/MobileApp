import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_error.dart';
import '../../authentication/presentation/providers/auth_provider.dart';

enum WithdrawalStatus {
  idle,

  /// Waiting for `POST /users/me/withdraw`.
  inProgress,

  /// The backend registered the withdrawal (the account now has `withdrawnAt`).
  done,

  /// Nothing changed; [StudyWithdrawalState.message] says why.
  failed,
}

class StudyWithdrawalState {
  const StudyWithdrawalState({this.status = WithdrawalStatus.idle, this.message});
  final WithdrawalStatus status;
  final String? message;
}

/// Voluntary withdrawal from the study, with one `POST /users/me/withdraw`
/// through [AuthViewModel.withdrawFromStudy] (the same request as before).
///
/// Withdrawing keeps the account and deletes nothing: the backend stops
/// preparing new plans and records the withdrawal in the consent history. The
/// account returned by the backend replaces the one in memory, so every
/// screen sees `withdrawnAt` at once (no new generation is offered).
class StudyWithdrawalController extends Notifier<StudyWithdrawalState> {
  @override
  StudyWithdrawalState build() => const StudyWithdrawalState();

  Future<void> withdraw() async {
    if (state.status == WithdrawalStatus.inProgress) return; // repeated taps
    final user = ref.read(authViewModelProvider).user;
    if (user == null) {
      state = const StudyWithdrawalState(status: WithdrawalStatus.failed, message: 'Inicia sesión para retirarte del estudio.');
      return;
    }
    if (user.withdrawnAt != null) {
      state = const StudyWithdrawalState(status: WithdrawalStatus.done);
      return;
    }
    state = const StudyWithdrawalState(status: WithdrawalStatus.inProgress);
    try {
      await ref.read(authViewModelProvider.notifier).withdrawFromStudy();
      final withdrawn = ref.read(authViewModelProvider).user?.withdrawnAt != null;
      state = withdrawn
          ? const StudyWithdrawalState(status: WithdrawalStatus.done)
          : const StudyWithdrawalState(
              status: WithdrawalStatus.failed,
              message: 'El servidor respondió, pero tu cuenta no figura como retirada. Vuelve a intentarlo o escribe al equipo del estudio.',
            );
    } catch (e) {
      state = StudyWithdrawalState(status: WithdrawalStatus.failed, message: '${apiError(e)} No se registró tu retirada.');
    }
  }

  void reset() => state = const StudyWithdrawalState();
}

final studyWithdrawalProvider = NotifierProvider<StudyWithdrawalController, StudyWithdrawalState>(StudyWithdrawalController.new);
