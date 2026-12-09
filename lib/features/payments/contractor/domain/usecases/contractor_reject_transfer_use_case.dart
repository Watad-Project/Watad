import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/usecase/usecase.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_reject_transfer_params.dart';
import 'package:watad/features/payments/contractor/domain/repositories/contractor_payments_repository.dart';

/// «رفض» on a bank transfer (GRA-80). The reason is trimmed and must have
/// 1 to 500 characters, as `reject_bank_transfer()` requires; otherwise
/// nothing is sent.
class ContractorRejectTransferUseCase
    implements UseCase<void, ContractorRejectTransferParams> {
  const ContractorRejectTransferUseCase(this._repository);

  final ContractorPaymentsRepository _repository;

  /// The longest reason the server accepts, in characters.
  static const int maxReasonLength = 500;

  @override
  Future<Result<void>> call(ContractorRejectTransferParams params) async {
    final reason = params.reason.trim();
    if (reason.isEmpty) {
      return const Failed(ValidationFailure('validation.reason_required'));
    }
    if (reason.runes.length > maxReasonLength) {
      return const Failed(ValidationFailure('validation.reason_too_long'));
    }
    return _repository.rejectTransfer(params.transferId, reason);
  }
}
