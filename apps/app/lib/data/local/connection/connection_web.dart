import 'package:drift/drift.dart';
import 'package:drift/web.dart';

/// Web connection backed by IndexedDB through `drift/web.dart`.
///
/// The application web shell must load `sql.js` (see `web/index.html`) so the
/// runtime can create the database. Compilation does not require the file.
QueryExecutor openConnection() => WebDatabase('alrif_offline');

/// Web in-memory-ish executor used by tests (IndexedDB-backed, isolated name).
QueryExecutor openConnectionInMemory() => WebDatabase('alrif_offline_test');
