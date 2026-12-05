import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Native (Android/iOS/desktop) connection backed by SQLite in the application
/// support directory.
QueryExecutor openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationSupportDirectory();
    final file = File(p.join(directory.path, 'alrif_offline.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

/// Native in-memory executor used by unit tests.
QueryExecutor openConnectionInMemory() => NativeDatabase.memory();
