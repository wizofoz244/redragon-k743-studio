# Agent & Contributor Guidelines

## Protocol Safety Invariants

1. **Read-Modify-Write for LED & Matrix Configs (Wired & 2.4GHz):**
   - Never construct a `SetLED` (`0x04`) 128-byte buffer or `SetMatrix` (`0x03` wired / `0x01` 2.4GHz) 512-byte buffer from all-zeros when modifying individual fields or keys.
   - Always read the existing device buffer (`GetLED` `0x84` wired / `0x44` 2.4GHz; `GetMatrix` `0x83` wired), mutate only the target offsets, and preserve unknown/firmware-specific bytes.
   - Because physical K743 firmware treats matrix layers as write-only on 2.4GHz, track loaded layers (`_loadedMatrixLayers`) and require explicit user confirmation before overwriting any unread layer.
2. **Magic Footer & Checksum Validation:**
   - `GetLED` (`0x84` wired / `0x44` 2.4GHz) responses MUST be validated for `buf[0x7E] == 0x5A && buf[0x7F] == 0xA5` (retry up to 4x on mismatch) before mutating or writing back.
   - `SetLED` writes must preserve `0x5A 0xA5` at `0x7E..0x7F` and set `buf[0x09] = 0x01` only for `Self-Define` (`hwMode 21`).
   - `SetLedRgbTab` (`0x0A` wired / `0x09` 2.4GHz) writes must include `0x5A 0xA5` at `0x1FE..0x1FF`.
   - `GetMatrix` / `SetMatrix` (`0x83`/`0x03` wired, `0x01` 2.4GHz) buffers must validate/include `0x00, 0x00, 0x5A, 0xA5` at `508..511`.
   - 2.4GHz 20-byte Report `0x13` TX packets must carry the 8-bit additive checksum `(sum(byte[0..18])) & 0xFF` at byte `19`.
3. **Transport Framing & Normalization:**
   - **WebHID:** Chrome's `HIDDevice.sendFeatureReport(reportId, data)` and `sendReport(reportId, data)` prepend `reportId` automatically; strip byte `0` (`519` bytes for Report `0x09` feature reports, `19` bytes for Report `0x13` output reports). Normalize incoming `receiveFeatureReport` and `inputreport` views to canonical 520-byte / 8-byte / 20-byte `Uint8List` buffers at the transport boundary.
   - **macOS (`IOHIDManager`):** Always pass a persistent pinned buffer (`UnsafeMutablePointer<UInt8>`) to `IOHIDDeviceRegisterInputReportCallback`, unregister callbacks before closing, unschedule run-loop on every exit/error path, and normalize report buffers on the Dart boundary.
   - **Windows (`dart:ffi`):** Pass full report buffers including Report ID at byte `0`, load `hid.dll`/`setupapi.dll`/`comdlg32.dll` from `%SystemRoot%\System32`, and use overlapped cancelable I/O so disconnect deterministically frees handles and native buffers.
4. **Concurrency & Factory Reset Guardrails:**
   - Gate all HID reads/writes behind `StudioController.isIoBusy` so TFT uploads and custom pattern streams cannot race with other HID commands.
   - Factory Reset (`0x11` wired / `0x06` 2.4GHz) must always sit behind an explicit user confirmation dialog in the UI.
5. **Clean-Room & Zero-PII Standards:**
   - Never commit proprietary vendor binaries, firmware dumps, vendor icons/assets, disassembly addresses, or vendor internal class/file names. Describe observable USB HID wire behavior neutrally.
   - Keep all code, docs, tests, fixtures, and commit metadata strictly free of personal identifying information (zero PII).

## Verification Commands

```bash
dart format --output=none --set-exit-if-changed lib/ test/
dart analyze --fatal-infos
flutter test
flutter build web --release --pwa-strategy=none
```

- On desktop hosts, also verify the native target:
  ```bash
  flutter build macos --release   # macOS
  flutter build windows --release # Windows
  ```
- Run targeted tests immediately after modifying protocol, encoder, simulator, or controller files:
  ```bash
  flutter test test/k743_protocol_test.dart test/rgb565_encoder_test.dart test/led_effect_simulator_test.dart test/studio_controller_test.dart test/version_consistency_test.dart
  ```
- Keep `pubspec.yaml`, `CHANGELOG.md`, and `K743Constants` (`appVersion` / `buildNumber` in `lib/protocol/k743_constants.dart`) synchronized (enforced by `test/version_consistency_test.dart`).
