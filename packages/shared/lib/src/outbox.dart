/// Offline outbox policy shared by the Flutter client and tests.
///
/// The server deduplicates writes by `idempotency_key`; this library only
/// decides when to retry and when a human must resolve a conflict.
library;

import 'dart:math' as math;

enum OutboxStatus { pending, sending, synced, needsAttention }

enum SyncDecision { retry, synced, attention }

class OutboxEntry {
  const OutboxEntry({
    required this.localId,
    required this.idempotencyKey,
    required this.operation,
    required this.entity,
    required this.payload,
    required this.createdAt,
    required this.nextAttemptAt,
    this.attempts = 0,
    this.status = OutboxStatus.pending,
    this.lastError,
    this.baseVersion,
  });

  final String localId;
  final String idempotencyKey;
  final String operation;
  final String entity;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final DateTime nextAttemptAt;
  final int attempts;
  final OutboxStatus status;
  final String? lastError;

  /// Optimistic-concurrency version captured when the user acted.
  final int? baseVersion;

  bool get isTerminal =>
      status == OutboxStatus.synced || status == OutboxStatus.needsAttention;

  OutboxEntry copyWith({
    DateTime? nextAttemptAt,
    int? attempts,
    OutboxStatus? status,
    String? lastError,
  }) =>
      OutboxEntry(
        localId: localId,
        idempotencyKey: idempotencyKey,
        operation: operation,
        entity: entity,
        payload: payload,
        createdAt: createdAt,
        nextAttemptAt: nextAttemptAt ?? this.nextAttemptAt,
        attempts: attempts ?? this.attempts,
        status: status ?? this.status,
        lastError: lastError ?? this.lastError,
        baseVersion: baseVersion,
      );
}

/// Deterministic key generated once, before the first attempt, and reused for
/// every retry. Includes the device to avoid collisions between devices.
String buildIdempotencyKey(String deviceId, String localId) {
  final cleanDevice = deviceId
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-')
      .replaceAll(RegExp('-+'), '-');
  final cleanLocal = localId
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-')
      .replaceAll(RegExp('-+'), '-');
  if (cleanDevice.isEmpty || cleanLocal.isEmpty) {
    throw ArgumentError('deviceId and localId must be non-empty');
  }
  final key = '${cleanDevice.take(48)}_${cleanLocal.take(64)}';
  return key;
}

extension on String {
  String take(int n) => length <= n ? this : substring(0, n);
}

class OutboxPolicy {
  const OutboxPolicy({
    this.maxAttempts = 8,
    this.baseDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(minutes: 15),
    this.jitterRatio = 0.2,
  });

  final int maxAttempts;
  final Duration baseDelay;
  final Duration maxDelay;

  /// Full-jitter band around the exponential delay (0..1).
  final double jitterRatio;

  /// Delay before attempt number [attempt] (0-based).
  ///
  /// A deterministic [jitterFraction] in `[-1, 1]` can be supplied by tests.
  Duration delayFor(int attempt, {double? jitterFraction, math.Random? random}) {
    if (attempt < 0) throw RangeError.range(attempt, 0, null, 'attempt');
    final rawMs = baseDelay.inMilliseconds * math.pow(2, attempt).toDouble();
    final capped = math.min(rawMs, maxDelay.inMilliseconds.toDouble());
    final fraction = jitterFraction ??
        ((random ?? math.Random()).nextDouble() * 2 - 1);
    final jittered = capped * (1 + fraction.clamp(-1.0, 1.0) * jitterRatio);
    return Duration(milliseconds: jittered.round().clamp(0, maxDelay.inMilliseconds));
  }

  bool canRetry(int attempts) => attempts < maxAttempts;

  /// Applies a failed attempt. Conflicts always need a human; retryable
  /// failures stop after [maxAttempts].
  OutboxEntry onFailure(
    OutboxEntry entry,
    String error, {
    required bool conflict,
    DateTime? now,
    double? jitterFraction,
  }) {
    final attempts = entry.attempts + 1;
    final timestamp = now ?? DateTime.now().toUtc();
    if (conflict) {
      return entry.copyWith(
        attempts: attempts,
        status: OutboxStatus.needsAttention,
        lastError: error,
        nextAttemptAt: timestamp,
      );
    }
    if (!canRetry(attempts)) {
      return entry.copyWith(
        attempts: attempts,
        status: OutboxStatus.needsAttention,
        lastError: 'توقف بعد $attempts محاولات: $error',
        nextAttemptAt: timestamp,
      );
    }
    return entry.copyWith(
      attempts: attempts,
      status: OutboxStatus.pending,
      lastError: error,
      nextAttemptAt: timestamp.add(delayFor(entry.attempts, jitterFraction: jitterFraction)),
    );
  }
}

class SyncResponse {
  const SyncResponse({
    required this.statusCode,
    this.conflict = false,
    this.serverVersion,
    this.message,
  });

  final int statusCode;
  final bool conflict;
  final int? serverVersion;
  final String? message;
}

/// Server-authoritative classification: conflicts are never retried silently.
SyncDecision classifySyncResponse(SyncResponse response) {
  if (response.conflict || response.statusCode == 409 || response.statusCode == 412) {
    return SyncDecision.attention;
  }
  if (response.statusCode >= 200 && response.statusCode < 300) {
    return SyncDecision.synced;
  }
  if (response.statusCode == 408 ||
      response.statusCode == 425 ||
      response.statusCode == 429 ||
      response.statusCode >= 500) {
    return SyncDecision.retry;
  }
  return SyncDecision.attention;
}

/// A decision write is applied only when the server version matches the one the
/// reviewer saw. Everything else becomes visible "needs attention".
bool canApplyDecision({required int baseVersion, required int serverVersion}) =>
    baseVersion == serverVersion;
