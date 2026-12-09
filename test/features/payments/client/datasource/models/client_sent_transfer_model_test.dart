import 'package:flutter_test/flutter_test.dart';
import 'package:watad/features/payments/client/datasource/models/client_sent_transfer_model.dart';
import 'package:watad/features/payments/client/domain/entities/client_transfer_status.dart';

void main() {
  test('fromJson maps a confirmed v_bank_transfers row with its extras', () {
    final transfer = ClientSentTransferModel.fromJson(const {
      'id': '05ce95db-2784-4e62-82f3-f15b5f9a4e19',
      'payment_id': 'cadc6605-2f7a-45fe-b16a-1663ec4b9faf',
      'stage_number': 2,
      'amount': 8000,
      'storage_path':
          'cadc6605-2f7a-45fe-b16a-1663ec4b9faf/receipt_1796822612598780.jpg',
      'bank_reference': 'FT2612090001',
      'status': 'confirmed',
      'rejection_reason': null,
      'decided_at': '2026-12-09T15:00:00+00:00',
      'created_at': '2026-12-09T13:23:33.481333+00:00',
      'description': 'انشاء الأساسات',
      'receipt_url': 'https://example.test/receipt.jpg?token=t',
    });

    expect(transfer.status, ClientTransferStatus.confirmed);
    expect(transfer.stageNumber, 2);
    expect(transfer.amount.halalas, 800000);
    expect(transfer.taskTitle, 'انشاء الأساسات');
    expect(transfer.bankReference, 'FT2612090001');
    expect(transfer.isPdf, isFalse);
    expect(transfer.decidedAt, DateTime.utc(2026, 12, 9, 15));
  });

  test('fromJson maps a pending row without a description or link', () {
    final transfer = ClientSentTransferModel.fromJson(const {
      'id': 't1',
      'payment_id': 'p1',
      'stage_number': 1,
      'amount': 50,
      'storage_path': 'p1/receipt_1.pdf',
      'bank_reference': null,
      'status': 'pending',
      'rejection_reason': null,
      'decided_at': null,
      'created_at': '2026-12-05T11:40:14+00:00',
      'description': '',
      'receipt_url': null,
    });

    expect(transfer.status, ClientTransferStatus.pending);
    expect(transfer.taskTitle, isNull);
    expect(transfer.receiptUrl, isNull);
    expect(transfer.isPdf, isTrue);
    expect(transfer.decidedAt, isNull);
  });

  test('every bank_transfer_status is known', () {
    expect(
      [
        'pending',
        'confirmed',
        'rejected',
        'cancelled',
      ].map(ClientSentTransferModel.statusOf),
      ClientTransferStatus.values,
    );
    expect(() => ClientSentTransferModel.statusOf('x'), throwsFormatException);
  });
}
