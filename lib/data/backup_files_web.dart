import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:web/web.dart' as web;

import 'backup_files.dart';

BackupFiles createBackupFiles() => _WebBackupFiles();

class _WebBackupFiles implements BackupFiles {
  @override
  Future<bool> save(Uint8List bytes, String fileName) async {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'application/json'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = fileName;
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
    return true;
  }

  @override
  Future<Uint8List?> pick() async {
    // FileType.any keeps the file selectable on iOS, where a .json filter can
    // grey out a backup downloaded into Files. The content is validated after.
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose a FinHealth backup',
      type: FileType.any,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const BackupFileReadException(
        'That file is empty. Export a fresh backup and try again.',
      );
    }
    return bytes;
  }
}
