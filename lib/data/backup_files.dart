import 'dart:typed_data';

import 'backup_files_io.dart'
    if (dart.library.js_interop) 'backup_files_web.dart'
    as impl;

/// Saves and opens backup files. Android uses the system file picker; web
/// downloads/uploads through the browser.
abstract class BackupFiles {
  Future<bool> save(Uint8List bytes, String fileName);
  Future<Uint8List?> pick();
}

BackupFiles createBackupFiles() => impl.createBackupFiles();
