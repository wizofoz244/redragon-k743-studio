# Redragon K743 Studio

Cross-platform **WebHID-first** customization studio for the **Redragon Antonium K743SP-PRO-RGB** mechanical keyboard, built with Flutter and Dart.

> No proprietary Windows software required. Run directly in Chromium-based browsers (Chrome, Edge, Brave, Arc) via WebHID, or test offline with the built-in hardware simulator.

## Quickstart

```bash
flutter pub get
flutter run -d chrome
```

To build a static web bundle:

```bash
flutter build web
```

### Portable Windows WebHID Bundle

To package a self-contained `.zip` for Windows 10/11 PCs (Chrome or Edge, no Flutter install required on the Windows machine):

```bash
./scripts/package_windows_web.sh
```

This creates `dist/redragon-k743-studio-windows-web.zip`. Unzip it on Windows and double-click `Run-K743-Studio.bat` to start a local `http://localhost:8743/` server and launch Chrome/Edge.

### Connecting Your Keyboard

1. Switch the K743SP-PRO-RGB to **Wired USB-C** mode (or connect the **2.4GHz** receiver).
2. Open the app in Chrome / Edge / Brave / Arc (WebHID is not supported in Safari or Firefox).
3. Click **Connect Keyboard** and select the device (`VID 0x258A`, `PID 0x019D` or `0x0150`).
4. No hardware handy? Click **Simulator Mode** to explore all features and inspect generated HID packets offline.

## Features

- **TFT Screen & GIF Studio:** Import PNG/JPG/WebP/animated GIFs (or generate built-in test cards), crop/fit/zoom to 240x135, trim up to 80 frames, set frame delay, encode to Big-Endian RGB565, and stream to the keyboard with progress & cancel support.
- **1-Click Clock Sync:** Synchronize local date, time, and day-of-week to the keyboard's TFT clock (`cmd 0x0B`).
- **RGB & Per-Key Lighting:** Configure all 19 hardware lighting effects, brightness, speed, and color slots, plus an interactive 85-key painter for custom per-key RGB (mode 18).
- **Keymap & Layers:** Inspect and edit Base, FN1, FN2, and Tap layers across all 84 physical keys and the rotary knob.
- **Device Settings:** Adjust sleep timer, debounce level, tap delay, or trigger factory reset (with confirmation).
- **Live HID Packet Inspector:** View real-time TX/RX feature reports and input report ACKs for debugging and verification.

## Documentation

- [Protocol Specification](docs/protocol.md) — Verified `CDevG5KB` (`Fw=26`) USB HID wire format, framing, and command reference.
- [Architecture](docs/architecture.md) — Pluggable `K743Transport` design for WebHID now and native desktop FFI later.
- [Testing Guide](docs/testing.md) — Unit tests, widget tests, static analysis, and simulator verification.
- [Changelog](CHANGELOG.md) — Version history.
- [Agent Rules](AGENTS.md) — Repository invariants and protocol safety guardrails.
