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
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose a FinHealth backup',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (file == null) return null;
    return file.readAsBytes();
  }
}
