/// The routes of lib/features/payments/contractor/. Any feature navigates to
/// them with these names (APP_ARCHITECTURE.md §11).
abstract final class ContractorPaymentsRoutes {
  static const String bankDetailsName = 'contractor-bank-details';
  static const String bankDetailsPath = '/contractor/payments/bank-details';

  static const String projectPaymentsName = 'contractor-project-payments';
  static const String projectPaymentsPath =
      '/contractor/payments/projects/:projectId';
}
