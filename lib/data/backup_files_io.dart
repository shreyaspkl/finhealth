import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'backup_files.dart';

BackupFiles createBackupFiles() => _IoBackupFiles();

class _IoBackupFiles implements BackupFiles {
  @override
  Future<bool> save(Uint8List bytes, String fileName) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save FinTrack backup',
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
      dialogTitle: 'Choose a FinTrack backup',
      type: FileType.any,
    );
    if (file == null) return null;

    // The plugin can return before the cached copy is readable (iOS iCloud
    // download, Android content providers), so give it a few seconds.
    final bytes = await readPickedFile(file);
    if (bytes != null) return bytes;

    final path = file.path;
    if (path != null) {
      final handle = File(path);
      if (await handle.exists()) {
        final read = await handle.readAsBytes();
        if (read.isNotEmpty) return read;
      }
    }
    throw const BackupFileReadException(
      'Could not read that file yet. If it is stored in iCloud or Drive, open '
      'it once, then try Restore again.',
    );
  }
}
