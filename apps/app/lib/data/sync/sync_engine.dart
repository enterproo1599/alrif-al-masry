import 'package:alrif_shared/alrif_shared.dart';

import 'outbox_store.dart';

/// Remote operations required by the sync engine.
///
/// The production implementation is [SupabaseSyncRemote]; tests use an
/// in-memory fake. Keeping this interface free of Supabase types lets the
/// retry/conflict logic be unit-tested without a network or a Flutter widget.
abstract class SyncRemote {
  /// Calls `apply_wir_patch`. The server deduplicates by [idempotencyKey] and
  /// only writes when the current server version equals [expectedVersion].
  Future<OutboxApplyResult> applyPatch({
    required String idempotencyKey,
    required String wirId,
    required int expectedVersion,
    required Map<String, dynamic> patch,
  });

  /// Calls one lifecycle RPC (`apply_wir_create`, `apply_wir_submit` or
  /// `apply_wir_decide`) for [operation]. [payload] is the already-validated
  /// outbox payload for that operation.
  Future<OutboxApplyResult> applyLifecycle({
    required String operation,
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  });

  /// Reads one page of `sync_delta` rows for a project and cursor.
  Future<List<SyncDelta>> fetchDelta({
    required String projectId,
    required int sinceSeq,
    int limit = 500,
  });

  /// Persists the highest applied sequence (the server never moves backwards).
  Future<int> advanceCursor({
    required String projectId,
    required int lastSeq,
  });
}

/// One row of the server delta feed.
class SyncDelta {
  const SyncDelta({
    required this.seq,
    required this.entity,
    required this.entityId,
    required this.op,
    this.payload,
    this.changedAt,
  });

  factory SyncDelta.fromJson(Map<String, dynamic> json) {
    final rawSeq = json['seq'];
    final seq = rawSeq is int ? rawSeq : int.parse('$rawSeq');
    final payload = json['payload'];
    return SyncDelta(
      seq: seq,
      entity: json['entity'] as String? ?? '',
      entityId: json['entity_id'] as String? ?? '',
      op: json['op'] as String? ?? '',
      payload: payload is Map ? Map<String, dynamic>.from(payload) : null,
      changedAt: json['changed_at'] == null
          ? null
          : DateTime.tryParse('${json['changed_at']}')?.toUtc(),
    );
  }

  final int seq;
  final String entity;
  final String entityId;
  final String op;
  final Map<String, dynamic>? payload;
  final DateTime? changedAt;
}

/// Counters returned by one outbox drain.
class SyncRunResult {
  const SyncRunResult({
    this.sent = 0,
    this.applied = 0,
    this.retried = 0,
    this.conflicts = 0,
  });

  final int sent;
  final int applied;
  final int retried;

  /// Terminal items that now require a human (conflict, unsupported operation,
  /// or retries exhausted).
  final int conflicts;

  bool get clean => conflicts == 0 && retried == 0;

  @override
  String toString() =>
      'SyncRunResult(sent: $sent, applied: $applied, retried: $retried, '
      'conflicts: $conflicts)';
}

/// Result of one delta pull.
class SyncPullResult {
  const SyncPullResult({
    required this.fetched,
    required this.applied,
    required this.cursor,
  });

  final int fetched;
  final int applied;
  final int cursor;
}

/// Fields the server accepts in `apply_wir_patch`.
const Set<String> wirPatchFields = {
  'inspection_description',
  'width_m',
  'client_captured_at',
  'client_clock_offset_s',
  'survey_comments',
  'consultant_comments',
  'qc_name',
  'qa_name',
};

/// Builds a durable outbox entry for a WIR field patch.
///
/// Throws [ArgumentError] when the patch is empty or contains a field the
/// server rejects, so a bad write fails locally instead of consuming retries.
OutboxEntry buildWirPatchEntry({
  required String localId,
  required String deviceId,
  required String wirId,
  required int baseVersion,
  required Map<String, dynamic> patch,
  DateTime? now,
}) {
  if (localId.trim().isEmpty) {
    throw ArgumentError.value(localId, 'localId', 'must be non-empty');
  }
  if (wirId.trim().isEmpty) {
    throw ArgumentError.value(wirId, 'wirId', 'must be non-empty');
  }
  if (baseVersion < 1) {
    throw ArgumentError.value(baseVersion, 'baseVersion', 'must be >= 1');
  }
  if (patch.isEmpty) {
    throw ArgumentError.value(patch, 'patch', 'must not be empty');
  }
  final unsupported = patch.keys.where((key) => !wirPatchFields.contains(key));
  if (unsupported.isNotEmpty) {
    throw ArgumentError.value(
      unsupported.toList(),
      'patch',
      'unsupported WIR patch fields',
    );
  }
  final timestamp = (now ?? DateTime.now()).toUtc();
  return OutboxEntry(
    localId: localId,
    idempotencyKey: buildIdempotencyKey(deviceId, localId),
    operation: 'patch_wir',
    entity: 'wirs',
    payload: <String, dynamic>{
      'wir_id': wirId,
      'patch': Map<String, dynamic>.from(patch),
    },
    createdAt: timestamp,
    nextAttemptAt: timestamp,
    baseVersion: baseVersion,
  );
}

/// Result of sending one outbox entry.
enum _SendOutcome { applied, retried, conflict }

/// Drains the durable outbox and pulls the server delta feed.
///
/// One failed item never blocks the queue: its policy result is persisted and
/// the loop continues. Conflicts are always terminal and surface through
/// [OutboxStore.listNeedsAttention].
class SyncEngine {
  SyncEngine({
    required OutboxStore store,
    required SyncRemote remote,
    OutboxPolicy policy = const OutboxPolicy(),
    DateTime Function()? clock,
    this.batchSize = 50,
  })  : _store = store,
        _remote = remote,
        _policy = policy,
        _clock = clock ?? (() => DateTime.now().toUtc());

  final OutboxStore _store;
  final SyncRemote _remote;
  final OutboxPolicy _policy;
  final DateTime Function() _clock;
  final int batchSize;

  /// Sends one batch of due operations.
  Future<SyncRunResult> drain() async {
    final now = _clock();
    final entries = await _store.due(limit: batchSize, now: now);
    var applied = 0;
    var retried = 0;
    var conflicts = 0;

    for (final entry in entries) {
      final _SendOutcome outcome;
      if (entry.operation == 'patch_wir') {
        final patch = _WirPatch.tryParse(entry);
        if (patch == null) {
          await _rejectMalformed(entry);
          conflicts++;
          continue;
        }
        outcome = await _settle(
          entry,
          () => _remote.applyPatch(
            idempotencyKey: entry.idempotencyKey,
            wirId: patch.wirId,
            expectedVersion: patch.expectedVersion,
            patch: patch.patch,
          ),
          baseVersion: patch.expectedVersion,
        );
      } else if (wirLifecycleOperations.contains(entry.operation)) {
        final lifecycle = _WirLifecycle.tryParse(entry);
        if (lifecycle == null) {
          await _rejectMalformed(entry);
          conflicts++;
          continue;
        }
        outcome = await _settle(
          entry,
          () => _remote.applyLifecycle(
            operation: entry.operation,
            idempotencyKey: entry.idempotencyKey,
            payload: lifecycle.payload,
          ),
          baseVersion: lifecycle.expectedVersion,
        );
      } else {
        await _rejectMalformed(entry);
        conflicts++;
        continue;
      }

      if (outcome == _SendOutcome.applied) {
        applied++;
      } else if (outcome == _SendOutcome.retried) {
        retried++;
      } else {
        conflicts++;
      }
    }

    return SyncRunResult(
      sent: entries.length,
      applied: applied,
      retried: retried,
      conflicts: conflicts,
    );
  }

  Future<void> _rejectMalformed(OutboxEntry entry) async {
    final message = 'Unsupported or malformed outbox operation '
        '${entry.operation}/${entry.entity}';
    final terminal = entry.copyWith(
      status: OutboxStatus.needsAttention,
      attempts: entry.attempts + 1,
      lastError: message,
      nextAttemptAt: _clock(),
    );
    await _store.markFailure(terminal, message, conflict: true, now: _clock());
  }

  /// Sends one entry and persists the server answer. The result is always
  /// persisted, including terminal conflicts and exhausted retries.
  Future<_SendOutcome> _settle(
    OutboxEntry entry,
    Future<OutboxApplyResult> Function() send, {
    required int? baseVersion,
  }) async {
    await _store.markSending(entry.localId);
    try {
      final result = await send();
      if (result.status == 'applied') {
        await _store.markApplied(entry.localId, result);
        return _SendOutcome.applied;
      }
      if (result.status == 'conflict') {
        final base = baseVersion ?? '?';
        final message = 'Server version ${result.serverVersion ?? '?'} '
            'conflicts with base $base';
        final terminal = entry.copyWith(
          status: OutboxStatus.needsAttention,
          attempts: entry.attempts + 1,
          lastError: message,
          nextAttemptAt: _clock(),
        );
        await _store.markFailure(terminal, message,
            conflict: true, now: _clock());
        return _SendOutcome.conflict;
      }
      final message = 'Unexpected server status ${result.status}';
      final terminal = _policy.onFailure(
        entry,
        message,
        conflict: true,
        jitterFraction: 0,
        now: _clock(),
      );
      await _store.markFailure(
        terminal,
        terminal.lastError ?? message,
        conflict: true,
        now: _clock(),
      );
      return _SendOutcome.conflict;
    } catch (error) {
      final message = error.toString();
      final retry = _policy.onFailure(
        entry,
        message,
        conflict: false,
        jitterFraction: 0,
        now: _clock(),
      );
      // The policy decides whether this failure is still retryable; once the
      // attempt budget is exhausted it returns needsAttention, which must be
      // reported as a conflict and never retried again.
      final terminal = retry.status == OutboxStatus.needsAttention;
      await _store.markFailure(
        retry,
        retry.lastError ?? message,
        conflict: terminal,
        now: _clock(),
      );
      return terminal ? _SendOutcome.conflict : _SendOutcome.retried;
    }
  }

  /// Reads one delta page and applies every row in sequence before advancing
  /// the cursor. If [apply] throws, the cursor stays put so the next attempt
  /// replays the same page instead of losing changes.
  Future<SyncPullResult> pull({
    required String projectId,
    required int sinceSeq,
    required Future<void> Function(SyncDelta delta) apply,
    int limit = 500,
  }) async {
    final rows = await _remote.fetchDelta(
      projectId: projectId,
      sinceSeq: sinceSeq,
      limit: limit,
    );
    if (rows.isEmpty) {
      return SyncPullResult(fetched: 0, applied: 0, cursor: sinceSeq);
    }
    for (final row in rows) {
      await apply(row);
    }
    final lastSeq = rows.last.seq;
    final cursor = await _remote.advanceCursor(
      projectId: projectId,
      lastSeq: lastSeq,
    );
    return SyncPullResult(
      fetched: rows.length,
      applied: rows.length,
      cursor: cursor,
    );
  }
}

class _WirPatch {
  const _WirPatch({
    required this.wirId,
    required this.expectedVersion,
    required this.patch,
  });

  final String wirId;
  final int expectedVersion;
  final Map<String, dynamic> patch;

  static _WirPatch? tryParse(OutboxEntry entry) {
    if (entry.operation != 'patch_wir') return null;
    if (entry.entity != 'wirs' && entry.entity != 'wir') return null;
    final wirId = entry.payload['wir_id'];
    final patch = entry.payload['patch'];
    final version = entry.baseVersion;
    if (wirId is! String || wirId.trim().isEmpty) return null;
    if (patch is! Map) return null;
    if (version == null || version < 1) return null;
    return _WirPatch(
      wirId: wirId,
      expectedVersion: version,
      patch: Map<String, dynamic>.from(patch),
    );
  }
}

/// Operations that map to lifecycle RPCs (create/submit/decide).
const Set<String> wirLifecycleOperations = {
  'create_wir',
  'submit_wir',
  'decide_wir',
};

class _WirLifecycle {
  const _WirLifecycle({
    required this.payload,
    required this.expectedVersion,
  });

  final Map<String, dynamic> payload;
  final int expectedVersion;

  static _WirLifecycle? tryParse(OutboxEntry entry) {
    if (!wirLifecycleOperations.contains(entry.operation)) return null;
    if (entry.entity != 'wirs' && entry.entity != 'wir') return null;
    final payload = entry.payload;
    final version = entry.baseVersion;
    if (payload is! Map) return null;
    if (version == null || version < 1) return null;
    return _WirLifecycle(
      payload: Map<String, dynamic>.from(payload),
      expectedVersion: version,
    );
  }
}
