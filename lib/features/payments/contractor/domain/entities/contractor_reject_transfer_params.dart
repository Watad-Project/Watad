/// «رفض» on a bank transfer (GRA-80): which transfer, and why, in the
/// contractor's words. The client reads the reason.
class ContractorRejectTransferParams {
  const ContractorRejectTransferParams({
    required this.transferId,
    required this.reason,
  });

  final String transferId;
  final String reason;
}
