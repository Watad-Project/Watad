import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/utils/money.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_project_transfer.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_reject_transfer_params.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_transfer_status.dart';
import 'package:watad/features/payments/contractor/domain/usecases/contractor_confirm_transfer_use_case.dart';
import 'package:watad/features/payments/contractor/domain/usecases/contractor_get_project_transfers_use_case.dart';
import 'package:watad/features/payments/contractor/domain/usecases/contractor_reject_transfer_use_case.dart';

part 'contractor_project_payments_event.dart';
part 'contractor_project_payments_state.dart';

/// «المدفوعات» of one of the contractor's projects (GRA-80): the bank
/// transfers the client sent, with their receipts. A pending one is
/// confirmed or rejected with a reason; then the list is read again, so it
/// shows what the server stored.
class ContractorProjectPaymentsBloc
    extends
        Bloc<ContractorProjectPaymentsEvent, ContractorProjectPaymentsState> {
  ContractorProjectPaymentsBloc(
    this._getTransfers,
    this._confirmTransfer,
    this._rejectTransfer,
  ) : super(const ContractorProjectPaymentsState()) {
    on<ContractorProjectPaymentsFetched>(_onFetched);
    on<ContractorProjectPaymentsConfirmed>(_onConfirmed);
    on<ContractorProjectPaymentsRejected>(_onRejected);
  }

  final ContractorGetProjectTransfersUseCase _getTransfers;
  final ContractorConfirmTransferUseCase _confirmTransfer;
  final ContractorRejectTransferUseCase _rejectTransfer;

  Future<void> _onFetched(
    ContractorProjectPaymentsFetched event,
    Emitter<ContractorProjectPaymentsState> emit,
  ) async {
    emit(
      state.copyWith(
        status: ContractorProjectPaymentsStatus.loading,
        projectId: event.projectId,
        failure: () => null,
        message: () => null,
      ),
    );
    await _load(event.projectId, emit);
  }

  Future<void> _onConfirmed(
    ContractorProjectPaymentsConfirmed event,
    Emitter<ContractorProjectPaymentsState> emit,
  ) => _decide(
    event.transferId,
    () => _confirmTransfer(event.transferId),
    'payments.contractor.transfer_confirmed',
    emit,
  );

  Future<void> _onRejected(
    ContractorProjectPaymentsRejected event,
    Emitter<ContractorProjectPaymentsState> emit,
  ) => _decide(
    event.transferId,
    () => _rejectTransfer(
      ContractorRejectTransferParams(
        transferId: event.transferId,
        reason: event.reason,
      ),
    ),
    'payments.contractor.transfer_rejected',
    emit,
  );

  /// Sends one decision, then reads the transfers again: whether it worked
  /// or not, the list shows where each transfer stands now (someone may
  /// have decided it meanwhile, e.g. on another phone).
  Future<void> _decide(
    String transferId,
    Future<Result<void>> Function() send,
    String successKey,
    Emitter<ContractorProjectPaymentsState> emit,
  ) async {
    final projectId = state.projectId;
    if (projectId == null || state.decidingId != null) return;
    emit(state.copyWith(decidingId: () => transferId, message: () => null));
    final result = await send();
    final message = switch (result) {
      Success() => ContractorProjectPaymentsMessage(
        successKey,
        ContractorProjectPaymentsMessageKind.success,
      ),
      Failed(:final failure) => ContractorProjectPaymentsMessage(
        failure.messageKey,
        ContractorProjectPaymentsMessageKind.error,
      ),
    };
    await _load(projectId, emit);
    emit(state.copyWith(decidingId: () => null, message: () => message));
  }

  Future<void> _load(
    String projectId,
    Emitter<ContractorProjectPaymentsState> emit,
  ) async {
    final result = await _getTransfers(projectId);
    switch (result) {
      case Success(:final data):
        emit(
          state.copyWith(
            status: ContractorProjectPaymentsStatus.success,
            transfers: data,
            failure: () => null,
          ),
        );
      case Failed(:final failure):
        emit(
          state.copyWith(
            status: ContractorProjectPaymentsStatus.failure,
            failure: () => failure,
          ),
        );
    }
  }
}
