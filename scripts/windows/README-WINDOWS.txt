Redragon K743 Studio (Unofficial) - Portable Windows WebHID Bundle
==================================================================

Disclaimer
- Unofficial open-source utility (MIT License), not affiliated with Redragon.
- Writing settings to keyboard flash is performed at your own risk.

Tip: Native Windows Desktop App Available
- Prefer a standalone Windows .exe with no browser required? Download the
  native Windows desktop ZIP from GitHub Releases instead.

Requirements (Portable WebHID Bundle)
- Windows 10 or Windows 11
- Google Chrome or Microsoft Edge (WebHID requires a Chromium browser)
- Redragon K743SP-PRO-RGB connected via USB-C wired mode (PID 0x019D) or
  2.4GHz wireless dongle (PID 0x0150)

Quickstart
1. Extract this entire ZIP folder somewhere convenient (e.g. Desktop or Documents).
2. Exit the official vendor keyboard software from the system tray if it is
   running to avoid exclusive HID contention.
3. Double-click Run-K743-Studio.bat.
   - This starts a local loopback-only (127.0.0.1) HTTP server using Python
     if installed, or built-in Windows PowerShell as a fallback (no admin
     rights needed, auto-selecting an open port in 8743..8753) and opens
     K743 Studio in Chrome or Edge.
4. Click "Connect Keyboard" in the top bar and select the Redragon device
   (VID 0x258A, PID 0x019D wired or 0x0150 wireless).
5. Start with a safe check:
   - Click "Sync Clock Now (cmd 0x0B)" on the TFT Screen tab.
   - Open the "Packets" tab to inspect live TX/RX HID traffic.
6. Note for 2.4GHz Wireless mode:
   - Clock Sync, Lighting, Keymap writes, and Settings work over 2.4GHz.
   - TFT Screen image/GIF upload requires Wired USB-C mode (PID 0x019D).
7. Leave the console window open while using the app; press Ctrl+C or close
   the console window when finished.
