import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/utils/money.dart';
import 'package:watad/features/payments/client/domain/entities/client_sent_transfer.dart';
import 'package:watad/features/payments/client/domain/entities/client_transfer_status.dart';
import 'package:watad/features/payments/client/domain/usecases/client_get_project_transfers_use_case.dart';

part 'client_project_payments_event.dart';
part 'client_project_payments_state.dart';

/// «المدفوعات» of one of the client's projects (GRA-80): the bank transfers
/// they sent, where each stands (waiting for the contractor, received, or
/// rejected with the contractor's reason) and its receipt.
class ClientProjectPaymentsBloc
    extends Bloc<ClientProjectPaymentsEvent, ClientProjectPaymentsState> {
  ClientProjectPaymentsBloc(this._getTransfers)
    : super(const ClientProjectPaymentsState()) {
    on<ClientProjectPaymentsFetched>(_onFetched);
  }

  final ClientGetProjectTransfersUseCase _getTransfers;

  Future<void> _onFetched(
    ClientProjectPaymentsFetched event,
    Emitter<ClientProjectPaymentsState> emit,
  ) async {
    emit(
      state.copyWith(
        status: ClientProjectPaymentsStatus.loading,
        failure: () => null,
      ),
    );
    final result = await _getTransfers(event.projectId);
    switch (result) {
      case Success(:final data):
        emit(
          ClientProjectPaymentsState(
            status: ClientProjectPaymentsStatus.success,
            transfers: data,
          ),
        );
      case Failed(:final failure):
        emit(
          state.copyWith(
            status: ClientProjectPaymentsStatus.failure,
            failure: () => failure,
          ),
        );
    }
  }
}
