/// Where a bank transfer the client sent stands (GRA-80):
/// `bank_transfer_status` in the database.
enum ClientTransferStatus {
  /// Sent with its receipt; the contractor hasn't checked it yet.
  pending,

  /// The contractor received the money: the payment is paid.
  confirmed,

  /// The contractor didn't receive it, and said why. The task can be paid
  /// again.
  rejected,

  /// Withdrawn.
  cancelled,
}
