import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:watad/core/components/buttons/app_button.dart';
import 'package:watad/core/components/display/app_card.dart';
import 'package:watad/core/components/display/app_money_text.dart';
import 'package:watad/core/components/display/app_status_badge.dart';
import 'package:watad/core/localization/app_localization.dart';
import 'package:watad/core/theme/app_spacing.dart';
import 'package:watad/core/theme/app_text_styles.dart';
import 'package:watad/core/theme/app_tone.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_project_transfer.dart';
import 'package:watad/features/payments/contractor/presentation/widgets/contractor_transfer_labels.dart';
import 'package:watad/features/payments/shared/presentation/widgets/payment_dates.dart';
import 'package:watad/features/payments/shared/presentation/widgets/payment_receipt_preview.dart';

/// One bank transfer on the contractor's payments screen (GRA-80): the task
/// it pays, the amount, when it was sent, its status and its receipt. A
/// pending one has «تأكيد الاستلام» and «رفض»; a rejected one says why.
class ContractorTransferCard extends StatelessWidget {
  const ContractorTransferCard({
    required this.transfer,
    this.isDeciding = false,
    this.onConfirm,
    this.onReject,
    super.key,
  });

  final ContractorProjectTransfer transfer;

  /// This transfer's decision is being sent: its buttons spin.
  final bool isDeciding;

  /// Null while another transfer is being decided.
  final VoidCallback? onConfirm;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final label = ContractorTransferLabels.of(transfer.status);
    final stage = context.tr(
      'payments.contractor.stage',
      args: [context.formatNumber(transfer.stageNumber)],
    );
    final reference = transfer.bankReference;
    final reason = transfer.rejectionReason;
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
              'payments.contractor.sent_at',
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
            key: ValueKey('contractor_transfer_amount_${transfer.id}'),
            style: AppTextStyles.h2,
          ),
          if (reference != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              context.tr('payments.bank_reference', args: [reference]),
              style: AppTextStyles.caption,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          PaymentReceiptPreview(
            key: ValueKey('contractor_transfer_receipt_${transfer.id}'),
            url: transfer.receiptUrl,
            isPdf: transfer.isPdf,
          ),
          if (reason != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              context.tr('payments.contractor.rejected_reason', args: [reason]),
              style: AppTextStyles.caption.copyWith(
                color: AppTone.danger.foreground,
              ),
            ),
          ],
          if (transfer.isPending) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              context.tr('payments.contractor.check_hint'),
              style: AppTextStyles.caption,
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
              key: ValueKey('contractor_transfer_confirm_${transfer.id}'),
              label: context.tr('payments.contractor.confirm'),
              icon: Icons.check_rounded,
              isLoading: isDeciding,
              onPressed: onConfirm,
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
              key: ValueKey('contractor_transfer_reject_${transfer.id}'),
              label: context.tr('payments.contractor.reject'),
              variant: AppButtonVariant.secondary,
              onPressed: onReject,
            ),
          ],
        ],
      ),
    );
  }
}
