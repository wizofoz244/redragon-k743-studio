# Agent & Contributor Guidelines

## Protocol Safety Invariants

1. **Read-Modify-Write for LED & Matrix Configs:**
   - Never construct a `SetLED` (`0x04`) 128-byte buffer or `SetMatrix` (`0x03`) 512-byte buffer from all-zeros when modifying individual fields or keys. Always read the existing device buffer (`GetLED` `0x84` / `GetMatrix` `0x83`), mutate only the target offsets, and preserve unknown/firmware-specific bytes.
2. **Magic Footer Validation:**
   - `GetLED` (`0x84`) responses MUST be validated for `buf[0x7E] == 0x5A && buf[0x7F] == 0xA5` (retry up to 4x on mismatch) before mutating or writing back.
   - `SetLED` writes must preserve `0x5A 0xA5` at `0x7E..0x7F`.
   - `SetLedRgbTab` (`0x0A`) writes must include `0x5A 0xA5` at `0x1FE..0x1FF`.
   - `SetMatrix` (`0x03`) writes must include `0x00, 0x00, 0x5A, 0xA5` at `508..511`.
3. **WebHID Report ID Stripping:**
   - Chrome's `HIDDevice.sendFeatureReport(reportId, data)` prepends `reportId` (`0x09`) automatically; pass **519** bytes (bytes `1..519` of the 520-byte frame). Normalize incoming `receiveFeatureReport` and `inputreport` views to canonical 520-byte / 8-byte `Uint8List` buffers at the transport boundary.
4. **Factory Reset Guardrail:**
   - Command `0x11` (`ResetDevice`) must always sit behind an explicit user confirmation dialog in the UI.

## Verification Commands

```bash
dart analyze
flutter test
flutter build web
```

- Run targeted tests immediately after modifying protocol or encoder files:
  ```bash
  flutter test test/k743_protocol_test.dart test/rgb565_encoder_test.dart
  ```
- Keep `pubspec.yaml` and `CHANGELOG.md` versions synchronized (enforced by `test/version_consistency_test.dart`).
- Keep all docs, tests, and fixtures free of personal identifying information (zero PII).
