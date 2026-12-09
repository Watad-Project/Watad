import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:watad/core/components/buttons/app_button.dart';
import 'package:watad/core/components/display/app_key_value_list.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/localization/app_localization.dart';
import 'package:watad/core/theme/app_spacing.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_health.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_health_problem.dart';
import 'package:watad/features/blockchain/admin/presentation/widgets/admin_blockchain_date.dart';

/// The ledger: «سليمة» or «فشل», why, the nodes and the channel when the
/// network says, when it was last checked, and «فحص الآن».
class AdminBlockchainLedgerSection extends StatelessWidget {
  const AdminBlockchainLedgerSection({
    required this.isChecking,
    required this.onCheck,
    this.health,
    this.failure,
    super.key,
  });

  /// The last check that ran; null until one did.
  final AdminBlockchainHealth? health;

  /// Why the last check couldn't run at all (cleared by a check that ran).
  final Failure? failure;

  final bool isChecking;
  final VoidCallback onCheck;

  static String _problemKey(AdminBlockchainHealthProblem problem) =>
      switch (problem) {
        AdminBlockchainHealthProblem.unreachable =>
          'blockchain.admin.problem_unreachable',
        AdminBlockchainHealthProblem.badStatus =>
          'blockchain.admin.problem_bad_status',
        AdminBlockchainHealthProblem.unhealthy =>
          'blockchain.admin.problem_unhealthy',
      };

  /// A clear message for each reason the check itself couldn't run.
  static String _failureKey(Failure failure) => switch (failure) {
    AuthFailure() => 'blockchain.admin.check_session_expired',
    PermissionFailure() => 'blockchain.admin.check_admins_only',
    ServerFailure() || UnknownFailure() => 'blockchain.admin.check_unavailable',
    _ => failure.messageKey,
  };

  @override
  Widget build(BuildContext context) {
    final failure = isChecking ? null : this.failure;
    // A check that couldn't run hides the older result, so its reason shows.
    final health = failure == null ? this.health : null;
    final String state;
    if (health == null) {
      state = context.tr(
        isChecking
            ? 'blockchain.admin.ledger_checking'
            : 'blockchain.admin.ledger_check_failed',
      );
    } else {
      state = context.tr(
        health.isHealthy
            ? 'blockchain.admin.ledger_healthy'
            : 'blockchain.admin.ledger_failed',
      );
    }
    final latency = health?.latency;
    final httpStatus = health?.httpStatus;
    final problem = health?.problem;
    final networkStatus = health?.networkStatus;
    final error = health?.error;
    final isInSync = health?.isInSync;
    final blockHeight = health?.blockHeight;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppKeyValueList(
          rows: [
            AppKeyValueRow(
              label: context.tr('blockchain.admin.ledger_state'),
              value: state,
            ),
            if (failure != null)
              AppKeyValueRow(
                label: context.tr('blockchain.admin.reason'),
                value: context.tr(_failureKey(failure)),
              ),
            if (health != null) ...[
              if (problem != null)
                AppKeyValueRow(
                  label: context.tr('blockchain.admin.reason'),
                  value: context.tr(_problemKey(problem)),
                ),
              if (networkStatus != null && !health.isHealthy)
                AppKeyValueRow(
                  label: context.tr('blockchain.admin.network_status'),
                  value: networkStatus,
                  isMonospace: true,
                ),
              if (error != null && !health.isHealthy)
                AppKeyValueRow(
                  label: context.tr('blockchain.admin.details'),
                  value: error,
                  isMonospace: true,
                ),
              if (httpStatus != null && httpStatus != 200)
                AppKeyValueRow(
                  label: context.tr('blockchain.admin.response_code'),
                  value: '$httpStatus',
                  isMonospace: true,
                ),
              for (final node in health.nodes)
                AppKeyValueRow(
                  label: node.name,
                  value: node.status,
                  isMonospace: true,
                ),
              if (isInSync != null)
                AppKeyValueRow(
                  label: context.tr('blockchain.admin.in_sync'),
                  value: context.tr(
                    isInSync ? 'blockchain.admin.yes' : 'blockchain.admin.no',
                  ),
                ),
              if (blockHeight != null)
                AppKeyValueRow(
                  label: context.tr('blockchain.admin.block_height'),
                  value: context.formatNumber(blockHeight),
                ),
              AppKeyValueRow(
                label: context.tr('blockchain.admin.last_checked'),
                value: AdminBlockchainDate.format(context, health.checkedAt),
              ),
              if (latency != null)
                AppKeyValueRow(
                  label: context.tr('blockchain.admin.response_time'),
                  value: context.tr(
                    'blockchain.admin.milliseconds',
                    args: [context.formatNumber(latency.inMilliseconds)],
                  ),
                ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          label: context.tr('blockchain.admin.check_now'),
          variant: AppButtonVariant.secondary,
          isLoading: isChecking,
          onPressed: isChecking ? null : onCheck,
        ),
      ],
    );
  }
}
