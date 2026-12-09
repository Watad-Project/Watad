import 'package:watad/core/theme/app_tone.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_transfer_status.dart';

/// How a transfer's status reads to the contractor (GRA-80).
abstract final class ContractorTransferLabels {
  static ({String key, AppTone tone}) of(ContractorTransferStatus status) =>
      switch (status) {
        ContractorTransferStatus.pending => (
          key: 'payments.contractor.status_pending',
          tone: AppTone.attention,
        ),
        ContractorTransferStatus.confirmed => (
          key: 'payments.contractor.status_confirmed',
          tone: AppTone.success,
        ),
        ContractorTransferStatus.rejected => (
          key: 'payments.contractor.status_rejected',
          tone: AppTone.danger,
        ),
        ContractorTransferStatus.cancelled => (
          key: 'payments.contractor.status_cancelled',
          tone: AppTone.neutral,
        ),
      };
}
