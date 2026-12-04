import 'package:alrif_shared/alrif_shared.dart';
import 'package:test/test.dart';

OutboxEntry entry({int attempts = 0}) => OutboxEntry(
      localId: 'local-1',
      idempotencyKey: buildIdempotencyKey('dev 1', 'local/1'),
      operation: 'submitWir',
      entity: 'wirs',
      payload: const {'id': 'w1'},
      createdAt: DateTime.utc(2026, 12, 4),
      nextAttemptAt: DateTime.utc(2026, 12, 4),
      attempts: attempts,
      baseVersion: 3,
    );

void main() {
  group('idempotency key', () {
    test('is stable across retries', () {
      final first = buildIdempotencyKey('device-1', 'local-1');
      final second = buildIdempotencyKey('device-1', 'local-1');
      expect(first, second);
    });

    test('is URL-safe and device-scoped', () {
      final key = buildIdempotencyKey('dev 1/ع', 'local/1');
      expect(key, 'dev-1-_local-1');
      expect(buildIdempotencyKey('other', 'local/1'), isNot(key));
    });

    test('rejects empty parts', () {
      expect(() => buildIdempotencyKey('', 'x'), throwsArgumentError);
      expect(() => buildIdempotencyKey('d', '  '), throwsArgumentError);
    });
  });

  group('backoff', () {
    const policy = OutboxPolicy();

    test('doubles from two seconds with no jitter', () {
      expect(policy.delayFor(0, jitterFraction: 0), const Duration(seconds: 2));
      expect(policy.delayFor(1, jitterFraction: 0), const Duration(seconds: 4));
      expect(policy.delayFor(2, jitterFraction: 0), const Duration(seconds: 8));
      expect(policy.delayFor(3, jitterFraction: 0), const Duration(seconds: 16));
    });

    test('caps at fifteen minutes', () {
      expect(policy.delayFor(30, jitterFraction: 0), const Duration(minutes: 15));
    });

    test('applies a bounded jitter band', () {
      expect(policy.delayFor(0, jitterFraction: 0.5), const Duration(milliseconds: 2200));
      expect(policy.delayFor(0, jitterFraction: -0.5), const Duration(milliseconds: 1800));
    });
  });

  group('failure handling', () {
    const policy = OutboxPolicy(maxAttempts: 2);
    final now = DateTime.utc(2026, 12, 4, 12);

    test('retries with a future attempt time', () {
      final updated = policy.onFailure(entry(), 'offline',
          conflict: false, now: now, jitterFraction: 0);
      expect(updated.attempts, 1);
      expect(updated.status, OutboxStatus.pending);
      expect(updated.nextAttemptAt, now.add(const Duration(seconds: 2)));
    });

    test('stops after max attempts and needs attention', () {
      final updated = policy.onFailure(entry(attempts: 1), 'offline',
          conflict: false, now: now, jitterFraction: 0);
      expect(updated.attempts, 2);
      expect(updated.status, OutboxStatus.needsAttention);
    });

    test('conflicts always need attention, never silent overwrite', () {
      final updated = policy.onFailure(entry(), 'version mismatch',
          conflict: true, now: now);
      expect(updated.status, OutboxStatus.needsAttention);
      expect(updated.nextAttemptAt, now);
    });
  });

  group('server-authoritative responses', () {
    test('classifies success, retryable and conflict responses', () {
      expect(classifySyncResponse(const SyncResponse(statusCode: 201)),
          SyncDecision.synced);
      expect(classifySyncResponse(const SyncResponse(statusCode: 503)),
          SyncDecision.retry);
      expect(classifySyncResponse(const SyncResponse(statusCode: 429)),
          SyncDecision.retry);
      expect(classifySyncResponse(const SyncResponse(statusCode: 400)),
          SyncDecision.attention);
      expect(classifySyncResponse(const SyncResponse(statusCode: 200, conflict: true)),
          SyncDecision.attention);
    });

    test('decision requires the expected server version', () {
      expect(canApplyDecision(baseVersion: 3, serverVersion: 3), isTrue);
      expect(canApplyDecision(baseVersion: 3, serverVersion: 4), isFalse);
    });
  });
}
