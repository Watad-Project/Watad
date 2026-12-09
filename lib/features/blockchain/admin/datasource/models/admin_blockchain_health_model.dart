import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_health.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_health_problem.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_node.dart';

class AdminBlockchainHealthModel extends AdminBlockchainHealth {
  const AdminBlockchainHealthModel({
    required super.isHealthy,
    required super.checkedAt,
    super.httpStatus,
    super.latency,
    super.problem,
    super.networkStatus,
    super.error,
    super.nodes,
    super.isInSync,
    super.blockHeight,
  });

  /// Maps the answer of the `blockchain-health` Edge Function
  /// (ARCHITECTURE.md §6), sent with 200 or 502:
  /// `{ check: 'ok' | 'failed', blockchainHttpStatus, blockchain, error }`.
  /// Healthy only when `check` is `ok` and `blockchain.status` is `healthy`.
  /// The data source adds `checked_at` (ISO 8601) and `latency_ms`, measured
  /// in the app.
  factory AdminBlockchainHealthModel.fromJson(Map<String, dynamic> json) {
    final latencyMs = (json['latency_ms'] as num?)?.toInt();
    final httpStatus = (json['blockchainHttpStatus'] as num?)?.toInt();
    final chain = _map(json['blockchain']);
    final networkStatus = chain?['status'] as String?;
    final isHealthy = json['check'] == 'ok' && networkStatus == 'healthy';
    final channel = _map(chain?['channel']);
    return AdminBlockchainHealthModel(
      isHealthy: isHealthy,
      checkedAt: DateTime.parse(json['checked_at'] as String),
      httpStatus: httpStatus,
      latency: latencyMs == null ? null : Duration(milliseconds: latencyMs),
      problem: isHealthy
          ? null
          : httpStatus == null
          ? AdminBlockchainHealthProblem.unreachable
          : httpStatus != 200
          ? AdminBlockchainHealthProblem.badStatus
          : AdminBlockchainHealthProblem.unhealthy,
      networkStatus: networkStatus,
      error: json['error'] as String?,
      nodes: [
        for (final MapEntry(:key, :value)
            in _map(chain?['nodes'])?.entries ??
                const <MapEntry<String, dynamic>>[])
          AdminBlockchainNode(
            name: key,
            status: switch (value) {
              {'status': final String status} => status,
              final String status => status,
              _ => '?',
            },
          ),
      ],
      isInSync: channel?['inSync'] as bool?,
      blockHeight: _heightOf(channel),
    );
  }

  static Map<String, dynamic>? _map(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : null;

  /// The highest height a peer reports.
  static int? _heightOf(Map<String, dynamic>? channel) {
    final direct = channel?['height'];
    if (direct is num) return direct.toInt();
    int? highest;
    for (final peer in _map(channel?['peers'])?.values ?? const <Object?>[]) {
      final height = _map(peer)?['height'];
      if (height is num && (highest == null || height > highest)) {
        highest = height.toInt();
      }
    }
    return highest;
  }
}
