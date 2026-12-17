# Architecture

Redragon K743 Studio cleanly separates transport I/O, binary HID protocol encoding, software LED simulation, state management, and Material 3 UI so the exact same protocol and UI codebase runs across **WebHID**, **native macOS**, **native Windows**, and the offline **hardware simulator**.

```text
lib/
├── main.dart                         # App shell, responsive NavigationRail/NavigationBar, top bar
├── protocol/                         # Pure-Dart HID protocol, layout tables, encoders, transports
│   ├── k743_constants.dart           # VID/PID, report sizes, opcodes, version constants
│   ├── k743_layout.dart              # 85-key physical canvas coordinates, matrix indices, 16 LED modes
│   ├── hid_packet_log.dart           # Bounded ring buffer (HidPacketLogBuffer) for Packet Inspector
│   ├── k743_transport.dart           # K743Transport interface, K743WirelessPacket codec, MockK743Transport
│   ├── web_hid_factory.dart          # Conditional export: Web (js_interop) vs Desktop (dart:io)
│   ├── web_hid_transport.dart        # Chromium WebHID transport (dart:js_interop)
│   ├── web_hid_transport_stub.dart   # Fallback stub for unsupported platforms
│   ├── desktop_hid_transport.dart    # Desktop factory dispatching to macOS or Windows transport
│   ├── macos_hid_transport.dart      # macOS MethodChannel/EventChannel bridge client
│   ├── windows_hid_transport.dart    # Pure-Dart Win32 HID FFI transport (overlapped reader isolate)
│   ├── rgb565_encoder.dart           # RGBA -> Big-Endian RGB565 & dart:ui image/GIF rasterizer
│   ├── led_effect_simulator.dart     # Software preview for 16 HW modes + 5 patterns + keyframe blending
│   └── k743_protocol.dart            # High-level Wired (0x09) + 2.4GHz (0x13) client & RMW safety
├── platform/                         # Conditional file pickers (Web DOM, macOS NSOpenPanel, Windows FFI)
│   ├── image_file_picker.dart
│   ├── image_file_picker_web.dart
│   ├── image_file_picker_desktop.dart
│   └── image_file_picker_stub.dart
├── state/
│   └── studio_controller.dart        # ChangeNotifier state, isIoBusy gating, RMW & animation streaming
└── ui/
    ├── tabs/                         # ScreenStudio, Lighting, Keymap, Settings, PacketInspector
    └── widgets/
        └── keyboard_canvas.dart      # Interactive 85-key painter & keymap selector canvas

macos/Runner/
└── K743MacOsHidBridge.swift          # IOKit IOHIDManager bridge & NSOpenPanel file picker

windows/runner/
└── main.cpp                          # Win32 runner shell & DLL search-path hardening
```

## Transport Abstraction (`K743Transport`)

`K743Transport` (`lib/protocol/k743_transport.dart`) exposes five I/O primitives plus reactive metadata and packet logs:

- `connect()` / `disconnect()` — device discovery, open/close lifecycle, and unexpected-disconnect callbacks.
- `sendFeatureReport(int reportId, Uint8List fullReport520)` — sends canonical 520-byte Wired Report `0x09` packets (index `0 == reportId`).
- `receiveFeatureReport(int reportId)` — receives a normalized 520-byte Wired feature report.
- `sendOutputReport(int reportId, Uint8List fullReport)` — sends canonical 20-byte 2.4GHz Wireless Report `0x13` packets.
- `Stream<Uint8List> get inputReports` — streams normalized 8-byte Wired ACK reports (`0x09`) or 20-byte 2.4GHz response/ACK reports (`0x13`).

### Transport Implementations

| Transport | Platform | Underlying API | Input Report Handling |
| :--- | :--- | :--- | :--- |
| `WebHidTransport` | Chromium Web | `navigator.hid` (`dart:js_interop`) | Strips byte `0` on TX (`519B` / `19B`); prepends `reportId` on RX normalization |
| `MacOsHidTransport` | macOS | Swift `K743MacOsHidBridge` (`IOKit.hid` `IOHIDManager`) over `io.github.wizofoz244.k743studio/hid` & `/hid_events` | Pinned `UnsafeMutablePointer<UInt8>` callback buffer; normalized to canonical frame sizes |
| `WindowsFfiHidTransport` | Windows | Pure-Dart `dart:ffi` against System32 `setupapi.dll`, `hid.dll`, `kernel32.dll` | Dedicated Dart `Isolate` with overlapped cancelable `ReadFile` I/O (`FILE_FLAG_OVERLAPPED`) |
| `MockK743Transport` | All / Tests | In-memory device flash emulation | Emulates both Wired (`0x019D`) and 2.4GHz (`0x0150`) state, ACKs, and failure modes |

All four transports record TX/RX traffic into `HidPacketLogBuffer` exposed via `ValueNotifier<List<HidPacketLogEntry>> logs`, rendered in real time by the **Packets** tab.

## Protocol, Simulation & State Flow

1. **`K743Protocol`** inspects `transport.isWireless24g` and automatically routes commands over either 520-byte Wired feature reports (`Report 0x09`) or 20-byte chunked 2.4GHz output/input reports (`Report 0x13` with additive checksums and ACK retries).
2. **`StudioController`** coordinates all HID operations behind `isIoBusy` (`_busy || _uploadingScreen || _streamingCustomPattern`) to prevent overlapping transfers, enforces Read-Modify-Write for LED and keymap writes, tracks `_loadedMatrixLayers` so unread layers require explicit confirmation before overwriting, and drives non-overlapping frame streaming for `Self-Define` live animations.
3. **`LedEffectSimulator`** provides deterministic pure-Dart approximations of all 16 hardware LED modes, 5 host-streamed procedural patterns, and linear RGB interpolation for user-authored `My Keyframes` sequences.
4. **`Rgb565Encoder`** decodes still images and animated GIFs via `dart:ui`, applies user fit/zoom/background settings at `240x135`, and packs Big-Endian RGB565 (`64,800` bytes/frame).
