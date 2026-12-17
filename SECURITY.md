# Security Policy

## Supported Versions

Only the current release series receives security fixes and updates:

| Version | Supported |
| :--- | :--- |
| `1.0.x` | Yes |
| `< 1.0.0` | No |

---

## Security Architecture & Privacy Guarantees

Redragon K743 Studio is designed as an offline-capable, least-privilege local utility:

- **100% Local Execution & Zero Telemetry:** The application collects no analytics, crash telemetry, or usage data and makes no outbound application-level network requests. All keyboard configuration, RGB565 encoding, and HID packet inspection stay strictly on your local machine.
- **Scoped USB HID Access:**
  - All transports (WebHID, macOS `IOHIDManager`, and Windows Win32 HID) filter strictly to Vendor ID `0x258A`, Product IDs `0x019D` (Wired USB-C) and `0x0150` (2.4GHz Wireless Dongle), and Vendor Usage Page `0xFF02`.
  - On Web, browser WebHID requires an explicit user gesture and per-device browser permission prompt over HTTPS or `localhost`.
  - On macOS, the Release app runs inside the macOS App Sandbox with only USB device access (`com.apple.security.device.usb`) and user-selected read-only file access (`com.apple.security.files.user-selected.read-only`) — no network entitlements and no JIT entitlements.
  - On Windows, native DLL dependencies (`hid.dll`, `setupapi.dll`, `comdlg32.dll`) are loaded from `%SystemRoot%\System32` and the process restricts default DLL search behavior against CWD sideloading.
- **Loopback-Only Portable Web Server:** The portable Windows WebHID launcher (`Run-K743-Studio.bat`, `server.py`, `server.ps1`) binds exclusively to loopback (`127.0.0.1` / `localhost`) — never `0.0.0.0` — disables directory listings, enforces path-traversal protections, and sets security headers (`X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `Cache-Control: no-store`).
- **Web Content Security Policy:** `web/index.html` enforces a `Content-Security-Policy` restricting script, worker, image, and connection sources and sets `Referrer-Policy: no-referrer`.

---

## Hardware Safety Guardrails & Binary Trust

Writing directly to keyboard flash carries inherent risk. The codebase enforces the following safety invariants:

1. **Read-Modify-Write (RMW):** LED (`0x04`) and Keymap Matrix (`0x03`) updates preserve unknown/firmware-specific bytes by reading the device buffer first. Writing to an unread keymap layer requires explicit user confirmation.
2. **Magic Footer Validation:** `GetLED` (`0x84`) responses are validated for the `0x5A 0xA5` magic footer (with retries) before mutating or writing back; `SetLED`, `SetLedRgbTab`, and `SetMatrix` writes always preserve required footers.
3. **Factory Reset Guardrail:** Hardware Factory Reset (`0x11` Wired / `0x06` 2.4GHz) is only accessible behind an explicit confirmation dialog in the UI.
4. **Release Checksum Verification:** Official GitHub Releases include a `SHA256SUMS.txt` manifest. Verify downloaded release archives before extracting or running:
   ```bash
   # macOS / Linux
   shasum -a 256 -c SHA256SUMS.txt

   # Windows (PowerShell)
   Get-FileHash .\redragon-k743-studio-v1.0.0-windows-x64.zip -Algorithm SHA256
   ```
5. **OS Signing & Permissions Notes:**
   - **macOS:** Community release builds are ad-hoc signed (not Apple-notarized). macOS Gatekeeper may prompt on first launch, and macOS Privacy & Security may require granting **Input Monitoring** permission for USB HID access.
   - **Windows:** Community release binaries are currently unsigned; Windows Defender SmartScreen may display an "Unknown publisher" warning. Always verify the archive SHA-256 hash against the GitHub Release `SHA256SUMS.txt`.

---

## Reporting a Vulnerability

**Please do NOT report security vulnerabilities via public GitHub issues.**

Report vulnerabilities privately using **GitHub Private Vulnerability Reporting (Security Advisories)**:

- https://github.com/wizofoz244/redragon-k743-studio/security/advisories/new

### What to Include

- Application version (from the top-bar version badge or `pubspec.yaml`)
- Operating system, architecture, and browser (if WebHID)
- Transport mode (WebHID, macOS native, Windows native; Wired `0x019D` vs 2.4GHz `0x0150`)
- Clear reproduction steps or proof-of-concept
- Sanitized Packet Inspector excerpt if protocol-related (ensure no personal identifying information is included)

### Response & Disclosure Timeline

- **Acknowledgment:** Within **72 hours** of submission.
- **Triage & Remediation:** Confirmed vulnerabilities will be prioritized for a patch release with credit to the reporter (if desired).
- **Coordinated Disclosure:** We follow a standard **90-day** coordinated disclosure window from initial report receipt.

---

## Out of Scope

- Vulnerabilities in official third-party vendor drivers/software or proprietary keyboard firmware
- Attacks requiring physical possession of the keyboard or pre-existing local privileged access on the host machine
- Unintended behavior on unsupported keyboard models or modified third-party firmware
