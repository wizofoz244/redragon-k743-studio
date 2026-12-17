# Redragon K743 Studio

[![Build, Test & Release](https://github.com/wizofoz244/redragon-k743-studio/actions/workflows/build.yml/badge.svg)](https://github.com/wizofoz244/redragon-k743-studio/actions/workflows/build.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-Web%20%7C%20macOS%20%7C%20Windows-02569B.svg)](https://flutter.dev)

An **unofficial, open-source** cross-platform customization studio for the **Redragon Antonium K743SP-PRO-RGB** mechanical keyboard, built with Flutter and Dart.

Run natively on **macOS** and **Windows**, run directly in Chromium-based browsers via **WebHID**, or explore every feature offline using the built-in **Simulator Mode**. 100% local execution with zero telemetry and zero vendor driver installation.

> [!IMPORTANT]
> **Unofficial Project & Hardware Risk Notice**
> This project is an independent, community-developed open-source utility and is **not affiliated with, endorsed by, or supported by Redragon**. "Redragon" and product model names are trademarks of their respective owners, used strictly for hardware compatibility identification.
>
> Writing configuration data to keyboard flash memory is performed **at your own risk**. While this studio enforces Read-Modify-Write safety, magic-footer validation, and confirmation dialogs for factory resets, improper interruption or incompatible firmware revisions could cause unintended keyboard behavior or require a hardware factory reset (`Fn + Esc`).

---

## Supported Platforms & Connection Modes

### Platform Matrix

| Platform | Transport Backend | Wired USB-C (`PID 0x019D`) | 2.4GHz Dongle (`PID 0x0150`) | Local Image/GIF Import | Distribution |
| :--- | :--- | :---: | :---: | :---: | :--- |
| **Web (Chromium)** | WebHID (`navigator.hid`) | Yes | Yes | Yes (up to 25 MB) | Hosted Web / Local Server / Portable Windows ZIP |
| **macOS Desktop** | Native `IOHIDManager` (Swift bridge) | Yes | Yes | Yes (`NSOpenPanel`, up to 25 MB) | Prebuilt `.app` ZIP (GitHub Releases) or source |
| **Windows Desktop** | Native Win32 HID (`dart:ffi`) | Yes | Yes | Yes (`GetOpenFileNameW`, up to 25 MB) | Prebuilt `.exe` ZIP (GitHub Releases) or source |
| **Offline Simulator** | In-memory `MockK743Transport` | Simulated | Simulated | Yes | Built into all platforms |

*Browser note: WebHID requires a Chromium-based browser (Google Chrome, Microsoft Edge, Brave, Arc). Safari and Firefox do not support WebHID.*

### Wired USB-C vs. 2.4GHz Wireless Feature Matrix

| Feature | Wired USB-C (`PID 0x019D`, Report `0x09`) | 2.4GHz Wireless (`PID 0x0150`, Report `0x13`) |
| :--- | :---: | :---: |
| Clock & Date Sync (`0x0B`) | Yes | Yes |
| 16 Hardware LED Modes, Brightness, Speed, Color Palette | Yes | Yes |
| Per-Key RGB Painter (`Self-Define`, Mode `21`) | Read & Write | Write-only (hardware skips read) |
| Custom Live Animation Stream & `My Keyframes` | Up to `20 FPS` | `0.5–2.0 FPS` |
| Per-Channel R/G/B White-Balance Calibration | Yes | Yes |
| 4-Layer Keymap Editor (`Base`, `FN1`, `FN2`, `Tap`) | Read & Write (RMW) | Write-only (prompts confirmation before overwriting unread layer) |
| Device Settings (Sleep, Debounce, Tap Delay) | Yes | Yes |
| Factory Reset (confirmation dialog required) | Yes (`cmd 0x11`) | Yes (`cmd 0x06`) |
| 240x135 TFT Image & Animated GIF Upload (`0x0D`/`0x0C`) | Yes | No (hardware requires Wired USB-C) |

---

## Features

- **TFT Screen & GIF Studio:** Import PNG, JPG, WebP, BMP, or animated GIFs (up to 25 MB on Web, macOS, and Windows) or load built-in animated presets (`Preset: Crimson Pulse` and `Preset: Cyber Wave`). Crop/fit/zoom to `240x135`, trim up to 80 frames, tune frame delay (`30–1000 ms`), encode to Big-Endian RGB565, and stream to the keyboard over USB-C with per-chunk ACK verification, live progress, and cancel support.
- **1-Click Clock Sync:** Synchronize local system date, time, and day-of-week to the keyboard's TFT clock (`cmd 0x0B`) over both Wired USB-C and 2.4GHz wireless.
- **RGB Lighting, Live Preview & Custom Animations:**
  - Configure all **16 verified hardware LED modes** (`Fixed On` through `Self-Define` and `OFF`), brightness, speed, and 7-slot + Rainbow color selection with a live software-simulated keyboard preview (`LedEffectSimulator`).
  - Paint custom layouts on an interactive 85-key canvas for **`Self-Define` (`hwMode 21`)**.
  - Stream real-time host-driven animations via **Custom Live Animation Stream** with 5 procedural patterns (`Diagonal Wave`, `Rainbow Spiral`, `Breathing Gradient`, `Aurora Pulse`, `Cyber Sweep`) or build multi-frame animations with **`My Keyframes`** and **Smooth Blend** RGB interpolation.
  - Calibrate physical LED tint with per-channel R/G/B white-balance gains across both Per-Key RGB and the 7-slot hardware palette.
- **Keymap & Layers:** Inspect and edit `Base`, `FN1`, `FN2`, and `Tap` layers across all 84 physical keys and the rotary knob (`K85`), protected by Read-Modify-Write safeguards and explicit overwrite confirmation for unread layers.
- **Device Settings & Safety:** Adjust sleep timer, debounce level, and tap delay, verify hardware identity, inspect open-source license attributions, or trigger Factory Reset behind an explicit confirmation dialog.
- **Live HID Packet Inspector:** Inspect real-time TX/RX feature, output, and input reports (both 520-byte Wired and 20-byte 2.4GHz frames) for debugging and protocol verification.

---

## Installation & Quickstart

### Option 1: Prebuilt Desktop Releases (Recommended)

Download the latest release archive from **GitHub Releases** and verify its SHA-256 checksum against `SHA256SUMS.txt`:

- **macOS:** Download `redragon-k743-studio-v<version>-macos.zip`, unzip, and move `redragon_k743_studio.app` to Applications.
- **Windows:** Download `redragon-k743-studio-v<version>-windows-x64.zip`, unzip to a folder, and launch `redragon_k743_studio.exe`.
- **WebHID Bundle:** Download `redragon-k743-studio-v<version>-web.zip` to self-host or serve locally over `http://localhost`.

### Option 2: Portable Windows WebHID Bundle

To package a self-contained `.zip` for Windows 10/11 PCs using Chrome or Edge (no Flutter installation required on the target machine):

```bash
./scripts/package_windows_web.sh --rebuild
```

Unzip the generated archive on Windows and double-click `Run-K743-Studio.bat`. It starts a loopback-only (`127.0.0.1`) HTTP server via Python (or PowerShell fallback) across ports `8743..8753` and opens K743 Studio in Chrome or Edge. See [scripts/windows/README-WINDOWS.txt](scripts/windows/README-WINDOWS.txt) for details.

### Option 3: Build & Run from Source

**Prerequisites:**
- Flutter SDK (stable channel) with Dart SDK `^3.14.0`
- For macOS desktop: Full Xcode installation (plus Xcode command-line tools)
- For Windows desktop: Visual Studio with "Desktop development with C++"
- For WebHID: Google Chrome or Microsoft Edge

```bash
flutter pub get

# WebHID (Chrome)
flutter run -d chrome

# Native macOS Desktop
flutter run -d macos

# Native Windows Desktop
flutter run -d windows
```

Production builds:

```bash
flutter build web --release --pwa-strategy=none
flutter build macos --release
flutter build windows --release
```

### Connecting Your Keyboard

1. Connect your **Redragon K743SP-PRO-RGB** via **Wired USB-C** (`VID 0x258A`, `PID 0x019D`) or plug in the **2.4GHz wireless dongle** (`VID 0x258A`, `PID 0x0150`, with the keyboard awake).
2. Close the official vendor software if running in the system tray to prevent exclusive HID contention.
3. Click **Connect Keyboard** in the top bar (in WebHID mode, select the `VID 0x258A` vendor interface in the browser prompt).
4. No keyboard connected? Click **Simulator Mode** to test all 5 tabs and inspect live HID packets offline.

---

## Permissions & Troubleshooting

- **WebHID (Chrome / Edge / Brave / Arc):**
  - WebHID only works in secure contexts (`https://` or `http://localhost`).
  - If the picker shows no device, verify the keyboard is not in Bluetooth mode (Bluetooth HID is not supported for vendor config commands) and unplug/replug USB-C or the 2.4GHz receiver.
- **macOS Desktop:**
  - **Unsigned app / Gatekeeper:** Release `.app` bundles are ad-hoc signed rather than Apple-notarized. On first launch, right-click the app and choose **Open** (or allow it in **System Settings -> Privacy & Security**).
  - **Input Monitoring / USB Access:** If `IOHIDManagerOpen` or `IOHIDDeviceOpen` reports a permission error, grant **Input Monitoring** access to **Redragon K743 Studio** in **System Settings -> Privacy & Security -> Input Monitoring**, then quit and reopen the app.
- **Windows Desktop & WebHID:**
  - **Exclusive HID lock:** Close any official vendor keyboard utility from the system tray before connecting.
  - **Windows SmartScreen:** Unsigned `.exe` builds may display a SmartScreen prompt; verify the download against `SHA256SUMS.txt` from the GitHub Release before proceeding.
- **2.4GHz Wireless Notes:**
  - If connection reports the keyboard is asleep/offline, press any key on the keyboard to wake the radio link and click **Connect Keyboard** again.
  - Switch to **Wired USB-C** whenever uploading TFT images/GIFs or reading existing keymap layers and per-key colors back from flash.

---

## Documentation

- [Protocol Specification](docs/protocol.md) — Verified Wired USB HID (`Report 0x09`) and 2.4GHz Wireless HID (`Report 0x13`) wire format, framing, LED buffer layout, and command reference.
- [Architecture](docs/architecture.md) — Pluggable `K743Transport` design across WebHID, macOS `IOHIDManager`, Windows Win32 `dart:ffi`, and `MockK743Transport`.
- [Testing Guide](docs/testing.md) — Formatting, static analysis, unit/widget test suites, desktop build checks, and CI gates.
- [Changelog](CHANGELOG.md) — Release history.
- [Agent & Contributor Invariants](AGENTS.md) — Protocol safety guardrails and verification checklist.
- [Contributing Guide](CONTRIBUTING.md) — Development setup, PR workflow, and clean-room rules.
- [Security Policy](SECURITY.md) — Privacy guarantees, binary trust, and private vulnerability reporting.
- [Code of Conduct](CODE_OF_CONDUCT.md) — Community participation standards.
- [Third-Party Licenses](THIRD_PARTY_LICENSES.md) — Dependency and attribution notices.

---

## License

Licensed under the [MIT License](LICENSE). See [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) (or the in-app **Settings -> Open-Source Licenses** viewer) for third-party notices.
