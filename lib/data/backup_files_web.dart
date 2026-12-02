import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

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

  /// Uses a plain <input type=file> + FileReader instead of file_picker.
  ///
  /// On iOS the plugin could resolve with a file whose blob/bytes were not
  /// readable yet (iCloud placeholders, standalone web apps), which showed the
  /// "try again" message even repeatedly. Reading the File object directly is
  /// the same path a normal web upload uses and is reliable inside the PWA.
  @override
  Future<Uint8List?> pick() {
    final completer = Completer<Uint8List?>();
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..style.display = 'none';
    var finished = false;

    void finish(Uint8List? bytes) {
      if (finished) return;
      finished = true;
      input.remove();
      if (!completer.isCompleted) completer.complete(bytes);
    }

    input.addEventListener(
      'change',
      ((web.Event _) {
        final files = input.files;
        if (files == null || files.length == 0) {
          finish(null);
          return;
        }
        final file = files.item(0);
        if (file == null) {
          finish(null);
          return;
        }
        final reader = web.FileReader();
        reader.addEventListener(
          'load',
          ((web.Event _) {
            final result = reader.result;
            if (result == null) {
              finish(null);
              return;
            }
            finish((result as JSArrayBuffer).toDart.asUint8List());
          }).toJS,
        );
        reader.addEventListener('error', ((web.Event _) => finish(null)).toJS);
        reader.readAsArrayBuffer(file);
      }).toJS,
    );
    input.addEventListener('cancel', ((web.Event _) => finish(null)).toJS);

    // Fallback for browsers without the cancel event: once the window is
    // focused again with no selection, treat it as cancelled.
    void onFocus(web.Event _) {
      Future<void>.delayed(const Duration(milliseconds: 800), () {
        if (finished) return;
        final files = input.files;
        if (files == null || files.length == 0) finish(null);
      });
    }

    web.window.addEventListener('focus', onFocus.toJS);
    web.document.body?.append(input);
    input.click();

    return completer.future.whenComplete(() {
      web.window.removeEventListener('focus', onFocus.toJS);
    });
  }
}
