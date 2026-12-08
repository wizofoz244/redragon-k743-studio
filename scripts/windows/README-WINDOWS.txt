Redragon K743 Studio - Portable Windows WebHID Bundle
======================================================

Requirements
- Windows 10 or Windows 11
- Google Chrome or Microsoft Edge (WebHID requires a Chromium browser)
- Redragon K743SP-PRO-RGB connected via USB-C wired mode (or 2.4GHz dongle)

Quickstart
1. Extract this entire ZIP folder somewhere convenient (e.g. Desktop or Documents).
2. Exit the stock Redragon software (OemDrv.exe) from the system tray if it is running.
3. Double-click Run-K743-Studio.bat.
   - This starts a local-only HTTP server on http://localhost:8743/ (no admin rights
     needed) and opens K743 Studio in Chrome or Edge.
4. Click "Connect Keyboard" in the top bar and select the Redragon device
   (VID 0x258A, PID 0x019D wired or 0x0150 wireless).
5. Start with a safe read/sync check:
   - Click "Sync Clock Now (cmd 0x0B)" on the TFT Screen tab.
   - Open the "Packets" tab to inspect live TX/RX HID traffic.
6. Leave the PowerShell console window open while using the app; press Ctrl+C
   or close the console window when finished.
