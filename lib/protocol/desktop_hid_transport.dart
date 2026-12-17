import 'dart:io';
import 'package:flutter/foundation.dart';
import 'k743_transport.dart';
import 'macos_hid_transport.dart';
import 'windows_hid_transport.dart';

bool get isWebHidSupported => Platform.isWindows || Platform.isMacOS;

K743Transport createWebHidTransport({VoidCallback? onUnexpectedDisconnect}) {
  if (Platform.isWindows) {
    return WindowsFfiHidTransport(
      onUnexpectedDisconnect: onUnexpectedDisconnect,
    );
  }
  if (Platform.isMacOS) {
    return MacOsHidTransport(
      onUnexpectedDisconnect: onUnexpectedDisconnect,
    );
  }
  throw UnsupportedError(
    'Native HID transport is supported on Windows and macOS desktop.',
  );
}
