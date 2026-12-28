/// Reasons a source can fail, so the interface can name the cause (CPT-09).
enum SourceFailureKind {
  invalidCredentials,
  unreachable,
  expired,
  invalidList,
  timeout,
  unknown,
}

class SourceFailure implements Exception {
  const SourceFailure(this.kind, [this.detail]);

  final SourceFailureKind kind;

  /// Technical detail for logs. Never contains credentials (SEC-02).
  final String? detail;

  @override
  String toString() => 'SourceFailure($kind${detail == null ? '' : ': $detail'})';
}
