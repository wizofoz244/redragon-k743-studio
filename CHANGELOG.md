# Changelog

All notable changes to this project will be documented in this file.

## [0.4.0] - 2026-12-17

### Added
- **Native Windows Desktop HID (`WindowsFfiHidTransport`)**: Pure-Dart `dart:ffi` HID backend using `setupapi.dll`, `hid.dll`, and `kernel32.dll` for both Wired (`PID 0x019D`) and 2.4GHz Wireless (`PID 0x0150`), plus scaffolded `windows/` Flutter desktop runner.
- **Native macOS Desktop HID (`MacOsHidTransport` + `K743MacOsHidBridge.swift`)**: `IOHIDManager` (`IOKit.hid`) Swift bridge with USB HID entitlements (`com.apple.security.device.usb`).
- **GitHub Actions CI/CD (`.github/workflows/build.yml`)**: Automated unit tests, WebHID build, native Windows `.exe` zip (`windows-latest`), native macOS `.app` zip (`macos-latest`), and tagged GitHub Releases.

## [0.3.0] - 2026-12-16

### Fixed
- Aligned all 16 K743 hardware LED modes (`1..21`, `0`) with Wireshark USBPcap captures and `KB.ini` (`LedMask=0x22120`), including official Redragon mode names (`Fixed On` through `Self-Define` and `OFF`), `Self-Define` `buf[0x09] = 1` flag, and `0x493810` non-LowDelay `SetLED`/`GetLED` buffer offsets.
- Skipped unsupported `GetMatrix` (`0x41`) and `GetGame` (`0x42`) reads on 2.4GHz wireless for instant connection.
- Calibrated `LedEffectSimulator` animation speed (`speedMul`) to match physical keyboard pacing.

### Added
- **Custom Live Animation Stream (`Self-Define`)** with 5 built-in patterns (`Diagonal Wave`, `Rainbow Spiral`, `Breathing Gradient`, `Aurora Pulse`, `Cyber Sweep`), non-overlapping frame streaming (`0.5–2.0 FPS` on 2.4GHz, up to `20 FPS` on Wired USB), and a live **Play/Pause Preview** player.
- **Custom Keyframe Animation Builder (`My Keyframes`)** integrated with the Per-Key RGB Painter (`Add Frame from Painter`, `Update Frame`, `Delete Frame`, and `Smooth Blend` RGB interpolation).
- Per-channel R/G/B white-balance calibration for Per-Key RGB and the 7-slot hardware color palette.

## [0.2.0] - 2026-12-10

### Added
- Full **2.4GHz Wireless Dongle (`PID 0x0150` / `CDev3632`)** protocol support using 20-byte Report `0x13` Output/Input packets with 8-bit additive checksums and automatic wired vs 2.4GHz protocol routing.
- 2.4GHz wireless online check (`0x07`), password check (`0x05`), clock sync (`0x0B`), LED/settings (`0x44`/`0x04`), RGB table (`0x49`/`0x09`), per-key RGB (`0x42`/`0x02`), 4-layer keymap (`0x41`/`0x01`), and factory reset (`0x06`).
- `MockK743Transport` 2.4GHz wireless simulation mode and full `CDev3632` unit test coverage.
- Color slot swatches (`1`–`7` and `Rainbow`), app version/build badge (`v0.2.0+2`), and live software-simulated keyboard mode preview (`LedEffectSimulator`) in the Lighting tab.
- Updated `Run-K743-Studio.bat` to prefer Python/Node HTTP servers before PowerShell on locked-down Windows systems.

## [0.1.0] - 2026-12-08

### Added
- Initial **Redragon K743 Studio** Flutter Web (WebHID-first) application.
- Complete `CDevG5KB` (`Fw=26`) USB HID protocol client supporting password check (`0x82`), clock sync (`0x0B`), LED/settings read-modify-write (`0x84`/`0x04`), RGB color table (`0x8A`/`0x0A`), per-key custom RGB (`0x86`/`0x06`), 4-layer keymap editor (`0x83`/`0x03`), 240x135 Big-Endian RGB565 TFT image/GIF streaming (`0x0D`/`0x0C` with chunk ACKs and cancellation), and factory reset (`0x11`).
- Chrome WebHID transport (`dart:js_interop`) and full in-memory `MockK743Transport` simulator.
- 5-tab Studio UI: Screen & GIF Studio, RGB & Per-Key Lighting, Keymap & Layers, Device Settings, and Live HID Packet Inspector.
- Protocol, RGB565 encoder, widget, and version consistency tests.
