import 'dart:convert';

import 'package:sqflite_common/sqlite_api.dart';

import 'settings_store.dart';

SettingsStore createSettingsStore(Database db) => _WebThemeStore(db);

class _WebThemeStore implements SettingsStore {
  _WebThemeStore(this._db);

  final Database _db;

  @override
  Future<String?> readThemeMode() async {
    final rows = await _db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['theme_mode'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['value']! as String;
    try {
      final decoded = jsonDecode(raw);
      return decoded is String ? decoded : raw;
    } catch (_) {
      return raw;
    }
  }

  @override
  Future<void> writeThemeMode(String mode) async {
    await _db.insert('settings', {
      'key': 'theme_mode',
      'value': jsonEncode(mode),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
