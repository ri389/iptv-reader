import 'sources/content_rules.dart' show maskUrl;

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

/// One line for logs and support, with every credential masked (SEC-02).
String describeError(Object error) {
  final text = error is SourceFailure ? error.toString() : '${error.runtimeType}: ${maskUrl(error.toString())}';
  return text.length > 300 ? '${text.substring(0, 300)}…' : text;
}

/// Short reference shown next to "unexpected error", so a user can report it.
String? errorCode(Object error) => switch (error) {
      SourceFailure(kind: SourceFailureKind.unknown, :final detail) => detail,
      SourceFailure() => null,
      _ => '${error.runtimeType}',
    };
