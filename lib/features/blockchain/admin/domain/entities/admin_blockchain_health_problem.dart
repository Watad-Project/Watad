/// Why the blockchain health check came back failed.
enum AdminBlockchainHealthProblem {
  /// The blockchain server couldn't be reached (or didn't answer in time).
  unreachable,

  /// It answered, but not with 200.
  badStatus,

  /// It answered 200, but says the network isn't healthy.
  unhealthy,
}
