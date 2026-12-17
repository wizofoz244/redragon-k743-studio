# Redragon K743SP-PRO-RGB (`Fw=26`) USB HID Protocol Specification

> **Clean-Room Interoperability Notice:** This specification documents the observable USB HID wire protocol of the Redragon K743SP-PRO-RGB keyboard for independent open-source interoperability. This project is unofficial and not affiliated with Redragon.

## USB Identification & HID Interface

| Parameter | Value |
| :--- | :--- |
| Vendor ID (`VID`) | `0x258A` |
| Product ID (Wired USB-C) | `0x019D` |
| Product ID (2.4GHz Wireless Dongle) | `0x0150` |
| Vendor HID Usage Page | `0xFF02` |
| Vendor HID Usage | `0x0002` (fallback `0x0001`) |
| Wired Feature Report ID / Length | `0x09` / `520` bytes (`0x208`, incl. Report ID) |
| Wired Input Report ID / Length | `0x09` / `8` bytes (ACK reports) |
| 2.4GHz Output / Input Report ID / Length | `0x13` / `20` bytes (`0x14`, incl. Report ID) |
| Hardware Handshake Signature (`6B`) | `06 00 00 00 00 52` |
| TFT Screen Resolution | `240 x 135`, Big-Endian RGB565 (`64,800` bytes/frame, max `80` frames) |

---

## Wired USB-C Protocol (`PID 0x019D` · Report `0x09`)

### Feature Report Framing

Payloads are split into chunks of at most `512` (`0x200`) bytes. Each 520-byte packet has an 8-byte header followed by up to 512 bytes of payload (zero-padded):

| Byte | Field | Description |
| :--- | :--- | :--- |
| `0` | `reportId` | Always `0x09` |
| `1` | `cmd` | Command ID (`cmd` for write, `cmd \| 0x80` for read) |
| `2` | `subCmd` | Sub-command / layer index (`0..3`) |
| `3` | `reserved` | `0x00` (or `frameIndex` for `0x0C` screen page transfer) |
| `4` | `totalPackets` | `ceil(totalLen / 512)` (or `chunkIndex` `0..126` for `0x0C`) |
| `5` | `packetIndex` | `0 .. totalPackets - 1` (`0x00` for `0x0C`) |
| `6` | `lenLo` | `chunkLen & 0xFF` |
| `7` | `lenHi` | `(chunkLen >> 8) & 0xFF` |
| `8..519` | `payload` | Payload slice (`chunkLen` bytes, zero-padded) |

### Wired Command Reference

| Read | Write | SubCmd | Length | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `0x82` | — | `0x01` | `6` | Read 6-byte hardware handshake signature (`06 00 00 00 00 52`) |
| — | `0x0B` | `0x00` | `14` | Sync clock/date & telemetry (`cpu, vol, flag, yrLo, yrHi, mo, day, hr, min, sec, dow, 0, 0, 0`; `dow`: `0=Sun..6=Sat`) |
| `0x84` | `0x04` | `0x00` | `128` | Read/write LED mode, brightness, speed, debounce, tap delay, sleep timer (`5A A5` at `0x7E..0x7F`) |
| `0x8A` | `0x0A` | `0x00` | `512` | Read/write 20x7 RGB color palette (`420` bytes + zero pad + `5A A5` at `0x1FE..0x1FF`) |
| `0x86` | `0x06` | `0x00` | `378` | Read/write per-key custom RGB (planar `126` R + `126` G + `126` B indexed by matrix index) |
| `0x83` | `0x03` | `0..3` | `512` | Read/write keymap layers (`0=Base, 1=FN1, 2=FN2, 3=Tap`; `00 00 5A A5` at `508..511`) |
| — | `0x0D` | `0x00` | `5` | Screen animation control: `[flag, frameCountLo, frameCountHi, delayMsLo, delayMsHi]` (`0x40\|idx` start, `0x00` commit, `0x80` cancel) |
| — | `0x0C` | `0x00` | `<=512` | Stream RGB565 BE screen chunks (`127` chunks/frame) with per-chunk Input Report ACK (`ack[1]==0x0A`, `ack[3]!=0`, `ack[4]==chunkIdx`) |
| — | `0x11` | `0x00` | `1` | Factory reset (`[0x00]`) |

*Reserved / unimplemented opcodes present as constants in `k743_constants.dart`: `0x05` (macro storage) and `0x08` (real-time telemetry).*

### 128-Byte LED & Device Configuration Buffer (`0x84` / `0x04` & 2.4GHz `0x44` / `0x04`)

Always perform **Read-Modify-Write** and validate `buf[0x7E] == 0x5A && buf[0x7F] == 0xA5` before writing back.

| Offset | Field | Description |
| :--- | :--- | :--- |
| `0x02..0x03` | `debounceLevel` | Key debounce level (written to both bytes) |
| `0x05` | `reserved` | `0x00` |
| `0x09` | `selfDefineFlag` | `0x01` when `hwMode == 21` (`Self-Define`), else `0x00` |
| `0x0A` | `hwMode` | Active hardware LED effect ID (`0..21`; see table below) |
| `0x16` | `tapDelay` | Tap-layer delay value |
| `0x18` | `sleepMinutes` | Auto-sleep timer preset in minutes (`0, 1, 3, 5, 10, 30, 60, 180`) |
| `0x38..0x39` | `tableMarker` | `0xFF 0xFF` indicating per-mode parameter table presence |
| `0x3A + 2 * tableIdx` | `hwBrightness` | Brightness hardware value (`[0, 4, 8, 16, 20, 24]` for UI levels `0..5`) |
| `0x3B + 2 * tableIdx` | `speedAndColor` | High nibble: `speedHw` (`0..4`); low nibble: `colorSlot` (`0..6` palette, `7` = rainbow/random) |
| `0x7E..0x7F` | `magicFooter` | Required footer bytes `0x5A 0xA5` |

### Verified 16 Hardware LED Modes

| UI # | `hwMode` | `tableIndex` | Name | Speed | Brightness | Color / Rainbow |
| :---: | :---: | :---: | :--- | :---: | :---: | :---: |
| 1 | `1` | `0` | Fixed On | No | Yes | Yes |
| 2 | `2` | `1` | Respire | Yes | Yes | Yes |
| 3 | `3` | `2` | Rainbow | Yes | Yes | No |
| 4 | `4` | `3` | Flash Away | Yes | Yes | Yes |
| 5 | `5` | `4` | Raindrops | Yes | Yes | Yes |
| 6 | `7` | `6` | Ripples Shining | Yes | Yes | Yes |
| 7 | `8` | `7` | Stars Twinkle | Yes | Yes | Yes |
| 8 | `10` | `9` | Retro Snake | Yes | Yes | Yes |
| 9 | `11` | `10` | Neon Stream | Yes | Yes | Yes |
| 10 | `12` | `11` | Reaction | Yes | Yes | Yes |
| 11 | `13` | `12` | Sine Wave | Yes | Yes | Yes |
| 12 | `15` | `14` | Rotating Windmill | Yes | Yes | No |
| 13 | `16` | `15` | Colorful Waterfall | Yes | Yes | No |
| 14 | `17` | `16` | Blossoming | Yes | Yes | No |
| 15 | `21` | `18` | Self-Define (Per-Key RGB) | No | No | Per-Key (`0x06`/`0x02`) |
| 16 | `0` | `18` | OFF | No | No | No |

---

## 2.4GHz Wireless Dongle Protocol (`PID 0x0150` · Report `0x13`)

When connected over the 2.4GHz wireless receiver (`VID 0x258A`, `PID 0x0150`), the keyboard uses **20-byte (`0x14`) Output and Input Reports** on Report ID `0x13`.

### 20-Byte Packet Format

| Byte | Field | Description |
| :--- | :--- | :--- |
| `0` | `reportId` | Always `0x13` |
| `1` | `cmd` | Command ID (`0x01..0x0B`; reads use `cmd \| 0x40` except `0x05` and `0x07`) |
| `2` | `totalPackets` | `ceil(totalLen / 14)` for writes; `0x01` for read requests (bit 7 set on input indicates NACK/CRC error/offline) |
| `3` | `packetIndex` | `0 .. totalPackets - 1` (`0x00` for read requests) |
| `4` | `subAndLen` | `((subCmd & 0x0F) << 4) \| (chunkLen & 0x0F)` |
| `5..18` | `payload` | Up to `14` (`0x0E`) bytes per packet, zero-padded |
| `19` | `checksum` | TX 8-bit additive sum: `(byte[0] + ... + byte[18]) & 0xFF` (some RX replies leave byte 19 as `0x00`; errors set bit 7 of `resp[2]`) |

### 2.4GHz Command Reference

| Read | Write | SubCmd | Length | Purpose & Hardware Notes |
| :--- | :--- | :--- | :--- | :--- |
| `0x05` | — | `0` | `6` | Read 6-byte hardware handshake signature (`06 00 00 00 00 52`) |
| `0x07` | — | `0` | `1` | Check wireless online status (`byte[0] != 0` = awake/online) |
| `0x41`* | `0x01` | `0..3` | `512` | Keymap layers (`00 00 5A A5` footer). **\*Hardware note:** physical 2.4GHz firmware treats keymap layers as write-only; initial connect skips `0x41` reads and the UI requires explicit confirmation before writing an unread layer. |
| `0x42`* | `0x02` | `0` | `378` | Per-key custom RGB (planar `3 x 126` R/G/B). **\*Hardware note:** physical 2.4GHz firmware skips `0x42` reads on connect; writes (`0x02`) work for both static per-key maps and live streaming (`0.5–2.0 FPS`). |
| `0x44` | `0x04` | `0` | `128` | Read/write LED mode, brightness, speed, debounce, tap delay, sleep (`5A A5` footer) |
| — | `0x06` | `0` | `0` | Factory reset (single packet, no ACK wait) |
| `0x49` | `0x09` | `0` | `512` | Read/write 20x7 RGB color palette (`420` bytes + `5A A5` footer) |
| — | `0x0B` | `0` | `14` | Sync clock/date & telemetry |
| *N/A* | *N/A* | — | — | TFT Screen / GIF upload (`0x0D`/`0x0C`) is **Wired USB-C only** (`PID 0x019D`) |

*Reserved / unimplemented wireless opcode constant: `0x03` (macro storage).*
