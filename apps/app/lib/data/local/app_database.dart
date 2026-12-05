import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alrif_shared/alrif_shared.dart' as shared;
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../sync/outbox_store.dart';
import 'tables.dart';

part 'app_database.g.dart';
part 'daos/content_dao.dart';
part 'daos/outbox_dao.dart';

/// Canonical outbox status values stored as text so the database remains
/// readable by tools and by the later sync loop.
abstract final class OutboxStatuses {
  static const String pending = 'pending';
  static const String sending = 'sending';
  static const String synced = 'synced';
  static const String needsAttention = 'needsAttention';
}

/// Offline-first local database.
///
/// The main constructor stores the database in the application support
/// directory. Tests use [AppDatabase.forTesting] with an in-memory executor.
@DriftDatabase(
  tables: [
    Projects,
    Roads,
    Wirs,
    WirSegments,
    OutboxEntries,
    SyncCursors,
    DraftAttachments,
    CachedProfiles,
  ],
  daos: [
    ContentDao,
    OutboxDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Test/alternate-executor constructor. With no argument it opens a private
  /// in-memory SQLite database via [NativeDatabase.memory].
  AppDatabase.forTesting([QueryExecutor? executor])
      : super(executor ?? NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (migrator) => migrator.createAll(),
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationSupportDirectory();
    final file = File(p.join(directory.path, 'alrif_offline.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

/// Encodes the outbox payload for storage. Kept here so the DAO part files can
/// use it without importing `dart:convert` themselves (parts cannot import).
String encodeOutboxPayload(Map<String, dynamic> payload) => jsonEncode(payload);

/// Decodes a stored outbox payload, tolerating legacy or empty values.
Map<String, dynamic> decodeOutboxPayload(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const <String, dynamic>{};
  final decoded = jsonDecode(raw);
  if (decoded is Map<String, dynamic>) return decoded;
  if (decoded is Map) return Map<String, dynamic>.from(decoded);
  return const <String, dynamic>{};
}

/// Maps a stored string to the shared outbox enum, defaulting to pending.
shared.OutboxStatus outboxStatusFromName(String name) {
  for (final status in shared.OutboxStatus.values) {
    if (status.name == name) return status;
  }
  return shared.OutboxStatus.pending;
}
