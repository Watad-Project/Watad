import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:watad/core/components/buttons/app_button.dart';
import 'package:watad/core/components/display/app_card.dart';
import 'package:watad/core/components/display/app_money_text.dart';
import 'package:watad/core/components/display/app_status_badge.dart';
import 'package:watad/core/components/feedback/app_status_card.dart';
import 'package:watad/core/localization/app_localization.dart';
import 'package:watad/core/theme/app_spacing.dart';
import 'package:watad/core/theme/app_text_styles.dart';
import 'package:watad/core/theme/app_tone.dart';
import 'package:watad/features/payments/client/domain/entities/client_sent_transfer.dart';
import 'package:watad/features/payments/client/domain/entities/client_transfer_status.dart';
import 'package:watad/features/payments/client/presentation/widgets/client_transfer_labels.dart';
import 'package:watad/features/payments/shared/presentation/widgets/payment_dates.dart';
import 'package:watad/features/payments/shared/presentation/widgets/payment_receipt_preview.dart';

/// One bank transfer on the client's payments screen (GRA-80): the task it
/// pays, the amount, when it was sent, where it stands and its receipt. A
/// rejected one shows the contractor's reason.
class ClientSentTransferCard extends StatelessWidget {
  const ClientSentTransferCard({
    required this.transfer,
    this.onPayAgain,
    super.key,
  });

  final ClientSentTransfer transfer;

  /// «الدفع من جديد» under a rejected transfer whose payment is still
  /// unpaid; null hides it.
  final VoidCallback? onPayAgain;

  @override
  Widget build(BuildContext context) {
    final label = ClientTransferLabels.of(transfer.status);
    final stage = context.tr(
      'payments.client.stage',
      args: [context.formatNumber(transfer.stageNumber)],
    );
    final reference = transfer.bankReference;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  transfer.taskTitle ?? stage,
                  style: AppTextStyles.label,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: AppStatusBadge(
                  label: context.tr(label.key),
                  tone: label.tone,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            context.tr(
              'payments.client.sent_at',
              args: [
                stage,
                PaymentDates.dayAndTime(context, transfer.createdAt),
              ],
            ),
            style: AppTextStyles.caption,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            AppMoneyText.format(context, transfer.amount),
            key: ValueKey('client_transfer_amount_${transfer.id}'),
            style: AppTextStyles.h2,
          ),
          if (reference != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              context.tr('payments.bank_reference', args: [reference]),
              style: AppTextStyles.caption,
            ),
          ],
          if (transfer.status == ClientTransferStatus.rejected) ...[
            const SizedBox(height: AppSpacing.sm),
            AppStatusCard(
              key: ValueKey('client_transfer_rejected_${transfer.id}'),
              tone: AppTone.danger,
              title: context.tr('payments.client.rejected_title'),
              subtitle: context.tr('payments.client.rejected_subtitle'),
              reasonTitle: context.tr('payments.client.rejected_reason'),
              reasonText: transfer.rejectionReason,
              action: switch (onPayAgain) {
                final onPayAgain? => AppButton(
                  key: ValueKey('client_transfer_pay_again_${transfer.id}'),
                  label: context.tr('payments.client.pay_again'),
                  variant: AppButtonVariant.secondary,
                  onPressed: onPayAgain,
                ),
                null => null,
              },
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          PaymentReceiptPreview(
            key: ValueKey('client_transfer_receipt_${transfer.id}'),
            url: transfer.receiptUrl,
            isPdf: transfer.isPdf,
          ),
        ],
      ),
    );
  }
}
