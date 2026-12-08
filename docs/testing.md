# Testing Guide

## Static Analysis

```bash
dart analyze
```

Expected: `No issues found!`

## Automated Test Suite

Run all unit, widget, and version consistency tests:

```bash
flutter test
```

### Targeted Suites

- **Protocol & Framing (`test/k743_protocol_test.dart`):** Verifies `GetPassword`, `SyncClock` byte packing, multi-packet `AccessData` chunking, `GetLED`/`SetLED` Read-Modify-Write + `0x5A 0xA5` validation, `SetGame` planar R/G/B layout, `SetMatrix` keycodes + footer, and `0x0D`/`0x0C` GIF streaming with ACK matching and cancellation.
- **RGB565 Encoder (`test/rgb565_encoder_test.dart`):** Verifies Big-Endian RGB565 conversion for primary colors, white/black, and 240x135 (`64,800` bytes) output dimensions.
- **UI Smoke & Navigation (`test/widget_test.dart`):** Boots `K743StudioApp`, activates Simulator Mode, exercises all 5 tabs, and verifies zero layout overflows or runtime exceptions.
- **Version Consistency (`test/version_consistency_test.dart`):** Ensures `pubspec.yaml` version matches the latest entry in `CHANGELOG.md`.

## Web Production Build Check

```bash
flutter build web
```
