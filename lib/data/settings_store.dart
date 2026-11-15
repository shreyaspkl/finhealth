import 'package:sqflite_common/sqlite_api.dart';

import 'settings_store_io.dart'
    if (dart.library.js_interop) 'settings_store_web.dart'
    as impl;

/// Theme preference storage. Android keeps its existing text file; web uses
/// the SQLite `settings` table, because there is no filesystem.
abstract class SettingsStore {
  Future<String?> readThemeMode();
  Future<void> writeThemeMode(String mode);
}

SettingsStore createSettingsStore(Database db) => impl.createSettingsStore(db);
