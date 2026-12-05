import 'package:drift/drift.dart';

/// Fallback used on platforms that are neither native nor web (should not
/// happen in practice). Keeps the conditional import resolvable.
QueryExecutor openConnection() {
  throw UnsupportedError(
      'No Drift connection implementation for this platform.');
}

/// In-memory executor for tests on unsupported platforms.
QueryExecutor openConnectionInMemory() => throw UnsupportedError(
      'No in-memory Drift implementation for this platform.',
    );
