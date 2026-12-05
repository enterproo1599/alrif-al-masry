part of 'package:alrif_app/data/local/app_database.dart';

/// Drift implementation of [OutboxStore].
///
/// Stores [shared.OutboxEntry] rows and persists server apply results. The
/// service layer applies [OutboxPolicy] before calling [markFailure]; this DAO
/// only persists the entry it is given.
@DriftAccessor(tables: [OutboxEntries])
class OutboxDao extends DatabaseAccessor<AppDatabase>
    with _$OutboxDaoMixin
    implements OutboxStore {
  OutboxDao(super.db);

  @override
  Future<void> enqueue(shared.OutboxEntry entry) async {
    await into(outboxEntries).insertOnConflictUpdate(_fromEntry(entry));
  }

  @override
  Future<List<shared.OutboxEntry>> due({int limit = 50, DateTime? now}) async {
    final cutoff = now ?? DateTime.now().toUtc();
    final rows = await (select(outboxEntries)
          ..where((t) => t.status.equals(OutboxStatuses.pending))
          ..where((t) => t.nextAttemptAt.isSmallerOrEqualValue(cutoff))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.nextAttemptAt,
                  mode: OrderingMode.asc,
                ),
          ])
          ..limit(limit))
        .get();
    return rows.map(_toEntry).toList();
  }

  @override
  Future<void> markSending(String localId) async {
    final row = await (select(outboxEntries)
          ..where((t) => t.id.equals(localId)))
        .getSingleOrNull();
    if (row == null) return;
    await (update(outboxEntries)..where((t) => t.id.equals(localId)))
        .write(OutboxEntriesCompanion(
      status: const Value(OutboxStatuses.sending),
      attempts: Value(row.attempts + 1),
      updatedAt: Value(DateTime.now().toUtc()),
    ));
  }

  @override
  Future<void> markApplied(String localId, OutboxApplyResult result) async {
    final now = DateTime.now().toUtc();
    // The attempt was already counted by [markSending]; persisting a success
    // must not increment it a second time.
    await (update(outboxEntries)..where((t) => t.id.equals(localId)))
        .write(OutboxEntriesCompanion(
      status: const Value(OutboxStatuses.synced),
      serverResultJson: Value(jsonEncode(result.toJson())),
      serverVersion: Value(result.serverVersion),
      needsAttention: const Value(false),
      appliedAt: Value(now),
      updatedAt: Value(now),
    ));
  }

  @override
  Future<void> markFailure(
    shared.OutboxEntry entry,
    String error, {
    bool conflict = false,
    DateTime? now,
  }) async {
    final ts = now ?? DateTime.now().toUtc();
    // [entry] already carries the policy result (attempts, nextAttemptAt and
    // status). Persist it verbatim; a conflict is always terminal so it is
    // promoted to needsAttention even if the caller forgot to set it.
    final needsAttention =
        conflict || entry.status == shared.OutboxStatus.needsAttention;
    final status =
        needsAttention ? OutboxStatuses.needsAttention : entry.status.name;
    await (update(outboxEntries)..where((t) => t.id.equals(entry.localId)))
        .write(OutboxEntriesCompanion(
      status: Value(status),
      attempts: Value(entry.attempts),
      nextAttemptAt: Value(entry.nextAttemptAt),
      needsAttention: Value(needsAttention),
      lastError: Value(error),
      updatedAt: Value(ts),
    ));
  }

  @override
  Stream<Map<shared.OutboxStatus, int>> watchCounts() {
    return select(outboxEntries).watch().map((List<OutboxEntry> rows) {
      final counts = <shared.OutboxStatus, int>{
        shared.OutboxStatus.pending: 0,
        shared.OutboxStatus.sending: 0,
        shared.OutboxStatus.synced: 0,
        shared.OutboxStatus.needsAttention: 0,
      };
      for (final row in rows) {
        final status = outboxStatusFromName(row.status);
        counts[status] = (counts[status] ?? 0) + 1;
      }
      return counts;
    });
  }

  @override
  Future<List<shared.OutboxEntry>> listNeedsAttention() async {
    final rows = await (select(outboxEntries)
          ..where((t) => t.needsAttention.equals(true))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
          ]))
        .get();
    return rows.map(_toEntry).toList();
  }

  /// Watches unresolved rows for the sync-status screen, newest first.
  ///
  /// The returned rows are Drift rows (not [shared.OutboxEntry]) so the UI can
  /// show persistence details such as the stored error and timestamps without a
  /// second query.
  Stream<List<OutboxEntry>> watchNeedsAttention() {
    return (select(outboxEntries)
          ..where((t) => t.needsAttention.equals(true))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
          ]))
        .watch();
  }

  /// Reclaims a needs-attention row for another send attempt.
  ///
  /// The idempotency key and payload are deliberately untouched: the server
  /// deduplicates retries by that key, so changing it would create a duplicate
  /// operation. Only the scheduling/error columns are reset.
  Future<void> retryNow(String localId) async {
    final now = DateTime.now().toUtc();
    await (update(outboxEntries)..where((t) => t.id.equals(localId)))
        .write(OutboxEntriesCompanion(
      status: const Value(OutboxStatuses.pending),
      attempts: const Value(0),
      needsAttention: const Value(false),
      nextAttemptAt: Value(now),
      lastError: const Value<String?>(null),
      updatedAt: Value(now),
    ));
  }

  /// Permanently removes one outbox row and its payload.
  Future<int> discard(String localId) {
    return (delete(outboxEntries)..where((t) => t.id.equals(localId))).go();
  }

  /// Deletes successfully synced rows last updated at or before [cutoff].
  ///
  /// Defaults to every synced row up to now, which is what the "مسح المكتمل"
  /// action requests. Pending and needs-attention rows are never touched.
  Future<int> clearSynced({DateTime? cutoff}) {
    final at = cutoff ?? DateTime.now().toUtc();
    return (delete(outboxEntries)
          ..where((t) => t.status.equals(OutboxStatuses.synced))
          ..where((t) => t.updatedAt.isSmallerOrEqualValue(at)))
        .go();
  }

  OutboxEntriesCompanion _fromEntry(shared.OutboxEntry entry) {
    return OutboxEntriesCompanion(
      id: Value(entry.localId),
      idempotencyKey: Value(entry.idempotencyKey),
      operation: Value(entry.operation),
      entity: Value(entry.entity),
      payloadJson: Value(encodeOutboxPayload(entry.payload)),
      baseVersion: Value(entry.baseVersion),
      status: Value(entry.status.name),
      attempts: Value(entry.attempts),
      nextAttemptAt: Value(entry.nextAttemptAt),
      needsAttention: Value(entry.status == shared.OutboxStatus.needsAttention),
      lastError: Value(entry.lastError),
      createdAt: Value(entry.createdAt),
      updatedAt: Value(DateTime.now().toUtc()),
    );
  }

  shared.OutboxEntry _toEntry(OutboxEntry row) {
    return shared.OutboxEntry(
      localId: row.id,
      idempotencyKey: row.idempotencyKey,
      operation: row.operation,
      entity: row.entity,
      payload: decodeOutboxPayload(row.payloadJson),
      createdAt: row.createdAt,
      nextAttemptAt: row.nextAttemptAt,
      attempts: row.attempts,
      status: outboxStatusFromName(row.status),
      lastError: row.lastError,
      baseVersion: row.baseVersion,
    );
  }
}
