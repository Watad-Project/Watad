import 'package:flutter_test/flutter_test.dart';
import 'package:watad/features/blockchain/admin/datasource/models/admin_blockchain_health_model.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_health_problem.dart';

final DateTime _at = DateTime.utc(2026, 12, 9, 12, 0);
const String _atJson = '2026-12-09T12:00:00.000Z';

/// The Fabric REST API's `GET /health`, as `blockchain-health` passes it on.
Map<String, dynamic> _chain(String status) => {
  'status': status,
  'timestamp': '2026-12-09T12:00:00.000Z',
  'nodes': {
    'orderer': {'status': 'up'},
    'peer0.platform': {'status': 'up'},
    'peer0.adminorg': {'status': status == 'healthy' ? 'up' : 'down'},
  },
  'channel': {
    'inSync': status == 'healthy',
    'peers': {
      'peer0.platform': {'height': 128},
      'peer0.adminorg': {'height': 127},
    },
  },
};

void main() {
  test('ok and healthy is healthy, with nodes and the channel', () {
    final health = AdminBlockchainHealthModel.fromJson({
      'check': 'ok',
      'blockchainHttpStatus': 200,
      'blockchain': _chain('healthy'),
      'checked_at': _atJson,
      'latency_ms': 310,
    });

    expect(health.isHealthy, isTrue);
    expect(health.problem, isNull);
    expect(health.httpStatus, 200);
    expect(health.networkStatus, 'healthy');
    expect(health.checkedAt, _at);
    expect(health.latency, const Duration(milliseconds: 310));
    expect(
      [for (final n in health.nodes) '${n.name}=${n.status}'],
      ['orderer=up', 'peer0.platform=up', 'peer0.adminorg=up'],
    );
    expect(health.isInSync, isTrue);
    expect(health.blockHeight, 128);
  });

  test('ok but not healthy is failed: the network is unhealthy', () {
    final health = AdminBlockchainHealthModel.fromJson({
      'check': 'ok',
      'blockchainHttpStatus': 200,
      'blockchain': _chain('degraded'),
      'checked_at': _atJson,
    });

    expect(health.isHealthy, isFalse);
    expect(health.problem, AdminBlockchainHealthProblem.unhealthy);
    expect(health.networkStatus, 'degraded');
    expect(health.isInSync, isFalse);
  });

  test('the 502 answers: a bad status, and no answer at all', () {
    final badStatus = AdminBlockchainHealthModel.fromJson({
      'check': 'failed',
      'blockchainHttpStatus': 503,
      'blockchain': {'status': 'unhealthy'},
      'checked_at': _atJson,
    });
    expect(badStatus.isHealthy, isFalse);
    expect(badStatus.problem, AdminBlockchainHealthProblem.badStatus);
    expect(badStatus.httpStatus, 503);
    expect(badStatus.nodes, isEmpty);

    final unreachable = AdminBlockchainHealthModel.fromJson({
      'check': 'failed',
      'error': 'the blockchain server is not reachable',
      'checked_at': _atJson,
    });
    expect(unreachable.isHealthy, isFalse);
    expect(unreachable.problem, AdminBlockchainHealthProblem.unreachable);
    expect(unreachable.error, 'the blockchain server is not reachable');
    expect(unreachable.httpStatus, isNull);
    expect(unreachable.blockHeight, isNull);
  });
}
