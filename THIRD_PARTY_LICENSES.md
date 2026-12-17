# Third-Party Licenses & Attribution

**Redragon K743 Studio** is licensed under the [MIT License](LICENSE).

This project is built with open-source frameworks and packages distributed under permissive licenses. Compiled Web, macOS, and Windows releases also bundle the complete license texts for all included Dart, Flutter, and Flutter Engine components via Flutter's `LicenseRegistry`.

## Viewing Full Bundled Licenses In-App

Open **Settings** inside Redragon K743 Studio and click **Open-Source Licenses** to inspect the complete license and attribution notices bundled with your build (powered by Flutter's `showLicensePage`).

## Direct Dependencies

| Package | Scope | License | Copyright / Source |
| :--- | :--- | :--- | :--- |
| `flutter` | Direct (Runtime SDK) | BSD-3-Clause | The Flutter Authors — https://flutter.dev |
| `material_ui` | Direct (Runtime) | BSD-3-Clause | The Flutter Authors — https://pub.dev/packages/material_ui |
| `web` | Direct (Runtime) | BSD-3-Clause | The Dart Project Authors — https://pub.dev/packages/web |
| `flutter_test` | Direct (Dev SDK) | BSD-3-Clause | The Flutter Authors — https://flutter.dev |
| `flutter_lints` | Direct (Dev) | BSD-3-Clause | The Flutter Authors — https://pub.dev/packages/flutter_lints |

## Key Transitive Dependencies

All resolved transitive dependencies in `pubspec.lock` use permissive open-source licenses (BSD-3-Clause, MIT, or Apache-2.0):

| Package(s) | License | Notes |
| :--- | :--- | :--- |
| `sky_engine` (Flutter Engine, Skia, Impeller, Dart VM) | Multi-license permissive (BSD-3-Clause, MIT, Apache-2.0, etc.) | Full aggregated notices are bundled in every release binary and viewable via the in-app **Open-Source Licenses** screen. |
| `clock`, `fake_async`, `material_color_utilities` | Apache-2.0 | Google / Dart & Material authors — https://www.apache.org/licenses/LICENSE-2.0 |
| `async`, `boolean_selector`, `characters`, `collection`, `cupertino_ui`, `flutter_localizations`, `intl`, `leak_tracker`, `leak_tracker_flutter_testing`, `leak_tracker_testing`, `lints`, `listen`, `matcher`, `meta`, `path`, `source_span`, `stack_trace`, `stream_channel`, `string_scanner`, `term_glyph`, `test_api`, `vector_math`, `vm_service` | BSD-3-Clause | The Dart & Flutter Project Authors |

## Trademark & Clean-Room Interoperability Notice

- **Unofficial Community Project:** Redragon K743 Studio is an independent, unofficial open-source utility and is **not** affiliated with, endorsed by, sponsored by, or supported by Redragon or Eastern Times Technology Co., Ltd.
- **Trademarks:** "Redragon", "Antonium", and "K743SP-PRO-RGB" are trademarks or product names of their respective owners and are used solely for nominative hardware-compatibility identification.
- **Clean-Room Interoperability:** This repository contains no proprietary vendor binaries, firmware images, logos, or source code. All protocol implementations are independently written for USB HID hardware interoperability.
- **No Warranty / Use at Your Own Risk:** Configuring keyboard lighting, keymaps, or onboard TFT display memory sends raw USB HID reports to your hardware. Use this software at your own risk; see [LICENSE](LICENSE) for full disclaimer of warranty and limitation of liability.
