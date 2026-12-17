export 'web_hid_transport_stub.dart'
    if (dart.library.js_interop) 'web_hid_transport.dart'
    if (dart.library.io) 'desktop_hid_transport.dart';
