import 'package:watad/core/theme/app_tone.dart';
import 'package:watad/features/payments/client/domain/entities/client_transfer_status.dart';

/// How a transfer's status reads to the client (GRA-80).
abstract final class ClientTransferLabels {
  static ({String key, AppTone tone}) of(ClientTransferStatus status) =>
      switch (status) {
        ClientTransferStatus.pending => (
          key: 'payments.client.status_pending',
          tone: AppTone.attention,
        ),
        ClientTransferStatus.confirmed => (
          key: 'payments.client.status_confirmed',
          tone: AppTone.success,
        ),
        ClientTransferStatus.rejected => (
          key: 'payments.client.status_rejected',
          tone: AppTone.danger,
        ),
        ClientTransferStatus.cancelled => (
          key: 'payments.client.status_cancelled',
          tone: AppTone.neutral,
        ),
      };
}
