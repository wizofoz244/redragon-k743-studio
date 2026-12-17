import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const int _maxImageFileBytes = 25 * 1024 * 1024;

class PickedImageFile {
  const PickedImageFile({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;
}

Future<PickedImageFile?> pickImageFile() async {
  final input = web.document.createElement('input') as web.HTMLInputElement;
  input.type = 'file';
  input.accept = 'image/png,image/jpeg,image/gif,image/webp,image/bmp';
  input.style.display = 'none';
  web.document.body?.appendChild(input);

  final completer = Completer<PickedImageFile?>();

  late final JSFunction onChange;
  late final JSFunction onCancel;

  void cleanup() {
    input.removeEventListener('change', onChange);
    input.removeEventListener('cancel', onCancel);
    input.remove();
  }

  onChange = ((web.Event _) {
    final files = input.files;
    if (files == null || files.length == 0) {
      cleanup();
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final file = files.item(0);
    if (file == null) {
      cleanup();
      if (!completer.isCompleted) completer.complete(null);
      return;
    }

    if (file.size > _maxImageFileBytes) {
      cleanup();
      if (!completer.isCompleted) {
        completer.completeError(
          StateError('Image exceeds the 25 MB maximum size limit.'),
        );
      }
      return;
    }

    final fileName = file.name;
    unawaited(() async {
      try {
        final ab = await file.arrayBuffer().toDart;
        cleanup();
        final bytes = ab.toDart.asUint8List();
        if (bytes.length > _maxImageFileBytes) {
          if (!completer.isCompleted) {
            completer.completeError(
              StateError('Image exceeds the 25 MB maximum size limit.'),
            );
          }
          return;
        }
        if (!completer.isCompleted) {
          completer.complete(PickedImageFile(name: fileName, bytes: bytes));
        }
      } catch (err) {
        cleanup();
        if (!completer.isCompleted) completer.completeError(err);
      }
    }());
  }).toJS;

  onCancel = ((web.Event _) {
    cleanup();
    if (!completer.isCompleted) completer.complete(null);
  }).toJS;

  input.addEventListener('change', onChange);
  input.addEventListener('cancel', onCancel);
  input.click();

  return completer.future;
}
