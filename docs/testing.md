# Testing Guide

## Formatting & Static Analysis

Run these before every commit or pull request (both are enforced in CI):

```bash
dart format --output=none --set-exit-if-changed lib/ test/
dart analyze --fatal-infos
```

Expected: exit code `0` and `No issues found!`.

## Automated Test Suite

Run all unit, controller, simulator, widget, and version consistency tests:

```bash
flutter test
```

### Targeted Suites

- **Protocol & Framing (`test/k743_protocol_test.dart`):**
  - **Wired USB HID (`Report 0x09`):** Verifies handshake password (`0x82`), `SyncClock` (`0x0B`) byte packing, multi-packet chunking, `GetLED`/`SetLED` Read-Modify-Write + `0x5A 0xA5` validation and retry, `SetGame` planar R/G/B layout, `SetMatrix` keycodes + `00 00 5A A5` footer validation, and `0x0D`/`0x0C` GIF streaming with ACK matching and mid-transfer cancellation.
  - **2.4GHz Wireless HID (`Report 0x13`):** Verifies 8-bit additive checksums, online check (`0x07`), password (`0x05`), clock sync (`0x0B`), multi-packet LED RMW (`0x44`/`0x04`), per-key RGB (`0x42`/`0x02`), matrix layers (`0x41`/`0x01`), NACK/timeout/stream-close error handling, `UnsupportedError` on wireless TFT upload, and white-balance palette calibration (`calibrateRgb24` / `buildCalibratedRgbTable`).
- **LED Effect Simulator (`test/led_effect_simulator_test.dart`):** Verifies Off/zero-brightness output, `Fixed On` palette & white-balance gains, `Self-Define` delegation, non-empty 84-key frames across all 16 hardware modes, all 5 procedural custom live-stream patterns, and `sampleKeyframeSequence` interpolation.
- **RGB565 Encoder (`test/rgb565_encoder_test.dart`):** Verifies Big-Endian RGB565 conversion for primary colors, white/black, `240x135` (`64,800` bytes) built-in animation presets, and image decoding/rasterization.
- **Studio Controller & Packet Log (`test/studio_controller_test.dart`):** Verifies connection/disconnection lifecycle, unexpected-disconnect cleanup, `SetMatrix` RMW and unread-layer write guards, `isIoBusy` concurrency gating, `uploadPerKeyRgb` error propagation, frame delay clamping (`30..1000 ms`), keyframe editing, factory reset, and `HidPacketLogBuffer` ordering/capacity.
- **UI Smoke & Navigation (`test/widget_test.dart`):** Boots `K743StudioApp`, exercises Simulator Mode across all 5 tabs, verifies narrow-viewport `NavigationBar`, 2.4GHz wireless indicators, TFT delay slider bounds, Factory Reset confirmation dialog, and the Open-Source Licenses viewer.
- **Version Consistency (`test/version_consistency_test.dart`):** Ensures `pubspec.yaml` version and build number match both the latest entry in `CHANGELOG.md` and `K743Constants.appVersion` / `K743Constants.buildNumber`.

## Production Build Checks

```bash
# WebHID bundle
flutter build web --release --pwa-strategy=none

# Native macOS desktop app (on macOS)
flutter build macos --release

# Native Windows desktop app (on Windows)
flutter build windows --release
```

## Continuous Integration (`.github/workflows/build.yml`)

Every push and pull request runs:
1. **`test` (Ubuntu):** `dart format` check, `dart analyze --fatal-infos`, and `flutter test`.
2. **`build_web` (Ubuntu):** Release WebHID bundle (`--pwa-strategy=none`).
3. **`build_windows` (Windows):** Release native `.exe` desktop zip.
4. **`build_macos` (macOS):** Release native `.app` desktop zip.
5. **`release` (on `v*` tags):** Verifies the git tag matches `pubspec.yaml`, publishes versioned archives, and attaches `SHA256SUMS.txt`.
