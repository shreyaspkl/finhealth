import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'backup_files.dart';

BackupFiles createBackupFiles() => _IoBackupFiles();

class _IoBackupFiles implements BackupFiles {
  @override
  Future<bool> save(Uint8List bytes, String fileName) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save FinHealth backup',
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/json',
    );
    return uri != null;
  }

  @override
  Future<Uint8List?> pick() async {
    // Deliberately FileType.any: filtering by the .json extension makes iOS and
    // some Android pickers grey out files downloaded from Safari/Chrome, which
    // looked like "nothing happens" after choosing a backup. The file content
    // is validated by BackupService.parse instead.
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose a FinHealth backup',
      type: FileType.any,
    );
    if (file == null) return null;

    Uint8List? bytes;
    try {
      final read = await file.readAsBytes();
      if (read.isNotEmpty) bytes = read;
    } catch (_) {
      // Fall back to the path below; some providers only expose a URI path.
    }
    if (bytes == null) {
      final path = file.path;
      if (path != null) {
        final handle = File(path);
        if (await handle.exists()) {
          final read = await handle.readAsBytes();
          if (read.isNotEmpty) bytes = read;
        }
      }
    }
    if (bytes == null) {
      throw const BackupFileReadException(
        'Could not read that file. Export a fresh backup and try again.',
      );
    }
    return bytes;
  }
}
