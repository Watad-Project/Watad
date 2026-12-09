part of 'contractor_project_payments_bloc.dart';

sealed class ContractorProjectPaymentsEvent {
  const ContractorProjectPaymentsEvent();
}

/// The page opened, was pulled to refresh, or «إعادة المحاولة».
final class ContractorProjectPaymentsFetched
    extends ContractorProjectPaymentsEvent {
  const ContractorProjectPaymentsFetched(this.projectId);

  final String projectId;
}

/// «تأكيد الاستلام» on a pending transfer, after the contractor confirmed.
final class ContractorProjectPaymentsConfirmed
    extends ContractorProjectPaymentsEvent {
  const ContractorProjectPaymentsConfirmed(this.transferId);

  final String transferId;
}

/// «رفض» on a pending transfer, with the reason the contractor wrote.
final class ContractorProjectPaymentsRejected
    extends ContractorProjectPaymentsEvent {
  const ContractorProjectPaymentsRejected({
    required this.transferId,
    required this.reason,
  });

  final String transferId;
  final String reason;
}
