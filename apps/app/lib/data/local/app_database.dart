import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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

String? _jsonPayloadOrNull(Object? value) {
  if (value == null) return null;
  if (value is String) return value;
  return jsonEncode(value);
}

String _jsonPayload(Object? value) => _jsonPayloadOrNull(value) ?? '{}';

int? _toInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final parsedInt = int.tryParse(value);
    if (parsedInt != null) return parsedInt;
    return double.tryParse(value)?.toInt();
  }
  return null;
}

double? _toDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

bool? _toBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1') return true;
    if (normalized == 'false' || normalized == '0') return false;
  }
  return null;
}

DateTime? _toDateTime(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is String) return DateTime.tryParse(value)?.toUtc();
  return null;
}
