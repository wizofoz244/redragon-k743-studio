# Changelog

All notable changes to this project will be documented in this file.

## [0.1.0] - 2026-12-08

### Added
- Initial **Redragon K743 Studio** Flutter Web (WebHID-first) application.
- Complete `CDevG5KB` (`Fw=26`) USB HID protocol client supporting password check (`0x82`), clock sync (`0x0B`), LED/settings read-modify-write (`0x84`/`0x04`), RGB color table (`0x8A`/`0x0A`), per-key custom RGB (`0x86`/`0x06`), 4-layer keymap editor (`0x83`/`0x03`), 240x135 Big-Endian RGB565 TFT image/GIF streaming (`0x0D`/`0x0C` with chunk ACKs and cancellation), and factory reset (`0x11`).
- Chrome WebHID transport (`dart:js_interop`) and full in-memory `MockK743Transport` simulator.
- 5-tab Studio UI: Screen & GIF Studio, RGB & Per-Key Lighting, Keymap & Layers, Device Settings, and Live HID Packet Inspector.
- Protocol, RGB565 encoder, widget, and version consistency tests.
