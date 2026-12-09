/// One node of the blockchain network, from the health check.
class AdminBlockchainNode {
  const AdminBlockchainNode({required this.name, required this.status});

  /// The node's name, e.g. `orderer` or `peer0.platform`.
  final String name;

  /// What the node reports, e.g. `up`; shown as it is.
  final String status;
}
