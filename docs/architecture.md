# Architecture

Redragon K743 Studio separates transport, binary protocol, state management, and UI so the exact same protocol and UI layers run in Chrome WebHID today and can adopt a native desktop `hidapi` FFI transport later.

```
lib/
├── protocol/           # Pure Dart binary protocol, layout tables, RGB565 encoder, transports
│   ├── k743_constants.dart
│   ├── k743_layout.dart
│   ├── hid_packet_log.dart
│   ├── k743_transport.dart        # Abstract K743Transport + MockK743Transport
│   ├── web_hid_transport.dart     # Chrome WebHID (dart:js_interop)
│   ├── web_hid_transport_stub.dart
│   ├── rgb565_encoder.dart        # RGBA -> Big-Endian RGB565 & dart:ui GIF/image rasterizer
│   └── k743_protocol.dart         # High-level commands + Read-Modify-Write safety
├── platform/           # Conditional platform helpers (Web file picker + stub)
├── state/              # ChangeNotifier studio state & upload cancellation
└── ui/                 # 5-tab Material 3 dark studio UI + 85-key interactive canvas
```

## Transport Abstraction

`K743Transport` exposes four primitives:
- `connect()` / `disconnect()`
- `sendFeatureReport(int reportId, Uint8List data)` (accepts full 520-byte report; WebHID strips `reportId` before calling `HIDDevice.sendFeatureReport`)
- `receiveFeatureReport(int reportId)` (returns normalized 520-byte `Uint8List`)
- `Stream<Uint8List> get inputReports` (returns normalized 8-byte `Uint8List` ACK reports)

Both `WebHidTransport` and `MockK743Transport` log all traffic into a shared `ValueNotifier<List<HidPacketLogEntry>>` ring buffer displayed in the **Packet Inspector** tab.
