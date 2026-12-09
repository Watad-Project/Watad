import 'package:flutter_test/flutter_test.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_reject_transfer_params.dart';
import 'package:watad/features/payments/contractor/domain/usecases/contractor_reject_transfer_use_case.dart';

import '../../../../../helpers/fake_contractor_payments_repository.dart';

void main() {
  late FakeContractorPaymentsRepository repository;
  late ContractorRejectTransferUseCase useCase;

  setUp(() {
    repository = FakeContractorPaymentsRepository();
    useCase = ContractorRejectTransferUseCase(repository);
  });

  test('sends the trimmed reason', () async {
    final result = await useCase(
      const ContractorRejectTransferParams(
        transferId: 't1',
        reason: '  The money did not arrive ',
      ),
    );

    expect(result, isA<Success<void>>());
    expect(repository.decisions, ['reject t1 The money did not arrive']);
  });

  test('a blank reason is refused without sending', () async {
    final result = await useCase(
      const ContractorRejectTransferParams(transferId: 't1', reason: '   '),
    );

    expect(
      (result as Failed).failure,
      isA<ValidationFailure>().having(
        (f) => f.messageKey,
        'key',
        'validation.reason_required',
      ),
    );
    expect(repository.decisions, isEmpty);
  });

  test('a reason over 500 characters is refused without sending', () async {
    final result = await useCase(
      ContractorRejectTransferParams(transferId: 't1', reason: 'a' * 501),
    );

    expect((result as Failed).failure.messageKey, 'validation.reason_too_long');
    expect(repository.decisions, isEmpty);
  });
}
