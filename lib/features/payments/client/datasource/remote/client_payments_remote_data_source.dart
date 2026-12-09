import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:watad/core/supabase/app_storage_upload.dart';
import 'package:watad/features/payments/client/datasource/models/client_bank_details_model.dart';
import 'package:watad/features/payments/client/datasource/models/client_payment_task_model.dart';
import 'package:watad/features/payments/client/datasource/models/client_sent_transfer_model.dart';
import 'package:watad/features/payments/client/domain/entities/client_receipt.dart';

abstract interface class ClientPaymentsRemoteDataSource {
  /// The tasks of a project with their payment stages (`v_project_tasks`,
  /// `my_role = 'owner'`), by start date (tasks without one last), then by
  /// when they were added.
  Future<List<ClientPaymentTaskModel>> getTasks(String projectId);

  /// The same, for the tasks with [taskIds] only.
  Future<List<ClientPaymentTaskModel>> getTasksByIds(
    String projectId,
    List<String> taskIds,
  );

  /// The bank account of the project's contractor
  /// (`v_contractor_bank_details` for `v_my_projects.taker_id`), or null
  /// when they haven't added it.
  Future<ClientBankDetailsModel?> getBankDetails(String projectId);

  /// Uploads [receipt] to `bank-transfer-receipts/<paymentId>/<new name>`,
  /// then submits it (`submit_bank_transfer`); returns the transfer's id.
  Future<String> submitBankTransfer(String paymentId, ClientReceipt receipt);

  /// The client's rows of `v_bank_transfers` (`my_role = 'payer'`) for
  /// [projectId], newest first, each with its payment's description
  /// (`v_project_payments`) and a signed link to its receipt in
  /// `bank-transfer-receipts`.
  Future<List<ClientSentTransferModel>> getProjectTransfers(String projectId);
}

class ClientPaymentsRemoteDataSourceImpl
    implements ClientPaymentsRemoteDataSource {
  const ClientPaymentsRemoteDataSourceImpl(this._client);

  final SupabaseClient _client;

  static const String _payerRole = 'payer';

  /// How long a receipt's link works.
  static const int _signedUrlSeconds = 60 * 60;

  static const String _taskColumns =
      'id, title, amount, status, payment_id, payment_status';

  @override
  Future<List<ClientPaymentTaskModel>> getTasks(String projectId) async {
    final rows = await _client
        .from('v_project_tasks')
        .select(_taskColumns)
        .eq('project_id', projectId)
        .eq('my_role', 'owner')
        // Postgrest sorts descending unless asked; empty start dates last.
        .order('start_date', ascending: true)
        .order('created_at', ascending: true);
    return rows.map(ClientPaymentTaskModel.fromJson).toList();
  }

  @override
  Future<List<ClientPaymentTaskModel>> getTasksByIds(
    String projectId,
    List<String> taskIds,
  ) async {
    final rows = await _client
        .from('v_project_tasks')
        .select(_taskColumns)
        .eq('project_id', projectId)
        .eq('my_role', 'owner')
        .inFilter('id', taskIds)
        .order('start_date', ascending: true)
        .order('created_at', ascending: true);
    return rows.map(ClientPaymentTaskModel.fromJson).toList();
  }

  @override
  Future<ClientBankDetailsModel?> getBankDetails(String projectId) async {
    final project = await _client
        .from('v_my_projects')
        .select('taker_id')
        .eq('id', projectId)
        .eq('my_role', 'owner')
        .single();
    final takerId = project['taker_id'] as String?;
    if (takerId == null) return null;
    final row = await _client
        .from('v_contractor_bank_details')
        .select('beneficiary_name, bank_name, iban')
        .eq('contractor_id', takerId)
        .maybeSingle();
    return row == null ? null : ClientBankDetailsModel.fromJson(row);
  }

  @override
  Future<String> submitBankTransfer(
    String paymentId,
    ClientReceipt receipt,
  ) async {
    // A new name for every upload: the bucket never replaces a file, and the
    // picked file's name may hold spaces or Arabic letters, which the path
    // rule of `bank_transfers.storage_path` refuses.
    final path = await AppStorageUpload.upload(
      _client.storage.from('bank-transfer-receipts'),
      folder: paymentId,
      bytes: receipt.bytes,
      fileName: receipt.name,
      types: AppUploadType.documents,
    );
    return _client.rpc<String>(
      'submit_bank_transfer',
      params: {'p_payment_id': paymentId, 'p_storage_path': path},
    );
  }

  @override
  Future<List<ClientSentTransferModel>> getProjectTransfers(
    String projectId,
  ) async {
    final List<Map<String, dynamic>> rows = await _client
        .from('v_bank_transfers')
        .select(
          'id, payment_id, stage_number, amount, storage_path, '
          'bank_reference, status, rejection_reason, decided_at, created_at',
        )
        .eq('project_id', projectId)
        .eq('my_role', _payerRole)
        .order('created_at', ascending: false);
    if (rows.isEmpty) return const [];

    // The task each payment is for: its description.
    final List<Map<String, dynamic>> payments = await _client
        .from('v_project_payments')
        .select('id, description')
        .eq('project_id', projectId)
        .eq('my_role', _payerRole);
    final descriptions = {
      for (final payment in payments)
        payment['id'] as String: payment['description'] as String?,
    };

    // The receipts are private: each gets a short-lived signed link.
    final paths = [for (final row in rows) row['storage_path'] as String];
    final urls = <String, String>{};
    final signed = await _client.storage
        .from('bank-transfer-receipts')
        .createSignedUrlsResult(paths, _signedUrlSeconds);
    for (final url in signed) {
      // A file that isn't there shows as a missing receipt, not an error.
      if (url case SignedUrlSuccess(:final path, :final signedUrl)) {
        urls[path] = signedUrl;
      }
    }

    return [
      for (final row in rows)
        ClientSentTransferModel.fromJson({
          ...row,
          'description': descriptions[row['payment_id']],
          'receipt_url': urls[row['storage_path']],
        }),
    ];
  }
}
