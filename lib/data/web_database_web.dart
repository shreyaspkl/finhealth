import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Installs the IndexedDB-backed SQLite factory before any database is opened.
///
/// Default is the no-worker factory on purpose: the shared-worker variant is
/// not reliable inside iOS Home Screen web apps, and the app is a single
/// instance anyway, so cross-tab coordination buys nothing the user can see.
/// [configureWebDatabaseFallback] switches to the worker factory if the direct
/// path fails.
void configureWebDatabase() {
  databaseFactory = databaseFactoryFfiWebNoWebWorker;
}

void configureWebDatabaseFallback() {
  databaseFactory = databaseFactoryFfiWeb;
}
