/// Offline builders for WIR lifecycle operations.
///
/// The server deduplicates every call by its idempotency key and applies an
/// optimistic version check for submit/decide. These builders fail fast on
/// malformed local data so a bad entry never consumes retry attempts, while the
/// database triggers remain the authority for business rules (overlap,
/// prerequisites, tiling, roles).
library;

import 'outbox.dart';

/// Mutable WIR fields accepted by `apply_wir_submit` (same set as
/// `apply_wir_patch`).
const Set<String> wirLifecycleFields = {
  'inspection_description',
  'width_m',
  'client_captured_at',
  'client_clock_offset_s',
  'survey_comments',
  'consultant_comments',
  'qc_name',
  'qa_name',
};

/// Fields accepted by `apply_wir_decide`; a decision only annotates comments.
const Set<String> wirDecisionFields = {
  'survey_comments',
  'consultant_comments',
};

const Set<String> _createFields = {
  'id',
  'project_id',
  'company_id',
  'target_type',
  'road_id',
  'basin_id',
  'element',
  'layer_id',
  'layer_depth_m',
  'from_station_m',
  'to_station_m',
  'width_m',
  'target_area_m2',
  'inspection_description',
  'client_captured_at',
  'client_clock_offset_s',
  'survey_comments',
  'consultant_comments',
  'supersedes_wir_id',
  'qc_name',
  'qa_name',
};

const Set<String> _segmentFields = {
  'from_m',
  'to_m',
  'outcome_code',
  'reason',
};

/// Builds the outbox entry for a new DRAFT WIR.
///
/// [wir] is the create payload; `project_id` is mandatory. Drafts may be
/// incomplete, so road/layer/stations are validated by the database triggers
/// when the WIR is submitted. The server always creates DRAFT rows, therefore a
/// client-supplied `status` is rejected here.
OutboxEntry buildWirCreateEntry({
  required String localId,
  required String deviceId,
  required Map<String, dynamic> wir,
  DateTime? now,
}) {
  _requireNonEmpty(localId, 'localId');
  final payload = Map<String, dynamic>.from(wir);
  final projectId = payload['project_id'];
  if (projectId is! String || projectId.trim().isEmpty) {
    throw ArgumentError.value(
      projectId,
      'wir.project_id',
      'must be a non-empty project id',
    );
  }
  final id = payload['id'];
  if (id != null && (id is! String || id.trim().isEmpty)) {
    throw ArgumentError.value(
        id, 'wir.id', 'must be a non-empty id when given');
  }
  if (payload.containsKey('status')) {
    throw ArgumentError.value(
      payload['status'],
      'wir.status',
      'new WIRs are always created as DRAFT',
    );
  }
  final unsupported = payload.keys.where((key) => !_createFields.contains(key));
  if (unsupported.isNotEmpty) {
    throw ArgumentError.value(
      unsupported.toList(),
      'wir',
      'unsupported create fields',
    );
  }
  final timestamp = (now ?? DateTime.now()).toUtc();
  return OutboxEntry(
    localId: localId,
    idempotencyKey: buildIdempotencyKey(deviceId, localId),
    operation: 'create_wir',
    entity: 'wirs',
    payload: <String, dynamic>{'wir': payload},
    createdAt: timestamp,
    nextAttemptAt: timestamp,
  );
}

/// Builds the outbox entry for DRAFT -> SUBMITTED.
///
/// [fields] may carry final local edits; [baseVersion] is the version the
/// contractor saw, so a stale submit becomes a server conflict instead of an
/// overwrite.
OutboxEntry buildWirSubmitEntry({
  required String localId,
  required String deviceId,
  required String wirId,
  required int baseVersion,
  Map<String, dynamic>? fields,
  DateTime? now,
}) {
  _requireLifecycleIdentity(
      localId: localId, wirId: wirId, baseVersion: baseVersion);
  final validatedFields = _validateFields(
    fields,
    wirLifecycleFields,
    'submit',
  );
  final timestamp = (now ?? DateTime.now()).toUtc();
  return OutboxEntry(
    localId: localId,
    idempotencyKey: buildIdempotencyKey(deviceId, localId),
    operation: 'submit_wir',
    entity: 'wirs',
    payload: <String, dynamic>{
      'wir_id': wirId,
      'expected_version': baseVersion,
      'fields': validatedFields,
    },
    createdAt: timestamp,
    nextAttemptAt: timestamp,
    baseVersion: baseVersion,
  );
}

/// Builds the outbox entry for CONSULTANT_REVIEW -> DECIDED.
///
/// [segments] must be a non-empty set of `{from_m, to_m, outcome_code, reason}`
/// maps. Each range must be positive and `C`/`D` codes require a reason; exact
/// coverage of the WIR range is still validated by the database trigger.
OutboxEntry buildWirDecideEntry({
  required String localId,
  required String deviceId,
  required String wirId,
  required int baseVersion,
  required List<Map<String, dynamic>> segments,
  Map<String, dynamic>? fields,
  DateTime? now,
}) {
  _requireLifecycleIdentity(
      localId: localId, wirId: wirId, baseVersion: baseVersion);
  if (segments.isEmpty) {
    throw ArgumentError.value(
      segments,
      'segments',
      'at least one decision segment is required',
    );
  }
  final validatedSegments = <Map<String, dynamic>>[];
  for (var i = 0; i < segments.length; i++) {
    final segment = Map<String, dynamic>.from(segments[i]);
    final unsupported = segment.keys.where(
      (key) => !_segmentFields.contains(key),
    );
    if (unsupported.isNotEmpty) {
      throw ArgumentError.value(
        unsupported.toList(),
        'segments[$i]',
        'unsupported segment fields',
      );
    }
    final from = _asNumber(segment['from_m'], 'segments[$i].from_m');
    final to = _asNumber(segment['to_m'], 'segments[$i].to_m');
    if (to <= from) {
      throw ArgumentError.value(
        segment,
        'segments[$i]',
        'to_m must be greater than from_m',
      );
    }
    final code = segment['outcome_code'];
    if (code is! String || code.trim().isEmpty) {
      throw ArgumentError.value(
        code,
        'segments[$i].outcome_code',
        'must be non-empty',
      );
    }
    final cleanCode = code.trim();
    final reason = segment['reason'];
    final cleanReason = reason is String ? reason.trim() : '';
    if ((cleanCode == 'C' || cleanCode == 'D') && cleanReason.isEmpty) {
      throw ArgumentError.value(
        reason,
        'segments[$i].reason',
        'non-approval codes $cleanCode require a reason',
      );
    }
    validatedSegments.add(<String, dynamic>{
      'from_m': from,
      'to_m': to,
      'outcome_code': cleanCode,
      if (cleanReason.isNotEmpty) 'reason': cleanReason,
    });
  }
  final validatedFields = _validateFields(
    fields,
    wirDecisionFields,
    'decision',
  );
  final timestamp = (now ?? DateTime.now()).toUtc();
  return OutboxEntry(
    localId: localId,
    idempotencyKey: buildIdempotencyKey(deviceId, localId),
    operation: 'decide_wir',
    entity: 'wirs',
    payload: <String, dynamic>{
      'wir_id': wirId,
      'expected_version': baseVersion,
      'segments': validatedSegments,
      'fields': validatedFields,
    },
    createdAt: timestamp,
    nextAttemptAt: timestamp,
    baseVersion: baseVersion,
  );
}

void _requireNonEmpty(String value, String name) {
  if (value.trim().isEmpty) {
    throw ArgumentError.value(value, name, 'must be non-empty');
  }
}

void _requireLifecycleIdentity({
  required String localId,
  required String wirId,
  required int baseVersion,
}) {
  _requireNonEmpty(localId, 'localId');
  _requireNonEmpty(wirId, 'wirId');
  if (baseVersion < 1) {
    throw ArgumentError.value(baseVersion, 'baseVersion', 'must be >= 1');
  }
}

Map<String, dynamic> _validateFields(
  Map<String, dynamic>? fields,
  Set<String> allowed,
  String operation,
) {
  final result =
      fields == null ? <String, dynamic>{} : Map<String, dynamic>.from(fields);
  final unsupported = result.keys.where((key) => !allowed.contains(key));
  if (unsupported.isNotEmpty) {
    throw ArgumentError.value(
      unsupported.toList(),
      'fields',
      'unsupported $operation fields',
    );
  }
  return result;
}

num _asNumber(Object? value, String name) {
  if (value is num) return value;
  if (value is String) {
    final parsed = num.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw ArgumentError.value(value, name, 'must be a number');
}
