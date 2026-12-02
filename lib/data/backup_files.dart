import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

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

/// iOS often reports a file before an iCloud download has finished, and some
/// Android providers need a moment before the cache copy is readable. Retrying
/// for a couple of seconds turns the old "nothing happens" into a successful
/// import on the first try.
Future<Uint8List?> readPickedFile(
  PlatformFile file, {
  int attempts = 12,
  Duration delay = const Duration(milliseconds: 250),
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    } catch (_) {
      // Retry below.
    }
    if (attempt < attempts - 1) await Future<void>.delayed(delay);
  }
  return null;
}
