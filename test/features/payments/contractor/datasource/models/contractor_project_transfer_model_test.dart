import 'package:flutter_test/flutter_test.dart';
import 'package:watad/features/payments/contractor/datasource/models/contractor_project_transfer_model.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_transfer_status.dart';

void main() {
  test('fromJson maps a pending v_bank_transfers row with its extras', () {
    final transfer = ContractorProjectTransferModel.fromJson(const {
      'id': '185acf2c-d2f3-4a43-820a-474ac29c6243',
      'payment_id': '4ee58709-c039-44a6-a2b2-bddb3b4e6639',
      'stage_number': 1,
      'amount': 4000.5,
      'storage_path':
          '4ee58709-c039-44a6-a2b2-bddb3b4e6639/receipt_1796822219648091.PDF',
      'bank_reference': null,
      'status': 'pending',
      'rejection_reason': null,
      'decided_at': null,
      'created_at': '2026-12-09T13:17:01.281313+00:00',
      'description': 'حفر الأرض',
      'receipt_url': 'https://example.test/receipt.pdf?token=t',
    });

    expect(transfer.status, ContractorTransferStatus.pending);
    expect(transfer.isPending, isTrue);
    expect(transfer.stageNumber, 1);
    expect(transfer.amount.halalas, 400050);
    expect(transfer.taskTitle, 'حفر الأرض');
    expect(transfer.isPdf, isTrue);
    expect(transfer.receiptUrl, isNotNull);
    expect(transfer.bankReference, isNull);
    expect(transfer.decidedAt, isNull);
    expect(transfer.createdAt.isUtc, isTrue);
  });

  test('fromJson maps a rejected row without a description or link', () {
    final transfer = ContractorProjectTransferModel.fromJson(const {
      'id': 't2',
      'payment_id': 'p2',
      'stage_number': 3,
      'amount': 200,
      'storage_path': 'p2/receipt_2.jpg',
      'bank_reference': '  ',
      'status': 'rejected',
      'rejection_reason': 'The money did not arrive',
      'decided_at': '2026-12-09T14:00:00+00:00',
      'created_at': '2026-12-05T11:39:49+00:00',
      'description': null,
      'receipt_url': null,
    });

    expect(transfer.status, ContractorTransferStatus.rejected);
    expect(transfer.isPending, isFalse);
    expect(transfer.isPdf, isFalse);
    expect(transfer.taskTitle, isNull);
    expect(transfer.receiptUrl, isNull);
    expect(transfer.bankReference, isNull);
    expect(transfer.rejectionReason, 'The money did not arrive');
    expect(transfer.decidedAt, DateTime.utc(2026, 12, 9, 14));
  });

  test('every bank_transfer_status is known', () {
    expect(
      [
        'pending',
        'confirmed',
        'rejected',
        'cancelled',
      ].map(ContractorProjectTransferModel.statusOf),
      ContractorTransferStatus.values,
    );
    expect(
      () => ContractorProjectTransferModel.statusOf('lost'),
      throwsFormatException,
    );
  });
}
