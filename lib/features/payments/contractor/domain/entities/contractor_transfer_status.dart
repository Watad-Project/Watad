/// Where a client's bank transfer stands for the contractor (GRA-80):
/// `bank_transfer_status` in the database.
enum ContractorTransferStatus {
  /// Sent with its receipt; the contractor hasn't decided yet.
  pending,

  /// The contractor received the money: the payment is paid.
  confirmed,

  /// The contractor didn't receive it, with a reason the client reads.
  rejected,

  /// The client withdrew it.
  cancelled,
}
