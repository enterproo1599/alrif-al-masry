import 'dart:async';
import 'dart:convert';

import 'package:alrif_shared/alrif_shared.dart' as shared;
import 'package:drift/drift.dart';

import '../sync/outbox_store.dart';
import 'connection/connection_stub.dart'
    if (dart.library.io) 'connection/connection_native.dart'
    if (dart.library.js_interop) 'connection/connection_web.dart';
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
    WorkItems,
    Layers,
    TypicalSections,
    BoqItems,
    Basins,
    Wirs,
    WirSegments,
    OutboxEntries,
    SyncCursors,
    DraftAttachments,
    CachedProfiles,
    Imports,
    GeometryFeatures,
    ImportConflicts,
  ],
  daos: [
    ContentDao,
    OutboxDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openConnection());

  /// Test/alternate-executor constructor. With no argument it opens a private
  /// in-memory database using the platform-appropriate executor.
  ///
  /// Streams close synchronously so widget tests do not leave drift's
  /// zero-duration close timer pending after the widget tree is disposed.
  AppDatabase.forTesting([QueryExecutor? executor])
      : super(
          DatabaseConnection(
            executor ?? openConnectionInMemory(),
            closeStreamsSynchronously: true,
          ),
        );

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
