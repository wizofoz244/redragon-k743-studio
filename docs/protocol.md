# Redragon K743SP-PRO-RGB (`Fw=26` / `CDevG5KB`) Protocol Specification

## USB Identification & HID Interface

| Parameter | Value |
| :--- | :--- |
| Vendor ID (`VID`) | `0x258A` |
| Product ID (Wired USB-C) | `0x019D` |
| Product ID (2.4GHz Wireless Dongle) | `0x0150` |
| HID Usage Page | `0xFF02` |
| HID Usage | `0x0002` (fallback `0x0001`) |
| Feature Report ID / Length | `0x09` / `520` bytes (`0x208`) |
| Input Report ID / Length | `0x09` / `8` bytes |
| Device Password (`Psd`) | `06 00 00 00 00 52` |
| TFT Screen Resolution | `240 x 135`, Big-Endian RGB565 (`64,800` bytes/frame, max `80` frames) |

## Feature Report Framing (`AccessData`)

Payloads are split into chunks of at most `512` (`0x200`) bytes. Each 520-byte packet has an 8-byte header followed by up to 512 bytes of payload (zero-padded):

| Byte | Field | Description |
| :--- | :--- | :--- |
| `0` | `reportId` | Always `0x09` |
| `1` | `cmd` | Command ID (`cmd` for write, `cmd \| 0x80` for read) |
| `2` | `subCmd` | Sub-command / layer index / group index |
| `3` | `reserved` | `0x00` (or `frameIndex` for `0x0C` screen page transfer) |
| `4` | `totalPackets` | `ceil(totalLen / 512)` (or `chunkIndex` for `0x0C`) |
| `5` | `packetIndex` | `0 .. totalPackets - 1` (`0x00` for `0x0C`) |
| `6` | `lenLo` | `chunkLen & 0xFF` |
| `7` | `lenHi` | `(chunkLen >> 8) & 0xFF` |
| `8..519` | `payload` | Payload slice (`chunkLen` bytes, zero-padded) |

## Command Reference

| Read | Write | SubCmd | Length | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `0x82` | — | `0x01` | `6` | Read 6-byte device password (`06 00 00 00 00 52`) |
| — | `0x0B` | `0x00` | `14` | Sync clock/date & system telemetry (`cpu, vol, flag, yrLo, yrHi, mo, day, hr, min, sec, dow, 0, 0, 0`) |
| `0x84` | `0x04` | `0x00` | `128` | Read/write LED mode, brightness, speed, debounce, tap, sleep (`5A A5` at `0x7E..0x7F`) |
| `0x8A` | `0x0A` | `0x00` | `512` | Read/write 20x7 RGB color palette (`420` bytes + zero pad + `5A A5` at `0x1FE..0x1FF`) |
| `0x86` | `0x06` | `0x00` | `378` | Read/write per-key custom RGB (planar `126` R + `126` G + `126` B by matrix index) |
| `0x83` | `0x03` | `0..3` | `512` | Read/write keymap layers (`0=Base, 1=FN1, 2=FN2, 3=Tap`; `00 00 5A A5` at `508..511`) |
| — | `0x0D` | `0x00` | `5` | `SetGIFParam`: start (`0x40 \| idx`), commit (`0x00`), or cancel (`0x80`) |
| — | `0x0C` | `0x00` | `<=512` | `AccessData_Page`: stream RGB565 BE screen chunks with per-chunk Input Report ACK |
| — | `0x11` | `0x00` | `1` | Factory reset (`[0x00]`) |

---

## 2.4GHz Wireless Dongle Protocol (`CDev3632` / `PID 0x0150`)

When connected over the 2.4GHz wireless receiver (`VID 0x258A`, `PID 0x0150`), the keyboard uses **20-byte (`0x14`) Output/Input Reports** on Report ID `0x13`.

### 20-Byte Packet Format

| Byte | Field | Description |
| :--- | :--- | :--- |
| `0` | `reportId` | Always `0x13` |
| `1` | `cmd` | Command ID (`0x01..0x0B`; reads use `cmd \| 0x40` except `0x05` / `0x07`) |
| `2` | `totalPackets` | `ceil(totalLen / 14)` for writes; `0x01` for read requests (bit 7 indicates NACK/offline on input) |
| `3` | `packetIndex` | `0 .. totalPackets - 1` (`0x00` for read requests) |
| `4` | `subAndLen` | `((subCmd & 0x0F) << 4) \| (chunkLen & 0x0F)` |
| `5..18` | `payload` | Up to `14` (`0x0E`) bytes per packet, zero-padded |
| `19` | `checksum` | TX 8-bit additive sum: `(byte[0] + ... + byte[18]) & 0xFF` (RX replies such as `0x05` may leave byte 19 as `0x00`; NACK/CRC errors set bit 7 of `resp[2]`) |

### 2.4GHz Command Reference

| Read | Write | SubCmd | Length | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `0x05` | — | `0` | `6` | Read 6-byte device password (`06 00 00 00 00 52`) |
| `0x07` | — | `0` | `1` | Check wireless online status (`byte[0] != 0` = awake/online) |
| `0x41` | `0x01` | `0..3` | `512` | Read/write keymap layers (`00 00 5A A5` footer) |
| `0x42` | `0x02` | `0` | `378` | Read/write per-key custom RGB (planar `3 x 126` R/G/B) |
| `0x44` | `0x04` | `0` | `128` | Read/write LED mode, brightness, speed, debounce, tap, sleep (`5A A5` footer) |
| — | `0x06` | `0` | `0` | Factory reset (single packet, no ACK wait) |
| `0x49` | `0x09` | `0` | `512` | Read/write 20x7 RGB color palette (`420` bytes + `5A A5` footer) |
| — | `0x0B` | `0` | `14` | Sync clock/date & system telemetry |
| *N/A* | *N/A* | — | — | TFT Screen / GIF upload (`0x0D`/`0x0C`) is wired USB-C only (`PID 0x019D`) |
