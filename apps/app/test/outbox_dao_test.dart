import 'dart:convert';

import 'package:alrif_app/data/local/app_database.dart';
import 'package:alrif_app/data/sync/outbox_store.dart';
import 'package:alrif_shared/alrif_shared.dart' as shared;
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

/// Exercises the Drift outbox against a real in-memory SQLite database.
///
/// These tests assert the persistence contract in [OutboxStore]: an entry keeps
/// its idempotency key and payload across retries, terminal entries never come
/// back from [OutboxStore.due], and a conflict always surfaces for a human.
void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 1, 1, 12);

  setUp(() {
    db = AppDatabase.forTesting();
  });

  tearDown(() async {
    await db.close();
  });

  shared.OutboxEntry entry({
    String localId = 'local-1',
    String? idempotencyKey,
    Map<String, dynamic>? payload,
    DateTime? nextAttemptAt,
    int attempts = 0,
    shared.OutboxStatus status = shared.OutboxStatus.pending,
    int? baseVersion = 3,
  }) {
    return shared.OutboxEntry(
      localId: localId,
      idempotencyKey: idempotencyKey ?? 'dev_$localId',
      operation: 'apply_wir_patch',
      entity: 'wir',
      payload: payload ?? <String, dynamic>{'status': 'SUBMITTED'},
      createdAt: now.subtract(const Duration(minutes: 5)),
      nextAttemptAt: nextAttemptAt ?? now,
      attempts: attempts,
      status: status,
      baseVersion: baseVersion,
    );
  }

  Future<OutboxEntry> row(String id) {
    return (db.select(db.outboxEntries)..where((t) => t.id.equals(id)))
        .getSingle();
  }

  test('due returns only pending entries at or before now, oldest first',
      () async {
    await db.outboxDao.enqueue(entry(
      localId: 'older',
      nextAttemptAt: now.subtract(const Duration(minutes: 2)),
    ));
    await db.outboxDao.enqueue(entry(
      localId: 'newer',
      nextAttemptAt: now.subtract(const Duration(minutes: 1)),
    ));
    await db.outboxDao.enqueue(entry(
      localId: 'future',
      nextAttemptAt: now.add(const Duration(minutes: 1)),
    ));

    final due = await db.outboxDao.due(now: now);

    expect(due.map((e) => e.localId).toList(), ['older', 'newer']);
  });

  test('enqueue keeps the caller payload and is idempotent by local id',
      () async {
    await db.outboxDao.enqueue(entry(payload: <String, dynamic>{
      'status': 'SUBMITTED',
      'segments': [
        {'from': 0.0, 'to': 20.0, 'outcome': 'A'},
      ],
      'nested': {'ok': true},
    }));
    // Re-enqueueing the same local row updates it instead of duplicating it.
    await db.outboxDao
        .enqueue(entry(payload: <String, dynamic>{'status': 'DRAFT'}));

    final due = await db.outboxDao.due(now: now);

    expect(due, hasLength(1));
    expect(due.single.payload, {'status': 'DRAFT'});
    expect(due.single.idempotencyKey, 'dev_local-1');
    expect(due.single.baseVersion, 3);
  });

  test('markSending increments attempts and removes the entry from due',
      () async {
    await db.outboxDao.enqueue(entry());

    await db.outboxDao.markSending('local-1');

    final stored = await row('local-1');
    expect(stored.status, OutboxStatuses.sending);
    expect(stored.attempts, 1);
    expect(await db.outboxDao.due(now: now), isEmpty);
  });

  test('markApplied stores the server result without double counting attempts',
      () async {
    await db.outboxDao.enqueue(entry());
    await db.outboxDao.markSending('local-1');

    await db.outboxDao.markApplied(
      'local-1',
      OutboxApplyResult(
        status: 'applied',
        serverVersion: 7,
        raw: const <String, dynamic>{
          'status': 'applied',
          'server_version': 7,
          'extra': 'kept',
        },
      ),
    );

    final stored = await row('local-1');
    expect(stored.status, OutboxStatuses.synced);
    expect(stored.attempts, 1);
    expect(stored.serverVersion, 7);
    expect(stored.needsAttention, isFalse);
    expect(stored.appliedAt, isNotNull);
    expect(
      (jsonDecode(stored.serverResultJson!) as Map<String, dynamic>)['extra'],
      'kept',
    );
    expect(await db.outboxDao.due(now: now), isEmpty);
  });

  test('markFailure persists the policy result and keeps retryable items due',
      () async {
    await db.outboxDao.enqueue(entry());
    final retryAt = now.add(const Duration(seconds: 8));

    await db.outboxDao.markFailure(
      entry(attempts: 1, nextAttemptAt: retryAt)
          .copyWith(lastError: 'network down'),
      'network down',
      now: now,
    );

    final stored = await row('local-1');
    expect(stored.status, OutboxStatuses.pending);
    expect(stored.attempts, 1);
    expect(stored.lastError, 'network down');
    expect(stored.needsAttention, isFalse);
    expect(stored.nextAttemptAt.toUtc(), retryAt);

    expect(
      await db.outboxDao.due(now: retryAt.subtract(const Duration(seconds: 1))),
      isEmpty,
    );
    expect(
      (await db.outboxDao.due(now: retryAt)).map((e) => e.localId).toList(),
      ['local-1'],
    );
  });

  test('a conflict becomes needsAttention and is never retried', () async {
    await db.outboxDao.enqueue(entry());

    // The service already applied OutboxPolicy.onFailure and set the terminal
    // status; the DAO must persist it verbatim.
    final conflicted = entry(
      attempts: 1,
      status: shared.OutboxStatus.needsAttention,
      nextAttemptAt: now,
    ).copyWith(lastError: 'server version 4, base 3');
    await db.outboxDao.markFailure(
      conflicted,
      'server version 4, base 3',
      conflict: true,
      now: now,
    );

    final stored = await row('local-1');
    expect(stored.status, OutboxStatuses.needsAttention);
    expect(stored.needsAttention, isTrue);
    expect(stored.attempts, 1);

    expect(
        await db.outboxDao.due(now: now.add(const Duration(days: 1))), isEmpty);
    final attention = await db.outboxDao.listNeedsAttention();
    expect(attention.map((e) => e.localId).toList(), ['local-1']);
    expect(attention.single.payload, {'status': 'SUBMITTED'});
  });

  test('watchCounts reports every status, including empty buckets', () async {
    await db.outboxDao.enqueue(entry(localId: 'sending'));
    await db.outboxDao.enqueue(entry(localId: 'synced'));
    await db.outboxDao.enqueue(entry(localId: 'attention'));

    await db.outboxDao.markSending('sending');
    await db.outboxDao.markApplied(
      'synced',
      const OutboxApplyResult(status: 'applied', serverVersion: 2),
    );
    await db.outboxDao.markFailure(
      entry(
        localId: 'attention',
        attempts: 1,
        status: shared.OutboxStatus.needsAttention,
      ),
      'max attempts',
      conflict: true,
      now: now,
    );

    final counts = await db.outboxDao.watchCounts().first;

    expect(counts[shared.OutboxStatus.sending], 1);
    expect(counts[shared.OutboxStatus.synced], 1);
    expect(counts[shared.OutboxStatus.needsAttention], 1);
    expect(counts[shared.OutboxStatus.pending], 0);
    expect(counts.keys, containsAll(shared.OutboxStatus.values));
  });

  test('watchNeedsAttention streams only unresolved rows', () async {
    await db.outboxDao.enqueue(entry(localId: 'pending'));
    await db.outboxDao.enqueue(
      entry(
        localId: 'attention',
        status: shared.OutboxStatus.needsAttention,
      ).copyWith(lastError: 'server conflict'),
    );

    final rows = await db.outboxDao.watchNeedsAttention().first;

    expect(rows.map((row) => row.id).toList(), ['attention']);
    expect(rows.single.needsAttention, isTrue);
    expect(rows.single.lastError, 'server conflict');
  });

  test('retryNow resets scheduling but keeps the idempotency key and payload',
      () async {
    await db.outboxDao.enqueue(
      entry(
        localId: 'retry-me',
        attempts: 6,
        status: shared.OutboxStatus.needsAttention,
      ).copyWith(lastError: 'kept for audit'),
    );

    await db.outboxDao.retryNow('retry-me');

    final stored = await row('retry-me');
    expect(stored.status, OutboxStatuses.pending);
    expect(stored.attempts, 0);
    expect(stored.needsAttention, isFalse);
    expect(stored.lastError, isNull);
    expect(stored.idempotencyKey, 'dev_retry-me');
    expect(jsonDecode(stored.payloadJson), {'status': 'SUBMITTED'});
    expect(await db.outboxDao.listNeedsAttention(), isEmpty);
    final due = await db.outboxDao.due(
      now: DateTime.now().toUtc().add(const Duration(seconds: 1)),
    );
    expect(due.map((e) => e.localId).toList(), ['retry-me']);
  });

  test('discard deletes the row and reports the affected count', () async {
    await db.outboxDao.enqueue(entry(localId: 'discard-me'));

    expect(await db.outboxDao.discard('discard-me'), 1);
    expect(await db.outboxDao.discard('discard-me'), 0);

    final rows = await (db.select(db.outboxEntries)
          ..where((t) => t.id.equals('discard-me')))
        .get();
    expect(rows, isEmpty);
  });

  test('clearSynced removes only synced rows older than the cutoff', () async {
    await db.outboxDao.enqueue(
        entry(localId: 'old-synced', status: shared.OutboxStatus.synced));
    await db.outboxDao.enqueue(
        entry(localId: 'new-synced', status: shared.OutboxStatus.synced));
    await db.outboxDao.enqueue(entry(localId: 'pending'));

    final cutoff = now;
    await (db.update(db.outboxEntries)..where((t) => t.id.equals('old-synced')))
        .write(OutboxEntriesCompanion(
      updatedAt: Value(cutoff.subtract(const Duration(hours: 1))),
    ));
    await (db.update(db.outboxEntries)..where((t) => t.id.equals('new-synced')))
        .write(OutboxEntriesCompanion(
      updatedAt: Value(cutoff.add(const Duration(hours: 1))),
    ));

    final removed = await db.outboxDao.clearSynced(cutoff: cutoff);

    expect(removed, 1);
    final ids =
        (await db.select(db.outboxEntries).get()).map((row) => row.id).toSet();
    expect(ids, {'new-synced', 'pending'});
  });
}
