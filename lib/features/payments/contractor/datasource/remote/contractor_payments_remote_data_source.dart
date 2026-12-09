import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:watad/features/payments/contractor/datasource/models/contractor_bank_details_model.dart';
import 'package:watad/features/payments/contractor/datasource/models/contractor_project_transfer_model.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_bank_details.dart';

abstract interface class ContractorPaymentsRemoteDataSource {
  /// The signed-in contractor's row of `v_contractor_bank_details`
  /// (`is_mine`), or null when they haven't added their bank details.
  Future<ContractorBankDetailsModel?> getMyBankDetails();

  /// Inserts [details] into `contractor_bank_details`. `user_id` isn't sent:
  /// the table takes it from the session (`default auth.uid()`).
  Future<void> addBankDetails(ContractorBankDetails details);

  /// Updates the signed-in contractor's row of `contractor_bank_details`.
  Future<void> updateBankDetails(ContractorBankDetails details);

  /// The contractor's rows of `v_bank_transfers` (`my_role = 'payee'`) for
  /// [projectId], newest first, each with its payment's description
  /// (`v_project_payments`) and a signed link to its receipt in
  /// `bank-transfer-receipts`.
  Future<List<ContractorProjectTransferModel>> getProjectTransfers(
    String projectId,
  );

  /// `confirm_bank_transfer(p_transfer_id)`.
  Future<void> confirmTransfer(String transferId);

  /// `reject_bank_transfer(p_transfer_id, p_reason)`.
  Future<void> rejectTransfer(String transferId, String reason);
}

class ContractorPaymentsRemoteDataSourceImpl
    implements ContractorPaymentsRemoteDataSource {
  const ContractorPaymentsRemoteDataSourceImpl(this._client);

  final SupabaseClient _client;

  static const String _payeeRole = 'payee';

  /// How long a receipt's link works: long enough to read it, short enough
  /// that a link that leaves the app soon stops opening.
  static const int _signedUrlSeconds = 60 * 60;

  @override
  Future<ContractorBankDetailsModel?> getMyBankDetails() async {
    final row = await _client
        .from('v_contractor_bank_details')
        .select('beneficiary_name, bank_name, iban')
        .eq('is_mine', true)
        .maybeSingle();
    return row == null ? null : ContractorBankDetailsModel.fromJson(row);
  }

  @override
  Future<void> addBankDetails(ContractorBankDetails details) async {
    // Only the INSERT columns of ARCHITECTURE.md §3a.
    await _client.from('contractor_bank_details').insert({
      'beneficiary_name': details.beneficiaryName,
      'bank_name': details.bankName,
      'iban': details.iban,
    });
  }

  @override
  Future<void> updateBankDetails(ContractorBankDetails details) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthException('User not authenticated');
    }
    // Only the UPDATE columns of ARCHITECTURE.md §3a.
    await _client
        .from('contractor_bank_details')
        .update({
          'beneficiary_name': details.beneficiaryName,
          'bank_name': details.bankName,
          'iban': details.iban,
        })
        .eq('user_id', userId);
  }

  @override
  Future<List<ContractorProjectTransferModel>> getProjectTransfers(
    String projectId,
  ) async {
    final List<Map<String, dynamic>> rows = await _client
        .from('v_bank_transfers')
        .select(
          'id, payment_id, stage_number, amount, storage_path, '
          'bank_reference, status, rejection_reason, decided_at, created_at',
        )
        .eq('project_id', projectId)
        .eq('my_role', _payeeRole)
        .order('created_at', ascending: false);
    if (rows.isEmpty) return const [];

    // The task each payment is for: its description.
    final List<Map<String, dynamic>> payments = await _client
        .from('v_project_payments')
        .select('id, description')
        .eq('project_id', projectId)
        .eq('my_role', _payeeRole);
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
        ContractorProjectTransferModel.fromJson({
          ...row,
          'description': descriptions[row['payment_id']],
          'receipt_url': urls[row['storage_path']],
        }),
    ];
  }

  @override
  Future<void> confirmTransfer(String transferId) async {
    await _client.rpc<void>(
      'confirm_bank_transfer',
      params: {'p_transfer_id': transferId},
    );
  }

  @override
  Future<void> rejectTransfer(String transferId, String reason) async {
    await _client.rpc<void>(
      'reject_bank_transfer',
      params: {'p_transfer_id': transferId, 'p_reason': reason},
    );
  }
}
