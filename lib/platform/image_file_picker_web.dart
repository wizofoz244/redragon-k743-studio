import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

class PickedImageFile {
  const PickedImageFile({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;
}

Future<PickedImageFile?> pickImageFile() async {
  final input = web.document.createElement('input') as web.HTMLInputElement;
  input.type = 'file';
  input.accept = 'image/png,image/jpeg,image/gif,image/webp';
  input.style.display = 'none';
  web.document.body?.appendChild(input);

  final completer = Completer<PickedImageFile?>();

  void cleanup() {
    input.remove();
  }

  late final JSFunction onChange;
  late final JSFunction onCancel;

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

    final fileName = file.name;
    file.arrayBuffer().toDart.then((JSArrayBuffer ab) {
      cleanup();
      final bytes = ab.toDart.asUint8List();
      if (!completer.isCompleted) {
        completer.complete(PickedImageFile(name: fileName, bytes: bytes));
      }
    }).catchError((Object err) {
      cleanup();
      if (!completer.isCompleted) completer.completeError(err);
    });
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
