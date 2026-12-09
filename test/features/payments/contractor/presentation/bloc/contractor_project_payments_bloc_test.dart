import 'package:flutter_test/flutter_test.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/utils/money.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_project_transfer.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_transfer_status.dart';
import 'package:watad/features/payments/contractor/domain/usecases/contractor_confirm_transfer_use_case.dart';
import 'package:watad/features/payments/contractor/domain/usecases/contractor_get_project_transfers_use_case.dart';
import 'package:watad/features/payments/contractor/domain/usecases/contractor_reject_transfer_use_case.dart';
import 'package:watad/features/payments/contractor/presentation/bloc/contractor_project_payments_bloc.dart';

import '../../../../../helpers/fake_contractor_payments_repository.dart';

ContractorProjectTransfer transfer(
  String id, {
  ContractorTransferStatus status = ContractorTransferStatus.pending,
  int sar = 100,
  DateTime? createdAt,
}) => ContractorProjectTransfer(
  id: id,
  paymentId: 'p-$id',
  stageNumber: 1,
  amount: Money.fromSar(sar),
  status: status,
  receiptPath: 'p-$id/receipt.jpg',
  createdAt: createdAt ?? DateTime.utc(2026, 12, 9),
);

void main() {
  late FakeContractorPaymentsRepository repository;

  ContractorProjectPaymentsBloc buildBloc() => ContractorProjectPaymentsBloc(
    ContractorGetProjectTransfersUseCase(repository),
    ContractorConfirmTransferUseCase(repository),
    ContractorRejectTransferUseCase(repository),
  );

  setUp(() => repository = FakeContractorPaymentsRepository());

  test('loads the transfers, with the totals and the two lists', () async {
    repository.transfers = [
      transfer('new', createdAt: DateTime.utc(2026, 12, 9), sar: 300),
      transfer(
        'paid',
        status: ContractorTransferStatus.confirmed,
        createdAt: DateTime.utc(2026, 12, 8),
        sar: 1000,
      ),
      transfer('old', createdAt: DateTime.utc(2026, 12, 7), sar: 200),
    ];
    final bloc = buildBloc();

    bloc.add(const ContractorProjectPaymentsFetched('project'));
    final state = await bloc.stream.firstWhere(
      (s) => s.status == ContractorProjectPaymentsStatus.success,
    );

    // Oldest pending first; decided newest first.
    expect(state.pending.map((t) => t.id), ['old', 'new']);
    expect(state.decided.map((t) => t.id), ['paid']);
    expect(state.receivedTotal, Money.fromSar(1000));
    expect(state.pendingTotal, Money.fromSar(500));
    await bloc.close();
  });

  test('a failed load says why', () async {
    repository.transfersResult = const Failed(NetworkFailure());
    final bloc = buildBloc();

    bloc.add(const ContractorProjectPaymentsFetched('project'));
    final state = await bloc.stream.firstWhere(
      (s) => s.status == ContractorProjectPaymentsStatus.failure,
    );

    expect(state.failure, isA<NetworkFailure>());
    await bloc.close();
  });

  test('confirming sends it, reads again and says so', () async {
    repository.transfers = [transfer('t1')];
    final bloc = buildBloc();
    bloc.add(const ContractorProjectPaymentsFetched('project'));
    await bloc.stream.firstWhere(
      (s) => s.status == ContractorProjectPaymentsStatus.success,
    );

    bloc.add(const ContractorProjectPaymentsConfirmed('t1'));
    final state = await bloc.stream.firstWhere((s) => s.message != null);

    expect(repository.decisions, ['confirm t1']);
    expect(state.decidingId, isNull);
    expect(state.transfers.single.status, ContractorTransferStatus.confirmed);
    expect(state.message!.key, 'payments.contractor.transfer_confirmed');
    expect(state.message!.kind, ContractorProjectPaymentsMessageKind.success);
    await bloc.close();
  });

  test('rejecting sends the reason and reads again', () async {
    repository.transfers = [transfer('t1')];
    final bloc = buildBloc();
    bloc.add(const ContractorProjectPaymentsFetched('project'));
    await bloc.stream.firstWhere(
      (s) => s.status == ContractorProjectPaymentsStatus.success,
    );

    bloc.add(
      const ContractorProjectPaymentsRejected(
        transferId: 't1',
        reason: 'Not received',
      ),
    );
    final state = await bloc.stream.firstWhere((s) => s.message != null);

    expect(repository.decisions, ['reject t1 Not received']);
    expect(state.transfers.single.status, ContractorTransferStatus.rejected);
    expect(state.transfers.single.rejectionReason, 'Not received');
    expect(state.message!.key, 'payments.contractor.transfer_rejected');
    await bloc.close();
  });

  test('a refused decision shows the error and the list as it is', () async {
    repository
      ..transfers = [transfer('t1')]
      ..decideResult = const Failed(ServerFailure());
    final bloc = buildBloc();
    bloc.add(const ContractorProjectPaymentsFetched('project'));
    await bloc.stream.firstWhere(
      (s) => s.status == ContractorProjectPaymentsStatus.success,
    );

    bloc.add(const ContractorProjectPaymentsConfirmed('t1'));
    final state = await bloc.stream.firstWhere((s) => s.message != null);

    expect(state.message!.kind, ContractorProjectPaymentsMessageKind.error);
    expect(state.message!.key, 'errors.server');
    expect(state.transfers.single.status, ContractorTransferStatus.pending);
    expect(state.decidingId, isNull);
    await bloc.close();
  });
}
