import 'package:watad/core/error/result.dart';
import 'package:watad/core/usecase/usecase.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_project_transfer.dart';
import 'package:watad/features/payments/contractor/domain/repositories/contractor_payments_repository.dart';

/// The payments screen of a project (GRA-80): the bank transfers its client
/// sent, newest first. [call] takes the project's id.
class ContractorGetProjectTransfersUseCase
    implements UseCase<List<ContractorProjectTransfer>, String> {
  const ContractorGetProjectTransfersUseCase(this._repository);

  final ContractorPaymentsRepository _repository;

  @override
  Future<Result<List<ContractorProjectTransfer>>> call(String params) =>
      _repository.getProjectTransfers(params);
}
