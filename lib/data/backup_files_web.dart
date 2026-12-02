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
      dialogTitle: 'Choose a FinTrack backup',
      type: FileType.any,
    );
    if (file == null) return null;

    // Safari can resolve the picker before the bytes are available (especially
    // for a file that is still downloading), so retry before giving up.
    final bytes = await readPickedFile(file);
    if (bytes == null) {
      throw const BackupFileReadException(
        'Could not read that file yet. Wait for it to finish downloading in '
        'Files, then tap Restore again.',
      );
    }
    return bytes;
  }
}
