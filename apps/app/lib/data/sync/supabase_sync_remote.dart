import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'outbox_store.dart';
import 'sync_engine.dart';

/// [SyncRemote] backed by the Supabase RPCs proven by `t12_sync_idempotency`.
///
/// - `apply_wir_patch(p_idempotency_key, p_wir_id, p_expected_version, p_patch)`
/// - `apply_wir_create(p_idempotency_key, p_wir)`
/// - `apply_wir_submit(p_idempotency_key, p_wir_id, p_expected_version, p_payload)`
/// - `apply_wir_decide(p_idempotency_key, p_wir_id, p_expected_version, p_segments, p_payload)`
/// - `sync_delta(p_project_id, p_since_seq, p_limit)`
/// - `sync_advance_cursor(p_project_id, p_last_seq)`
class SupabaseSyncRemote implements SyncRemote {
  SupabaseSyncRemote(this._client);

  final sb.SupabaseClient _client;

  @override
  Future<OutboxApplyResult> applyPatch({
    required String idempotencyKey,
    required String wirId,
    required int expectedVersion,
    required Map<String, dynamic> patch,
  }) async {
    final data = await _client.rpc<dynamic>(
      'apply_wir_patch',
      params: <String, dynamic>{
        'p_idempotency_key': idempotencyKey,
        'p_wir_id': wirId,
        'p_expected_version': expectedVersion,
        'p_patch': patch,
      },
    );
    if (data is! Map) {
      throw FormatException(
        'apply_wir_patch returned ${data.runtimeType}, expected an object',
      );
    }
    return OutboxApplyResult.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<OutboxApplyResult> applyLifecycle({
    required String operation,
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  }) async {
    String rpcName;
    switch (operation) {
      case 'create_wir':
        rpcName = 'apply_wir_create';
        break;
      case 'submit_wir':
        rpcName = 'apply_wir_submit';
        break;
      case 'decide_wir':
        rpcName = 'apply_wir_decide';
        break;
      default:
        throw ArgumentError.value(
          operation,
          'operation',
          'unsupported lifecycle operation',
        );
    }
    final data = await _client.rpc<dynamic>(
      rpcName,
      params: <String, dynamic>{
        'p_idempotency_key': idempotencyKey,
        ...payload,
      },
    );
    if (data is! Map) {
      throw FormatException(
        '$rpcName returned ${data.runtimeType}, expected an object',
      );
    }
    return OutboxApplyResult.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<List<SyncDelta>> fetchDelta({
    required String projectId,
    required int sinceSeq,
    int limit = 500,
  }) async {
    final data = await _client.rpc<dynamic>(
      'sync_delta',
      params: <String, dynamic>{
        'p_project_id': projectId,
        'p_since_seq': sinceSeq,
        'p_limit': limit,
      },
    );
    if (data is! List) {
      throw FormatException(
        'sync_delta returned ${data.runtimeType}, expected a list',
      );
    }
    return data
        .whereType<Map>()
        .map((row) => SyncDelta.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  @override
  Future<int> advanceCursor({
    required String projectId,
    required int lastSeq,
  }) async {
    final data = await _client.rpc<dynamic>(
      'sync_advance_cursor',
      params: <String, dynamic>{
        'p_project_id': projectId,
        'p_last_seq': lastSeq,
      },
    );
    if (data is int) return data;
    if (data is num) return data.toInt();
    return int.parse('$data');
  }
}
