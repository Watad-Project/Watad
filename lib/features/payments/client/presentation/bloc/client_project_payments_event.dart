part of 'client_project_payments_bloc.dart';

sealed class ClientProjectPaymentsEvent {
  const ClientProjectPaymentsEvent();
}

/// The page opened, was pulled to refresh, or «إعادة المحاولة».
final class ClientProjectPaymentsFetched extends ClientProjectPaymentsEvent {
  const ClientProjectPaymentsFetched(this.projectId);

  final String projectId;
}
