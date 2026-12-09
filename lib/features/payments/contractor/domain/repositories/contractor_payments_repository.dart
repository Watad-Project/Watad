import 'package:watad/core/error/result.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_bank_details.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_project_transfer.dart';

abstract interface class ContractorPaymentsRepository {
  /// The bank account the signed-in contractor is paid on; null until they
  /// add it.
  Future<Result<ContractorBankDetails?>> getMyBankDetails();

  /// Saves the contractor's bank account for the first time.
  Future<Result<void>> addBankDetails(ContractorBankDetails details);

  /// Changes the contractor's saved bank account to [details].
  Future<Result<void>> updateBankDetails(ContractorBankDetails details);

  /// The bank transfers clients sent for one of the contractor's projects,
  /// newest first, each with a link to its receipt.
  Future<Result<List<ContractorProjectTransfer>>> getProjectTransfers(
    String projectId,
  );

  /// The money arrived: the transfer is confirmed and its payment paid.
  Future<Result<void>> confirmTransfer(String transferId);

  /// The money didn't arrive as the receipt says: the transfer is rejected
  /// with [reason], and its payment can be paid again.
  Future<Result<void>> rejectTransfer(String transferId, String reason);
}
