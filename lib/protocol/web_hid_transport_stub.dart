import 'package:flutter/foundation.dart';

import 'k743_transport.dart';

bool get isWebHidSupported => false;

K743Transport createWebHidTransport({VoidCallback? onUnexpectedDisconnect}) {
  throw UnsupportedError('WebHID is only supported on web browsers.');
}
