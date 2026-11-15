import 'dart:convert';

import 'package:sqflite/sqflite.dart';

class SettingsRepository {
  SettingsRepository(this._db);

  final Database _db;

  Future<Map<String, Object?>> getAll([DatabaseExecutor? executor]) async {
    final db = executor ?? _db;
    final rows = await db.query('settings');
    final result = <String, Object?>{};
    for (final row in rows) {
      final key = row['key']! as String;
      final raw = row['value']! as String;
      try {
        result[key] = jsonDecode(raw);
      } catch (_) {
        result[key] = raw;
      }
    }
    return result;
  }

  Future<void> set(
    String key,
    Object? value, [
    DatabaseExecutor? executor,
  ]) async {
    final db = executor ?? _db;
    await db.insert('settings', {
      'key': key,
      'value': jsonEncode(value),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> setAll(
    Map<String, Object?> values, [
    DatabaseExecutor? executor,
  ]) async {
    final db = executor ?? _db;
    for (final item in values.entries) {
      await db.insert('settings', {
        'key': item.key,
        'value': jsonEncode(item.value),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> deleteAll([DatabaseExecutor? executor]) async {
    final db = executor ?? _db;
    await db.delete('settings');
  }
}
