part of 'client_project_payments_bloc.dart';

enum ClientProjectPaymentsStatus { initial, loading, success, failure }

final class ClientProjectPaymentsState {
  const ClientProjectPaymentsState({
    this.status = ClientProjectPaymentsStatus.initial,
    this.transfers = const [],
    this.failure,
  });

  final ClientProjectPaymentsStatus status;

  /// Newest first, as the server sent them.
  final List<ClientSentTransfer> transfers;

  /// Why the transfers couldn't load.
  final Failure? failure;

  /// What the confirmed transfers add up to: money the contractor received.
  Money get paidTotal => _sum(ClientTransferStatus.confirmed);

  /// What the transfers the contractor hasn't checked yet add up to.
  Money get pendingTotal => _sum(ClientTransferStatus.pending);

  /// How many transfers the contractor rejected: the client may need to
  /// send them again.
  int get rejectedCount => transfers
      .where((transfer) => transfer.status == ClientTransferStatus.rejected)
      .length;

  /// [transfer] was rejected, and no later transfer for its payment is
  /// waiting or received: the client still has to pay it.
  bool needsPayingAgain(ClientSentTransfer transfer) =>
      transfer.status == ClientTransferStatus.rejected &&
      !transfers.any(
        (other) =>
            other.paymentId == transfer.paymentId &&
            (other.status == ClientTransferStatus.pending ||
                other.status == ClientTransferStatus.confirmed),
      );

  Money _sum(ClientTransferStatus status) => transfers
      .where((transfer) => transfer.status == status)
      .fold(const Money.zero(), (total, transfer) => total + transfer.amount);

  ClientProjectPaymentsState copyWith({
    ClientProjectPaymentsStatus? status,
    List<ClientSentTransfer>? transfers,
    Failure? Function()? failure,
  }) {
    return ClientProjectPaymentsState(
      status: status ?? this.status,
      transfers: transfers ?? this.transfers,
      failure: failure == null ? this.failure : failure(),
    );
  }
}
