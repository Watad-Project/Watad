import 'package:watad/core/error/result.dart';
import 'package:watad/core/usecase/usecase.dart';
import 'package:watad/features/payments/contractor/domain/repositories/contractor_payments_repository.dart';

/// «تأكيد الاستلام» (GRA-80): the money of a bank transfer arrived. The
/// server marks the transfer confirmed and its payment paid. [call] takes
/// the transfer's id.
class ContractorConfirmTransferUseCase implements UseCase<void, String> {
  const ContractorConfirmTransferUseCase(this._repository);

  final ContractorPaymentsRepository _repository;

  @override
  Future<Result<void>> call(String params) =>
      _repository.confirmTransfer(params);
}
