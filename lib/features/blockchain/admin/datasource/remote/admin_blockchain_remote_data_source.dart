import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:watad/features/blockchain/admin/datasource/models/admin_blockchain_health_model.dart';
import 'package:watad/features/blockchain/admin/datasource/models/admin_blockchain_project_model.dart';
import 'package:watad/features/blockchain/admin/datasource/models/admin_blockchain_summary_model.dart';
import 'package:watad/features/blockchain/admin/datasource/models/admin_blockchain_uptime_model.dart';

abstract interface class AdminBlockchainRemoteDataSource {
  /// Throws PGRST116 (not found) for a user who isn't an admin.
  Future<AdminBlockchainSummaryModel> getSummary();

  Future<List<AdminBlockchainProjectModel>> getProjects();

  /// Throws PGRST116 (not found) when [projectId] isn't a contracted
  /// project.
  Future<AdminBlockchainProjectModel> getProject(String projectId);

  /// Throws PGRST116 (not found) for a user who isn't an admin.
  Future<AdminBlockchainUptimeModel> getUptime();

  /// The network's health. An unhealthy or unreachable network is a result
  /// (the function's 502), not an error; 401 and 403 throw.
  Future<AdminBlockchainHealthModel> checkHealth();

  Future<void> resync(String projectId);
}

class AdminBlockchainRemoteDataSourceImpl
    implements AdminBlockchainRemoteDataSource {
  const AdminBlockchainRemoteDataSourceImpl(this._client);

  final SupabaseClient _client;

  static const String _projectColumns =
      'project_id, project_title, project_status, owner_id, owner_name, '
      'contractor_id, contractor_name, sync_status, version, attempts, last_attempt_at, '
      'next_attempt_at, synced_at, last_message';

  @override
  Future<AdminBlockchainSummaryModel> getSummary() async {
    final row = await _client
        .from('v_admin_blockchain_summary')
        .select(
          'projects, synced, waiting, retrying, failed, last_synced_at, '
          'retry_job_active, retry_job_last_run_at, retry_job_last_status',
        )
        .single();
    return AdminBlockchainSummaryModel.fromJson(row);
  }

  @override
  Future<List<AdminBlockchainProjectModel>> getProjects() async {
    final rows = await _client
        .from('v_admin_blockchain_sync')
        .select(_projectColumns)
        .order('last_attempt_at', ascending: false, nullsFirst: false);
    return rows.map(AdminBlockchainProjectModel.fromJson).toList();
  }

  @override
  Future<AdminBlockchainProjectModel> getProject(String projectId) async {
    final row = await _client
        .from('v_admin_blockchain_sync')
        .select(_projectColumns)
        .eq('project_id', projectId)
        .single();
    return AdminBlockchainProjectModel.fromJson(row);
  }

  @override
  Future<AdminBlockchainUptimeModel> getUptime() async {
    final row = await _client
        .from('v_admin_blockchain_uptime')
        .select(
          'checks_24h, healthy_24h, uptime_pct_24h, last_check_at, '
          'last_check_ok, monitor_running',
        )
        .single();
    return AdminBlockchainUptimeModel.fromJson(row);
  }

  @override
  Future<AdminBlockchainHealthModel> checkHealth() async {
    // The admin's own session JWT; the client adds the publishable key as
    // `apikey`. A token past its expiry is refreshed first, so the function
    // (verify_jwt on) doesn't answer 401 for it.
    var session = _client.auth.currentSession;
    if (session == null) {
      throw const AuthException('Not signed in', statusCode: '401');
    }
    if (session.isExpired) {
      session = (await _client.auth.refreshSession()).session ?? session;
    }
    final checkedAt = DateTime.now().toUtc();
    final watch = Stopwatch()..start();
    final data = await _client.functions
        .invoke(
          'blockchain-health',
          headers: {'Authorization': 'Bearer ${session.accessToken}'},
          body: const <String, dynamic>{},
        )
        .then<Object?>(
          (response) => response.data,
          // 502 with the usual answer: the network is unhealthy or
          // unreachable, a result. Anything else (401, 403, 500, a 502
          // without it) is an error for guardSupabaseCall.
          onError: (Object error, StackTrace stackTrace) {
            if (error is FunctionException &&
                error.status == 502 &&
                error.details is Map &&
                (error.details as Map)['check'] != null) {
              return error.details;
            }
            Error.throwWithStackTrace(error, stackTrace);
          },
        );
    watch.stop();
    return AdminBlockchainHealthModel.fromJson({
      ...Map<String, dynamic>.from(data as Map),
      'checked_at': checkedAt.toIso8601String(),
      'latency_ms': watch.elapsedMilliseconds,
    });
  }

  @override
  Future<void> resync(String projectId) async {
    await _client.rpc<void>(
      'admin_blockchain_resync',
      params: {'p_project_id': projectId},
    );
  }
}
