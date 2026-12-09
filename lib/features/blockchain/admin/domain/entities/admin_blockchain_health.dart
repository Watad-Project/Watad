import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_health_problem.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_node.dart';

/// Whether the blockchain network is healthy: the result of the
/// `blockchain-health` Edge Function (the Fabric REST API's `GET /health`).
class AdminBlockchainHealth {
  const AdminBlockchainHealth({
    required this.isHealthy,
    required this.checkedAt,
    this.httpStatus,
    this.latency,
    this.problem,
    this.networkStatus,
    this.error,
    this.nodes = const [],
    this.isInSync,
    this.blockHeight,
  });

  /// The check passed and the network says `healthy`.
  final bool isHealthy;

  /// When the check ran.
  final DateTime checkedAt;

  /// The blockchain API's status; null when it didn't answer.
  final int? httpStatus;

  /// How long the check took, from the app.
  final Duration? latency;

  /// Null when [isHealthy].
  final AdminBlockchainHealthProblem? problem;

  /// The network's own status, e.g. `healthy` or `degraded`; null when it
  /// didn't answer.
  final String? networkStatus;

  /// The function's own explanation of a failed check, for admins.
  final String? error;

  /// The network's nodes and their status.
  final List<AdminBlockchainNode> nodes;

  /// Whether the peers agree on the channel; null when unknown.
  final bool? isInSync;

  /// The channel's block height; null when unknown.
  final int? blockHeight;
}
