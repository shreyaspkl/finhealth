import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'settings_store.dart';

SettingsStore createSettingsStore(Database db) => _IoThemeStore();

class _IoThemeStore implements SettingsStore {
  Future<File> _themeFile() async {
    final directory = await getDatabasesPath();
    return File(p.join(directory, 'finhealth_theme.txt'));
  }

  @override
  Future<String?> readThemeMode() async {
    try {
      final file = await _themeFile();
      if (!await file.exists()) return null;
      return (await file.readAsString()).trim();
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> writeThemeMode(String mode) async {
    final file = await _themeFile();
    await file.writeAsString(mode, flush: true);
  }
}
