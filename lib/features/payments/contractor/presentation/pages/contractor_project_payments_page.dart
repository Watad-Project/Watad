import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:watad/core/components/display/app_key_value_list.dart';
import 'package:watad/core/components/display/app_money_text.dart';
import 'package:watad/core/components/feedback/app_confirm_dialog.dart';
import 'package:watad/core/components/feedback/app_empty_view.dart';
import 'package:watad/core/components/feedback/app_error_view.dart';
import 'package:watad/core/components/feedback/app_loading_indicator.dart';
import 'package:watad/core/components/feedback/app_snack_bar.dart';
import 'package:watad/core/components/layout/app_section_header.dart';
import 'package:watad/core/components/layout/app_top_bar.dart';
import 'package:watad/core/theme/app_motion.dart';
import 'package:watad/core/theme/app_spacing.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_project_transfer.dart';
import 'package:watad/features/payments/contractor/presentation/bloc/contractor_project_payments_bloc.dart';
import 'package:watad/features/payments/contractor/presentation/widgets/contractor_transfer_card.dart';

/// «المدفوعات» of one of the contractor's projects
/// (`/contractor/payments/projects/:projectId`, GRA-80): what the client
/// paid and what waits, then the transfers that wait for the contractor,
/// oldest first, and the decided ones. Each shows its receipt; a pending
/// one is confirmed or rejected with a reason.
class ContractorProjectPaymentsPage extends StatelessWidget {
  const ContractorProjectPaymentsPage({required this.projectId, super.key});

  final String projectId;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<
      ContractorProjectPaymentsBloc,
      ContractorProjectPaymentsState
    >(
      listenWhen: (previous, current) =>
          current.message != null && previous.message != current.message,
      listener: (context, state) {
        final message = state.message!;
        switch (message.kind) {
          case ContractorProjectPaymentsMessageKind.success:
            context.showSuccessSnackBar(context.tr(message.key));
          case ContractorProjectPaymentsMessageKind.error:
            context.showErrorSnackBar(context.tr(message.key));
        }
      },
      builder: (context, state) => Scaffold(
        appBar: AppTopBar(
          title: context.tr('payments.contractor.project_payments_title'),
          onBack: () => context.pop(),
        ),
        body: AnimatedSwitcher(
          duration: AppMotion.enter,
          reverseDuration: AppMotion.exit,
          switchInCurve: AppMotion.enterCurve,
          switchOutCurve: AppMotion.exitCurve,
          child: _body(context, state),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, ContractorProjectPaymentsState state) {
    final bloc = context.read<ContractorProjectPaymentsBloc>();
    final hasShown =
        state.status == ContractorProjectPaymentsStatus.success ||
        state.transfers.isNotEmpty;
    if (!hasShown) {
      if (state.status == ContractorProjectPaymentsStatus.failure) {
        return AppErrorView(
          key: const ValueKey('error'),
          message: context.tr(state.failure!.messageKey),
          onRetry: () => bloc.add(ContractorProjectPaymentsFetched(projectId)),
        );
      }
      return const AppLoadingIndicator(key: ValueKey('loading'));
    }

    final pending = state.pending;
    final decided = state.decided;
    return RefreshIndicator(
      key: const ValueKey('transfers'),
      onRefresh: () async =>
          bloc.add(ContractorProjectPaymentsFetched(projectId)),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.all(AppSpacing.md),
        children: [
          AppKeyValueList(
            key: const Key('contractor_project_payments_summary'),
            rows: [
              AppKeyValueRow(
                label: context.tr('payments.contractor.received_total'),
                value: AppMoneyText.format(context, state.receivedTotal),
              ),
              AppKeyValueRow(
                label: context.tr('payments.contractor.pending_total'),
                value: AppMoneyText.format(context, state.pendingTotal),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (state.transfers.isEmpty)
            AppEmptyView(
              message: context.tr('payments.contractor.no_transfers'),
              icon: Icons.receipt_long_outlined,
            ),
          if (pending.isNotEmpty) ...[
            AppSectionHeader(
              title: context.tr('payments.contractor.section_pending'),
              padding: EdgeInsetsDirectional.zero,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final transfer in pending) _card(context, state, transfer),
          ],
          if (decided.isNotEmpty) ...[
            if (pending.isNotEmpty) const SizedBox(height: AppSpacing.md),
            AppSectionHeader(
              title: context.tr('payments.contractor.section_decided'),
              padding: EdgeInsetsDirectional.zero,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final transfer in decided) _card(context, state, transfer),
          ],
        ],
      ),
    );
  }

  Widget _card(
    BuildContext context,
    ContractorProjectPaymentsState state,
    ContractorProjectTransfer transfer,
  ) {
    final isFree = state.decidingId == null;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
      child: ContractorTransferCard(
        key: ValueKey('contractor_transfer_${transfer.id}'),
        transfer: transfer,
        isDeciding: state.decidingId == transfer.id,
        onConfirm: isFree ? () => _confirm(context, transfer) : null,
        onReject: isFree ? () => _reject(context, transfer) : null,
      ),
    );
  }

  Future<void> _confirm(
    BuildContext context,
    ContractorProjectTransfer transfer,
  ) async {
    final bloc = context.read<ContractorProjectPaymentsBloc>();
    final answer = await AppConfirmDialog.show(
      context,
      title: context.tr('payments.contractor.confirm_title'),
      message: context.tr(
        'payments.contractor.confirm_message',
        args: [AppMoneyText.format(context, transfer.amount)],
      ),
      confirmLabel: context.tr('payments.contractor.confirm_short'),
    );
    if (answer == null) return;
    bloc.add(ContractorProjectPaymentsConfirmed(transfer.id));
  }

  Future<void> _reject(
    BuildContext context,
    ContractorProjectTransfer transfer,
  ) async {
    final bloc = context.read<ContractorProjectPaymentsBloc>();
    final reason = await AppConfirmDialog.show(
      context,
      title: context.tr('payments.contractor.reject_title'),
      message: context.tr('payments.contractor.reject_message'),
      confirmLabel: context.tr('payments.contractor.reject_short'),
      reasonLabel: context.tr('payments.contractor.reject_reason'),
    );
    if (reason == null || reason.isEmpty) return;
    bloc.add(
      ContractorProjectPaymentsRejected(
        transferId: transfer.id,
        reason: reason,
      ),
    );
  }
}
