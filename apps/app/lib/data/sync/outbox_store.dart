import 'dart:async';

import 'package:alrif_shared/alrif_shared.dart';

/// The server's answer to an `apply_wir_patch` call.
///
/// The server returns either `{"status":"applied","server_version":N}` or
/// `{"status":"conflict","server_version":N,"expected_version":M}`. Keeping the
/// raw object makes it possible for a Drift DAO to persist the complete server
/// result without losing fields added by a later backend migration.
class OutboxApplyResult {
  const OutboxApplyResult({
    required this.status,
    this.serverVersion,
    this.expectedVersion,
    this.wirId,
    this.message,
    this.raw = const <String, dynamic>{},
  });

  factory OutboxApplyResult.fromJson(Map<String, dynamic> json) {
    return OutboxApplyResult(
      status: _stringValue(json['status']) ?? 'unknown',
      serverVersion: _intValue(json['server_version']),
      expectedVersion: _intValue(json['expected_version']),
      wirId: _stringValue(json['wir_id']),
      message: _stringValue(json['message']),
      raw: Map<String, dynamic>.unmodifiable(json),
    );
  }

  /// Server status: `applied`, `conflict`, or an unexpected future value.
  final String status;

  /// Version written by the server (or the current server version on conflict).
  final int? serverVersion;

  /// Version the client supplied when the conflict was detected.
  final int? expectedVersion;

  /// WIR id returned by a lifecycle create/submit/decide call.
  final String? wirId;

  /// Optional server detail; normally null because the RPC returns only JSON.
  final String? message;

  /// Complete, unmodified server response.
  final Map<String, dynamic> raw;

  bool get isApplied => status == 'applied';
  bool get isConflict => status == 'conflict';

  Map<String, dynamic> toJson() {
    final result = <String, dynamic>{...raw};
    result['status'] = status;
    if (serverVersion != null) result['server_version'] = serverVersion;
    if (expectedVersion != null) result['expected_version'] = expectedVersion;
    if (wirId != null) result['wir_id'] = wirId;
    if (message != null) result['message'] = message;
    return result;
  }
}

/// Persistence contract for the offline outbox.
///
/// This interface deliberately has no Flutter or Supabase dependency so it can
/// be implemented by a Drift DAO (or a test double) in any Dart target. The
/// service, not the store, applies [OutboxPolicy] and then calls [markFailure]
/// with the already-updated entry. Implementations must persist that entry
/// exactly, including [OutboxEntry.payload], so a failed operation is never
/// lost or silently overwritten.
abstract class OutboxStore {
  /// Adds a new operation. The entry must keep its idempotency key forever so
  /// every retry is deduplicated by the server.
  Future<void> enqueue(OutboxEntry entry);

  /// Returns pending entries whose `nextAttemptAt` is at or before [now].
  ///
  /// Results should be ordered oldest-first so a stalled item cannot starve the
  /// queue. [now] defaults to the implementation's clock (normally UTC).
  Future<List<OutboxEntry>> due({int limit = 50, DateTime? now});

  /// Marks a dequeued entry as in-flight. This prevents two workers from
  /// sending the same entry at the same time.
  Future<void> markSending(String localId);

  /// Marks an entry as successfully applied and stores the server result.
  Future<void> markApplied(String localId, OutboxApplyResult result);

  /// Persists a failed attempt.
  ///
  /// [entry] is the entry returned by the service after applying
  /// [OutboxPolicy.onFailure] (or a paused pending entry after a 401). The
  /// implementation only persists it; it must not apply the policy a second
  /// time. [conflict] and [now] are supplied for audit columns, and [error] is
  /// the same text already placed in [OutboxEntry.lastError].
  Future<void> markFailure(
    OutboxEntry entry,
    String error, {
    bool conflict = false,
    DateTime? now,
  });

  /// Watches queue counts, for the sync-status badge and screen.
  ///
  /// Implementations should emit the complete map whenever any status count
  /// changes, including zero counts when a status becomes empty.
  Stream<Map<OutboxStatus, int>> watchCounts();

  /// Lists unresolved items that need a human decision. Their payloads must
  /// remain intact until the user resolves or explicitly discards them.
  Future<List<OutboxEntry>> listNeedsAttention();
}

String? _stringValue(Object? value) {
  if (value is String) return value;
  if (value == null) return null;
  return value.toString();
}

int? _intValue(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}
