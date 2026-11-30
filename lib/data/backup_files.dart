import 'dart:typed_data';

import 'backup_files_io.dart'
    if (dart.library.js_interop) 'backup_files_web.dart'
    as impl;

/// Thrown when a backup file was chosen but its bytes could not be read. The UI
/// shows the message instead of silently doing nothing.
class BackupFileReadException implements Exception {
  const BackupFileReadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Saves and opens backup files. Android uses the system file picker; web
/// downloads/uploads through the browser.
abstract class BackupFiles {
  Future<bool> save(Uint8List bytes, String fileName);
  Future<Uint8List?> pick();
}

BackupFiles createBackupFiles() => impl.createBackupFiles();
