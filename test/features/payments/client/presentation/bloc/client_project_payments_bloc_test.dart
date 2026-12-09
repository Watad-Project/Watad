import 'package:flutter_test/flutter_test.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/utils/money.dart';
import 'package:watad/features/payments/client/domain/entities/client_sent_transfer.dart';
import 'package:watad/features/payments/client/domain/entities/client_transfer_status.dart';
import 'package:watad/features/payments/client/domain/usecases/client_get_project_transfers_use_case.dart';
import 'package:watad/features/payments/client/presentation/bloc/client_project_payments_bloc.dart';

import '../../../../../helpers/fake_client_payments_repository.dart';

ClientSentTransfer sent(
  String id,
  ClientTransferStatus status, {
  String paymentId = 'p1',
  int sar = 100,
}) => ClientSentTransfer(
  id: id,
  paymentId: paymentId,
  stageNumber: 1,
  amount: Money.fromSar(sar),
  status: status,
  receiptPath: '$paymentId/receipt.jpg',
  createdAt: DateTime.utc(2026, 12, 9),
);

void main() {
  late FakeClientPaymentsRepository repository;

  setUp(() => repository = FakeClientPaymentsRepository());

  Future<ClientProjectPaymentsState> load() async {
    final bloc = ClientProjectPaymentsBloc(
      ClientGetProjectTransfersUseCase(repository),
    );
    addTearDown(bloc.close);
    bloc.add(const ClientProjectPaymentsFetched('project'));
    return bloc.stream.firstWhere(
      (s) =>
          s.status == ClientProjectPaymentsStatus.success ||
          s.status == ClientProjectPaymentsStatus.failure,
    );
  }

  test('loads the transfers with the totals', () async {
    repository.transfersResult = Success([
      sent('a', ClientTransferStatus.pending, paymentId: 'p1', sar: 300),
      sent('b', ClientTransferStatus.confirmed, paymentId: 'p2', sar: 1000),
      sent('c', ClientTransferStatus.rejected, paymentId: 'p3', sar: 50),
    ]);

    final state = await load();

    expect(state.status, ClientProjectPaymentsStatus.success);
    expect(state.transfers, hasLength(3));
    expect(state.paidTotal, Money.fromSar(1000));
    expect(state.pendingTotal, Money.fromSar(300));
    expect(state.rejectedCount, 1);
  });

  test('a rejected transfer needs paying again until a new one is sent', () {
    final rejected = sent('old', ClientTransferStatus.rejected);
    final alone = ClientProjectPaymentsState(transfers: [rejected]);
    final resent = ClientProjectPaymentsState(
      transfers: [sent('new', ClientTransferStatus.pending), rejected],
    );

    expect(alone.needsPayingAgain(rejected), isTrue);
    expect(resent.needsPayingAgain(rejected), isFalse);
    expect(
      alone.needsPayingAgain(sent('x', ClientTransferStatus.pending)),
      isFalse,
    );
  });

  test('a failed load says why', () async {
    repository.transfersResult = const Failed(NetworkFailure());

    final state = await load();

    expect(state.status, ClientProjectPaymentsStatus.failure);
    expect(state.failure, isA<NetworkFailure>());
  });
}
