# Contributing to Redragon K743 Studio

Thank you for helping improve **Redragon K743 Studio**! This project is an independent, open-source community utility licensed under the [MIT License](LICENSE). All contributors are expected to follow our [Code of Conduct](CODE_OF_CONDUCT.md).

## Development Setup

### Prerequisites

- **Flutter SDK (stable channel)** with Dart SDK `^3.14.0`
- **WebHID development:** Google Chrome or Microsoft Edge
- **macOS desktop development:** Xcode & CocoaPods / Command Line Tools
- **Windows desktop development:** Visual Studio with the *Desktop development with C++* workload

### Getting Started

```bash
git clone https://github.com/wizofoz244/redragon-k743-studio.git
cd redragon-k743-studio
flutter pub get
```

Run the app on your target platform:

```bash
flutter run -d chrome   # WebHID
flutter run -d macos    # Native macOS (IOHIDManager)
flutter run -d windows  # Native Windows (Win32 FFI)
```

### Testing Without Physical Hardware

You do **not** need a physical K743SP-PRO-RGB keyboard to contribute UI, encoder, or protocol improvements:
- Click **Simulator Mode** in the top bar to exercise all 5 tabs against `MockK743Transport` (including live packet logs in the **Packets** tab).
- Unit tests cover both Wired USB (`PID 0x019D`, Report `0x09`) and 2.4GHz Wireless (`PID 0x0150`, Report `0x13`) flows via `MockK743Transport`.

## Hardware Safety & Clean-Room Rules

Because this application writes directly to keyboard flash memory, every pull request MUST uphold these invariants (see [AGENTS.md](AGENTS.md) and [docs/protocol.md](docs/protocol.md)):

1. **Read-Modify-Write (RMW) Only:** Never write zeroed `SetLED` (`0x04`) or `SetMatrix` (`0x03`/`0x01`) buffers. Preserve unknown bytes, validate magic footers (`0x5A 0xA5` / `00 00 5A A5`), and require explicit user confirmation before overwriting unread layers.
2. **Factory Reset Guardrail:** Wired (`0x11`) and 2.4GHz (`0x06`) factory reset commands must always require an explicit UI confirmation dialog.
3. **Concurrency Guard:** Gate all HID I/O behind `StudioController.isIoBusy` so TFT uploads and live animation streams cannot overlap with other HID commands.
4. **Clean-Room Interoperability:** Do **not** submit proprietary vendor binaries, firmware blobs, decompiled code, disassembly addresses, vendor icons/assets, or vendor internal class/file names. Describe observable USB HID wire behavior neutrally.
5. **Zero PII:** Do not include personal names, private emails, local home-directory filesystem paths, serial numbers, or credentials in code, tests, docs, or commit messages.

## Pull Request Workflow

1. Branch from `main` using a descriptive name (`feature/<topic>`, `fix/<topic>`, or `docs/<topic>`).
2. Run all verification checks locally before opening a PR:
   ```bash
   dart format --output=none --set-exit-if-changed lib/ test/
   dart analyze --fatal-infos
   flutter test
   flutter build web --release --pwa-strategy=none
   ```
   *(If you modified macOS or Windows native code, also verify `flutter build macos --release` or `flutter build windows --release`.)*
3. If your PR changes the app version, update `pubspec.yaml`, `lib/protocol/k743_constants.dart`, and `CHANGELOG.md` together (`test/version_consistency_test.dart` enforces alignment).
4. Fill out the [Pull Request Template](.github/PULL_REQUEST_TEMPLATE.md) clearly, noting which platforms and connection modes were tested.

## Security Issues

Please do **not** open public GitHub issues for security vulnerabilities. Report them privately according to [SECURITY.md](SECURITY.md).
