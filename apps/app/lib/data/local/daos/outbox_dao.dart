import 'dart:async';

import 'package:alrif_shared/alrif_shared.dart';
import 'package:drift/drift.dart';

part of 'app_database.dart';

/// Drift implementation of [OutboxStore].
///
/// Stores [OutboxEntry] rows and persists server apply results. The service
/// layer applies [OutboxPolicy] before calling [markFailure]; this DAO only
/// persists the entry it is given.
@DriftAccessor(tables: [OutboxEntries])
class OutboxDao extends DatabaseAccessor<_$AppDatabase> with _$OutboxDaoMixin
    implements OutboxStore {
  OutboxDao(super.db);

  Future<void> enqueue(OutboxEntry entry) async {
    await into(outboxEntries).insertOnConflictUpdate(_fromEntry(entry));
  }

  Future<List<OutboxEntry>> due({int limit = 50, DateTime? now}) async {
    final cutoff = now ?? DateTime.now().toUtc();
    final rows = await (select(outboxEntries)
          ..where(outboxEntries.status.equals('pending'))
          ..where(outboxEntries.nextAttemptAt.isBeforeOrEqual(cutoff))
          ..orderBy([OrderingTerm(outboxEntries.nextAttemptAt, mode: OrderingMode.asc)])
          ..limit(limit))
        .get();
    return rows.map(_toEntry).toList();
  }

  Future<void> markSending(String localId) async {
    await (update(outboxEntries)..where(outboxEntries.id.equals(localId)))
        .write(outboxEntries.recompose(
          status: const Constant('sending'),
          attempts: outboxEntries.attempts + 1,
          updatedAt: DateTime.now().toUtc(),
        ));
  }

  Future<void> markApplied(String localId, OutboxApplyResult result) async {
    await (update(outboxEntries)..where(outboxEntries.id.equals(localId)))
        .write(outboxEntries.recompose(
          status: const Constant('synced'),
          attempts: outboxEntries.attempts + 1,
          serverResultJson: const Constant(result.toJson().toString()),
          serverVersion: Constant(result.serverVersion),
          appliedAt: DateTime.now().toUtc(),
          updatedAt: DateTime.now().toUtc(),
        ));
  }

  Future<void> markFailure(
    OutboxEntry entry,
    String error, {
    bool conflict = false,
    DateTime? now,
  }) async {
    final ts = now ?? DateTime.now().toUtc();
    final nextAttempt = conflict
        ? ts.add(const Duration(minutes: 5))
        : ts.add(const Duration(seconds: 30));
    await (update(outboxEntries)..where(outboxEntries.id.equals(entry.id)))
        .write(outboxEntries.recompose(
          status: const Constant('pending'),
          attempts: outboxEntries.attempts + 1,
          nextAttemptAt: Constant(nextAttempt),
          needsAttention: conflict,
          lastError: error,
          updatedAt: ts,
        ));
  }

  Stream<Map<OutboxStatus, int>> watchCounts() {
    return select(outboxEntries).watch().map((List<OutboxEntryData> rows) {
      final counts = <OutboxStatus, int>{
        OutboxStatus.pending: 0,
        OutboxStatus.sending: 0,
        OutboxStatus.synced: 0,
        OutboxStatus.needsAttention: 0,
      };
      for (final row in rows) {
        final status = OutboxStatus.values.firstWhere(
          (OutboxStatus s) => s.name == row.status,
          orElse: () => OutboxStatus.pending,
        );
        counts[status] = (counts[status] ?? 0) + 1;
      }
      return counts;
    });
  }

  Future<List<OutboxEntry>> listNeedsAttention() async {
    final rows = await (select(outboxEntries)
          ..where(outboxEntries.needsAttention.equals(true))
          ..orderBy([OrderingTerm(outboxEntries.createdAt, mode: OrderingMode.desc)]))
        .get();
    return rows.map(_toEntry).toList();
  }

  OutboxEntriesData _fromEntry(OutboxEntry entry) {
    return OutboxEntriesCompanion(
      id: Value(entry.id),
      idempotencyKey: Value(entry.idempotencyKey),
      operation: Value(entry.operation),
      entity: Value(entry.entity),
      entityId: Value(entry.entityId),
      payloadJson: Value(entry.payload),
      baseVersion: entry.baseVersion != null ? Value(entry.baseVersion!) : const Value.absent(),
      status: Value(entry.status),
      attempts: Value(entry.attempts),
      nextAttemptAt: Value(entry.nextAttemptAt),
      needsAttention: Value(entry.needsAttention),
      lastError: entry.lastError != null ? Value(entry.lastError!) : const Value.absent(),
      serverResultJson: entry.serverResult != null
          ? Value(entry.serverResult!.toJson().toString())
          : const Value.absent(),
      serverVersion: entry.serverVersion != null
          ? Value(entry.serverVersion!)
          : const Value.absent(),
      createdAt: Value(entry.createdAt),
      updatedAt: Value(entry.updatedAt),
      appliedAt: entry.appliedAt != null ? Value(entry.appliedAt!) : const Value.absent(),
    );
  }

  OutboxEntry _toEntry(OutboxEntryData row) {
    return OutboxEntry(
      id: row.id,
      idempotencyKey: row.idempotencyKey,
      operation: row.operation,
      entity: row.entity,
      entityId: row.entityId,
      payload: row.payloadJson,
      baseVersion: row.baseVersion,
      status: row.status,
      attempts: row.attempts,
      nextAttemptAt: row.nextAttemptAt,
      needsAttention: row.needsAttention,
      lastError: row.lastError,
      serverResult: row.serverResultJson != null
          ? OutboxApplyResult.fromJson(Map<String, dynamic>.from(
              row.serverResultJson! as Map,
            ))
          : null,
      serverVersion: row.serverVersion,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      appliedAt: row.appliedAt,
    );
  }
}
