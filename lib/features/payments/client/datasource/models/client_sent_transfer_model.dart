import 'package:watad/core/utils/money.dart';
import 'package:watad/features/payments/client/domain/entities/client_sent_transfer.dart';
import 'package:watad/features/payments/client/domain/entities/client_transfer_status.dart';

class ClientSentTransferModel extends ClientSentTransfer {
  const ClientSentTransferModel({
    required super.id,
    required super.paymentId,
    required super.stageNumber,
    required super.amount,
    required super.status,
    required super.receiptPath,
    required super.createdAt,
    super.taskTitle,
    super.receiptUrl,
    super.bankReference,
    super.rejectionReason,
    super.decidedAt,
  });

  /// Maps a `v_bank_transfers` row (`my_role = 'payer'`) with two more keys
  /// that ClientPaymentsRemoteDataSourceImpl adds: `description` (its
  /// payment's, from `v_project_payments`) and `receipt_url` (a signed
  /// link, or null).
  factory ClientSentTransferModel.fromJson(Map<String, dynamic> json) {
    final decidedAt = json['decided_at'] as String?;
    return ClientSentTransferModel(
      id: json['id'] as String,
      paymentId: json['payment_id'] as String,
      stageNumber: (json['stage_number'] as num).toInt(),
      amount: Money.fromJson(json['amount'] as num),
      status: statusOf(json['status'] as String),
      receiptPath: json['storage_path'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      taskTitle: _text(json['description']),
      receiptUrl: json['receipt_url'] as String?,
      bankReference: _text(json['bank_reference']),
      rejectionReason: _text(json['rejection_reason']),
      decidedAt: decidedAt == null ? null : DateTime.parse(decidedAt),
    );
  }

  /// `bank_transfer_status` → [ClientTransferStatus].
  static ClientTransferStatus statusOf(String value) => switch (value) {
    'pending' => ClientTransferStatus.pending,
    'confirmed' => ClientTransferStatus.confirmed,
    'rejected' => ClientTransferStatus.rejected,
    'cancelled' => ClientTransferStatus.cancelled,
    _ => throw FormatException('Unknown bank_transfer_status: $value'),
  };

  /// Blank text reads as none.
  static String? _text(Object? value) {
    final text = (value as String?)?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}
