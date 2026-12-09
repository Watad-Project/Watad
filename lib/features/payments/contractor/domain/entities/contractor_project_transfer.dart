import 'package:watad/core/utils/money.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_transfer_status.dart';

/// A bank transfer a client sent for one payment of the contractor's
/// project (GRA-80): a row of `v_bank_transfers` (`my_role = 'payee'`), the
/// name of the task it pays and a short-lived link to its receipt.
class ContractorProjectTransfer {
  const ContractorProjectTransfer({
    required this.id,
    required this.paymentId,
    required this.stageNumber,
    required this.amount,
    required this.status,
    required this.receiptPath,
    required this.createdAt,
    this.taskTitle,
    this.receiptUrl,
    this.bankReference,
    this.rejectionReason,
    this.decidedAt,
  });

  final String id;
  final String paymentId;

  /// The payment's number in the project: 1, 2, …
  final int stageNumber;
  final Money amount;
  final ContractorTransferStatus status;

  /// Where the receipt is in `bank-transfer-receipts`.
  final String receiptPath;

  /// When the client sent it.
  final DateTime createdAt;

  /// The task the payment is for; null when the payment has no description.
  final String? taskTitle;

  /// A signed link to the receipt; null when the file can't be read.
  final String? receiptUrl;

  /// The reference the client typed from their bank, if any.
  final String? bankReference;

  /// Why the contractor rejected it.
  final String? rejectionReason;
  final DateTime? decidedAt;

  bool get isPending => status == ContractorTransferStatus.pending;

  /// A PDF opens in the phone's viewer; an image shows in the app.
  bool get isPdf => receiptPath.toLowerCase().endsWith('.pdf');
}
