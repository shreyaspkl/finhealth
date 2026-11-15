import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Tiny file-backed preference store, kept next to the database.
class SettingsStore {
  Future<File> _themeFile() async {
    final directory = await getDatabasesPath();
    return File(p.join(directory, 'finhealth_theme.txt'));
  }

  Future<String?> readThemeMode() async {
    try {
      final file = await _themeFile();
      if (!await file.exists()) return null;
      return (await file.readAsString()).trim();
    } on FileSystemException {
      return null;
    }
  }

  Future<void> writeThemeMode(String mode) async {
    final file = await _themeFile();
    await file.writeAsString(mode, flush: true);
  }
}
