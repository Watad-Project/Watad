part of 'contractor_project_payments_bloc.dart';

enum ContractorProjectPaymentsStatus { initial, loading, success, failure }

/// How a [ContractorProjectPaymentsMessage] shows.
enum ContractorProjectPaymentsMessageKind { success, error }

/// A message to show once, as a translation key.
final class ContractorProjectPaymentsMessage {
  const ContractorProjectPaymentsMessage(this.key, this.kind);

  final String key;
  final ContractorProjectPaymentsMessageKind kind;
}

final class ContractorProjectPaymentsState {
  const ContractorProjectPaymentsState({
    this.status = ContractorProjectPaymentsStatus.initial,
    this.projectId,
    this.transfers = const [],
    this.failure,
    this.decidingId,
    this.message,
  });

  final ContractorProjectPaymentsStatus status;
  final String? projectId;

  /// Newest first, as the server sent them.
  final List<ContractorProjectTransfer> transfers;

  /// Why the transfers couldn't load.
  final Failure? failure;

  /// The transfer being confirmed or rejected; its buttons spin.
  final String? decidingId;
  final ContractorProjectPaymentsMessage? message;

  /// Transfers waiting for the contractor's decision, oldest first: the one
  /// that has waited longest is decided first.
  List<ContractorProjectTransfer> get pending => [
    for (final transfer in transfers.reversed)
      if (transfer.isPending) transfer,
  ];

  /// Decided (or withdrawn) transfers, newest first.
  List<ContractorProjectTransfer> get decided => [
    for (final transfer in transfers)
      if (!transfer.isPending) transfer,
  ];

  /// What the confirmed transfers add up to: money the contractor received.
  Money get receivedTotal => _sum(ContractorTransferStatus.confirmed);

  /// What the pending transfers add up to.
  Money get pendingTotal => _sum(ContractorTransferStatus.pending);

  Money _sum(ContractorTransferStatus status) => transfers
      .where((transfer) => transfer.status == status)
      .fold(const Money.zero(), (total, transfer) => total + transfer.amount);

  ContractorProjectPaymentsState copyWith({
    ContractorProjectPaymentsStatus? status,
    String? projectId,
    List<ContractorProjectTransfer>? transfers,
    Failure? Function()? failure,
    String? Function()? decidingId,
    ContractorProjectPaymentsMessage? Function()? message,
  }) {
    return ContractorProjectPaymentsState(
      status: status ?? this.status,
      projectId: projectId ?? this.projectId,
      transfers: transfers ?? this.transfers,
      failure: failure == null ? this.failure : failure(),
      decidingId: decidingId == null ? this.decidingId : decidingId(),
      message: message == null ? this.message : message(),
    );
  }
}
