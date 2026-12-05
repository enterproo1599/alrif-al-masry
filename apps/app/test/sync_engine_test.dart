import 'package:alrif_app/data/local/app_database.dart';
import 'package:alrif_app/data/sync/outbox_store.dart';
import 'package:alrif_app/data/sync/sync_engine.dart';
import 'package:alrif_shared/alrif_shared.dart' as shared;
import 'package:flutter_test/flutter_test.dart';

class _Call {
  _Call({
    required this.idempotencyKey,
    required this.wirId,
    required this.expectedVersion,
    required this.patch,
  });

  final String idempotencyKey;
  final String wirId;
  final int expectedVersion;
  final Map<String, dynamic> patch;
}

class _FakeRemote implements SyncRemote {
  final List<_Call> calls = <_Call>[];
  final List<String> cursorCalls = <String>[];
  final List<String> fetchCalls = <String>[];
  List<SyncDelta> deltas = const <SyncDelta>[];
  Future<OutboxApplyResult> Function(_Call call)? onApply;

  @override
  Future<OutboxApplyResult> applyPatch({
    required String idempotencyKey,
    required String wirId,
    required int expectedVersion,
    required Map<String, dynamic> patch,
  }) {
    final call = _Call(
      idempotencyKey: idempotencyKey,
      wirId: wirId,
      expectedVersion: expectedVersion,
      patch: patch,
    );
    calls.add(call);
    final handler = onApply;
    if (handler == null) {
      return Future.value(
        const OutboxApplyResult(status: 'applied', serverVersion: 2),
      );
    }
    return handler(call);
  }

  @override
  Future<OutboxApplyResult> applyLifecycle({
    required String operation,
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  }) async {
    // Not used in these tests; returning a conflict avoids accidental calls.
    return const OutboxApplyResult(
      status: 'conflict',
      serverVersion: 1,
      expectedVersion: 1,
      message: 'lifecycle not implemented in fake',
    );
  }

  @override
  Future<List<SyncDelta>> fetchDelta({
    required String projectId,
    required int sinceSeq,
    int limit = 500,
  }) async {
    fetchCalls.add('$projectId:$sinceSeq:$limit');
    return deltas;
  }

  @override
  Future<int> advanceCursor({
    required String projectId,
    required int lastSeq,
  }) async {
    cursorCalls.add('$projectId:$lastSeq');
    return lastSeq;
  }
}

void main() {
  late AppDatabase db;
  late _FakeRemote remote;
  late DateTime clockNow;
  final start = DateTime.utc(2026, 1, 1, 12);

  SyncEngine engine({
    shared.OutboxPolicy policy = const shared.OutboxPolicy(),
  }) {
    return SyncEngine(
      store: db.outboxDao,
      remote: remote,
      policy: policy,
      clock: () => clockNow,
    );
  }

  Future<void> enqueuePatch(
    String localId, {
    int baseVersion = 4,
    Map<String, dynamic>? patch,
  }) {
    return db.outboxDao.enqueue(buildWirPatchEntry(
      localId: localId,
      deviceId: 'device-1',
      wirId: 'wir-1',
      baseVersion: baseVersion,
      patch: patch ?? <String, dynamic>{'inspection_description': 'تم الفحص'},
      now: start,
    ));
  }

  Future<OutboxEntry> row(String id) {
    return (db.select(db.outboxEntries)..where((t) => t.id.equals(id)))
        .getSingle();
  }

  setUp(() {
    db = AppDatabase.forTesting();
    remote = _FakeRemote();
    clockNow = start;
  });

  tearDown(() async {
    await db.close();
  });

  test('drain sends a WIR patch and persists the applied server version',
      () async {
    remote.onApply = (_) async =>
        const OutboxApplyResult(status: 'applied', serverVersion: 5);
    await enqueuePatch('local-1');

    final result = await engine().drain();

    expect(result.sent, 1);
    expect(result.applied, 1);
    expect(result.retried, 0);
    expect(result.conflicts, 0);
    expect(result.clean, isTrue);

    expect(remote.calls, hasLength(1));
    final call = remote.calls.single;
    expect(call.idempotencyKey, 'device-1_local-1');
    expect(call.wirId, 'wir-1');
    expect(call.expectedVersion, 4);
    expect(call.patch, {'inspection_description': 'تم الفحص'});

    final stored = await row('local-1');
    expect(stored.status, OutboxStatuses.synced);
    expect(stored.serverVersion, 5);
  });

  test('a transport failure is retried with backoff and stays visible',
      () async {
    remote.onApply = (_) async => throw Exception('offline');
    await enqueuePatch('local-1');

    final result = await engine().drain();

    expect(result.retried, 1);
    expect(result.applied, 0);
    expect(result.conflicts, 0);

    final stored = await row('local-1');
    expect(stored.status, OutboxStatuses.pending);
    expect(stored.attempts, 1);
    expect(stored.lastError, contains('offline'));
    expect(stored.nextAttemptAt.toUtc().isAfter(start), isTrue);
    // Not due again until the backoff elapses.
    expect(await db.outboxDao.due(now: start), isEmpty);
    expect(
      (await db.outboxDao.due(now: stored.nextAttemptAt.toUtc()))
          .map((e) => e.localId),
      ['local-1'],
    );
  });

  test('a server conflict becomes needsAttention and is never retried',
      () async {
    remote.onApply = (_) async => const OutboxApplyResult(
          status: 'conflict',
          serverVersion: 6,
          expectedVersion: 4,
        );
    await enqueuePatch('local-1');

    final result = await engine().drain();

    expect(result.conflicts, 1);
    expect(result.applied, 0);

    final stored = await row('local-1');
    expect(stored.status, OutboxStatuses.needsAttention);
    expect(stored.needsAttention, isTrue);
    expect(stored.lastError, contains('conflicts with base 4'));

    expect(await db.outboxDao.due(now: clockNow.add(const Duration(days: 1))),
        isEmpty);
    expect(
      (await db.outboxDao.listNeedsAttention()).map((e) => e.localId),
      ['local-1'],
    );
  });

  test('retries stop after maxAttempts and surface for a human', () async {
    remote.onApply = (_) async => throw Exception('still offline');
    await enqueuePatch('local-1');
    final sync = engine(
      policy: const shared.OutboxPolicy(
        maxAttempts: 2,
        baseDelay: Duration(seconds: 2),
      ),
    );

    final first = await sync.drain();
    expect(first.retried, 1);
    expect((await row('local-1')).status, OutboxStatuses.pending);

    clockNow = start.add(const Duration(seconds: 5));
    final second = await sync.drain();
    expect(second.retried, 0);
    expect(second.conflicts, 1);

    final stored = await row('local-1');
    expect(stored.status, OutboxStatuses.needsAttention);
    expect(stored.attempts, 2);
    expect(stored.lastError, contains('توقف بعد 2'));
  });

  test('an unsupported operation fails locally without calling the server',
      () async {
    await db.outboxDao.enqueue(shared.OutboxEntry(
      localId: 'other-1',
      idempotencyKey: 'device-1_other-1',
      operation: 'create_station',
      entity: 'stations',
      payload: const <String, dynamic>{'name': 'station'},
      createdAt: start,
      nextAttemptAt: start,
    ));

    final result = await engine().drain();

    expect(remote.calls, isEmpty);
    expect(result.conflicts, 1);
    final stored = await row('other-1');
    expect(stored.status, OutboxStatuses.needsAttention);
    expect(stored.lastError, contains('Unsupported or malformed'));
  });

  test('pull applies every delta in order before advancing the cursor',
      () async {
    remote.deltas = const [
      SyncDelta(seq: 11, entity: 'wirs', entityId: 'w1', op: 'UPDATE'),
      SyncDelta(seq: 12, entity: 'roads', entityId: 'r1', op: 'UPDATE'),
    ];
    final applied = <int>[];

    final result = await engine().pull(
      projectId: 'p1',
      sinceSeq: 10,
      apply: (delta) async => applied.add(delta.seq),
    );

    expect(applied, [11, 12]);
    expect(result.fetched, 2);
    expect(result.applied, 2);
    expect(result.cursor, 12);
    expect(remote.fetchCalls.single, 'p1:10:500');
    expect(remote.cursorCalls.single, 'p1:12');
  });

  test('a failing applier leaves the cursor untouched for a safe replay',
      () async {
    remote.deltas = const [
      SyncDelta(seq: 11, entity: 'wirs', entityId: 'w1', op: 'UPDATE'),
      SyncDelta(seq: 12, entity: 'wirs', entityId: 'w2', op: 'UPDATE'),
    ];

    await expectLater(
      engine().pull(
        projectId: 'p1',
        sinceSeq: 10,
        apply: (delta) async {
          if (delta.seq == 12) throw StateError('bad payload');
        },
      ),
      throwsA(isA<StateError>()),
    );

    expect(remote.cursorCalls, isEmpty);
  });

  test('pull with an empty page keeps the existing cursor', () async {
    final result =
        await engine().pull(projectId: 'p1', sinceSeq: 33, apply: (_) async {});

    expect(result.fetched, 0);
    expect(result.cursor, 33);
    expect(remote.cursorCalls, isEmpty);
  });

  test('buildWirPatchEntry rejects empty, malformed and unsupported patches',
      () {
    expect(
      () => buildWirPatchEntry(
        localId: 'l1',
        deviceId: 'd1',
        wirId: 'w1',
        baseVersion: 1,
        patch: const <String, dynamic>{},
      ),
      throwsArgumentError,
    );
    expect(
      () => buildWirPatchEntry(
        localId: 'l1',
        deviceId: 'd1',
        wirId: 'w1',
        baseVersion: 1,
        patch: const <String, dynamic>{'status': 'APPROVED'},
      ),
      throwsArgumentError,
    );
    expect(
      () => buildWirPatchEntry(
        localId: 'l1',
        deviceId: 'd1',
        wirId: 'w1',
        baseVersion: 0,
        patch: const <String, dynamic>{'qc_name': 'م. أحمد'},
      ),
      throwsArgumentError,
    );

    final entry = buildWirPatchEntry(
      localId: 'l1',
      deviceId: 'd1',
      wirId: 'w1',
      baseVersion: 2,
      patch: const <String, dynamic>{'qc_name': 'م. أحمد'},
      now: start,
    );
    expect(entry.operation, 'patch_wir');
    expect(entry.entity, 'wirs');
    expect(entry.baseVersion, 2);
    expect(entry.idempotencyKey, 'd1_l1');
    expect(entry.payload['wir_id'], 'w1');
  });
}
