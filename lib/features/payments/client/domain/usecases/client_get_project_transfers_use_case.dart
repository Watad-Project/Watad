import 'package:watad/core/error/result.dart';
import 'package:watad/core/usecase/usecase.dart';
import 'package:watad/features/payments/client/domain/entities/client_sent_transfer.dart';
import 'package:watad/features/payments/client/domain/repositories/client_payments_repository.dart';

/// The payments screen of one of the client's projects (GRA-80): the bank
/// transfers they sent, newest first. [call] takes the project's id.
class ClientGetProjectTransfersUseCase
    implements UseCase<List<ClientSentTransfer>, String> {
  const ClientGetProjectTransfersUseCase(this._repository);

  final ClientPaymentsRepository _repository;

  @override
  Future<Result<List<ClientSentTransfer>>> call(String params) =>
      _repository.getProjectTransfers(params);
}
