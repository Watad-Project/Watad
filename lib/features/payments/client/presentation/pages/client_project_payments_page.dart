import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:watad/core/components/display/app_key_value_list.dart';
import 'package:watad/core/components/display/app_money_text.dart';
import 'package:watad/core/components/feedback/app_empty_view.dart';
import 'package:watad/core/components/feedback/app_error_view.dart';
import 'package:watad/core/components/feedback/app_loading_indicator.dart';
import 'package:watad/core/components/feedback/app_snack_bar.dart';
import 'package:watad/core/components/layout/app_top_bar.dart';
import 'package:watad/core/router/routes/client_payments_routes.dart';
import 'package:watad/core/theme/app_motion.dart';
import 'package:watad/core/theme/app_spacing.dart';
import 'package:watad/features/payments/client/presentation/bloc/client_project_payments_bloc.dart';
import 'package:watad/features/payments/client/presentation/widgets/client_sent_transfer_card.dart';

/// «المدفوعات» of one of the client's projects
/// (`/client/payments/:projectId/history`, GRA-80): what the contractor
/// received and what waits for them, then every transfer the client sent,
/// newest first, with its status, the contractor's reason when rejected,
/// and its receipt.
class ClientProjectPaymentsPage extends StatelessWidget {
  const ClientProjectPaymentsPage({required this.projectId, super.key});

  final String projectId;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ClientProjectPaymentsBloc, ClientProjectPaymentsState>(
      // A refresh that fails while the transfers are on screen keeps them.
      listenWhen: (previous, current) =>
          current.status == ClientProjectPaymentsStatus.failure &&
          previous.status != ClientProjectPaymentsStatus.failure &&
          current.transfers.isNotEmpty,
      listener: (context, state) => context.showErrorSnackBar(
        context.tr(state.failure!.messageKey),
        onRetry: () => context.read<ClientProjectPaymentsBloc>().add(
          ClientProjectPaymentsFetched(projectId),
        ),
      ),
      builder: (context, state) => Scaffold(
        appBar: AppTopBar(
          title: context.tr('payments.client.project_payments_title'),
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

  Widget _body(BuildContext context, ClientProjectPaymentsState state) {
    final bloc = context.read<ClientProjectPaymentsBloc>();
    final hasShown =
        state.status == ClientProjectPaymentsStatus.success ||
        state.transfers.isNotEmpty;
    if (!hasShown) {
      if (state.status == ClientProjectPaymentsStatus.failure) {
        return AppErrorView(
          key: const ValueKey('error'),
          message: context.tr(state.failure!.messageKey),
          onRetry: () => bloc.add(ClientProjectPaymentsFetched(projectId)),
        );
      }
      return const AppLoadingIndicator(key: ValueKey('loading'));
    }
    return RefreshIndicator(
      key: const ValueKey('transfers'),
      onRefresh: () async => bloc.add(ClientProjectPaymentsFetched(projectId)),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.all(AppSpacing.md),
        children: [
          AppKeyValueList(
            key: const Key('client_project_payments_summary'),
            rows: [
              AppKeyValueRow(
                label: context.tr('payments.client.paid_total'),
                value: AppMoneyText.format(context, state.paidTotal),
              ),
              AppKeyValueRow(
                label: context.tr('payments.client.pending_total'),
                value: AppMoneyText.format(context, state.pendingTotal),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (state.transfers.isEmpty)
            AppEmptyView(
              message: context.tr('payments.client.no_transfers'),
              icon: Icons.receipt_long_outlined,
            ),
          for (final transfer in state.transfers)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
              child: ClientSentTransferCard(
                key: ValueKey('client_transfer_${transfer.id}'),
                transfer: transfer,
                onPayAgain: state.needsPayingAgain(transfer)
                    ? () => _payAgain(context)
                    : null,
              ),
            ),
        ],
      ),
    );
  }

  /// «الدفع من جديد»: choosing the tasks to pay, then the transfer; the
  /// list is read again on the way back.
  Future<void> _payAgain(BuildContext context) async {
    final bloc = context.read<ClientProjectPaymentsBloc>();
    await context.pushNamed<void>(
      ClientPaymentsRoutes.newPaymentName,
      pathParameters: {'projectId': projectId},
    );
    bloc.add(ClientProjectPaymentsFetched(projectId));
  }
}
