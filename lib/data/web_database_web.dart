import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Installs the IndexedDB-backed SQLite factory before any database is opened.
/// The worker and wasm files live in `web/` and are served from our own origin.
void configureWebDatabase() {
  databaseFactory = databaseFactoryFfiWeb;
}
