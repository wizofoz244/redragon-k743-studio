import 'dart:async';
import 'dart:typed_data';

import 'k743_constants.dart';
import 'k743_layout.dart';
import 'k743_transport.dart';

class CancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

class K743LedState {
  K743LedState({
    required this.rawBuffer,
    required this.hwMode,
    required this.colorSlot,
    required this.brightnessLevel,
    required this.speedLevel,
    required this.debounceLevel,
    required this.tapDelay,
    required this.sleepMinutes,
  });

  final Uint8List rawBuffer;
  int hwMode;
  int colorSlot; // 0..6, or 7 = rainbow/random
  int brightnessLevel; // 0..5 UI index
  int speedLevel; // 0..4 UI index
  int debounceLevel;
  int tapDelay;
  int sleepMinutes;

  factory K743LedState.fromRaw(Uint8List raw) {
    if (raw.length < K743Constants.ledConfigLength) {
      throw ArgumentError.value(
        raw.length,
        'raw.length',
        'Expected at least ${K743Constants.ledConfigLength} bytes for LED config',
      );
    }
    final hasTable = raw[0x38] == 0xFF && raw[0x39] == 0xFF;
    final hwMode = hasTable
        ? raw[0x0A]
        : (raw[0x0A] != 0 ? raw[0x0A] : (raw[0x21] != 0 ? raw[0x21] : 10));
    final modeDef = K743Layout.modeByHwId(hwMode);
    final tableIdx = modeDef?.tableIndex ?? -1;

    int colorSlot;
    int hwBright;
    int hwSpeed;
    if (tableIdx >= 0 && 0x3B + 2 * tableIdx < raw.length) {
      hwBright = raw[0x3A + 2 * tableIdx];
      final packed = raw[0x3B + 2 * tableIdx];
      hwSpeed = (packed >> 4) & 0x0F;
      colorSlot = packed & 0x0F;
    } else {
      colorSlot = raw[0x22] & 0x0F;
      hwBright = raw[0x23];
      hwSpeed = raw[0x24];
    }

    var brightIdx = K743Constants.brightnessHwValues.indexOf(hwBright);
    if (brightIdx < 0) {
      brightIdx = 3;
      var bestDist = 999;
      for (var i = 0; i < K743Constants.brightnessHwValues.length; i++) {
        final d = (K743Constants.brightnessHwValues[i] - hwBright).abs();
        if (d < bestDist) {
          bestDist = d;
          brightIdx = i;
        }
      }
    }

    final speedIdx = hwSpeed.clamp(0, K743Constants.speedHwValues.length - 1);

    return K743LedState(
      rawBuffer: Uint8List.fromList(raw),
      hwMode: hwMode,
      colorSlot: colorSlot.clamp(0, 7),
      brightnessLevel: brightIdx,
      speedLevel: speedIdx,
      debounceLevel: raw[0x02],
      tapDelay: raw[0x16],
      sleepMinutes: raw[0x18],
    );
  }

  /// Applies edits onto a copy of [rawBuffer] (Read-Modify-Write) with magic footer.
  ///
  /// Uses the standard 128-byte LED configuration buffer layout.
  Uint8List toRawBuffer() {
    final out = Uint8List.fromList(rawBuffer);
    final brightHw =
        K743Constants.brightnessHwValues[brightnessLevel.clamp(
          0,
          K743Constants.brightnessHwValues.length - 1,
        )];
    final speedHw =
        K743Constants.speedHwValues[speedLevel.clamp(
          0,
          K743Constants.speedHwValues.length - 1,
        )];

    out[0x02] = debounceLevel & 0xFF;
    out[0x03] = debounceLevel & 0xFF;
    out[0x05] = 0x00;
    out[0x09] = hwMode == 21 ? 0x01 : 0x00; // Self-Define mode flag
    out[0x0A] = hwMode & 0xFF;
    out[0x16] = tapDelay & 0xFF;
    out[0x18] = sleepMinutes & 0xFF;

    out[0x38] = 0xFF;
    out[0x39] = 0xFF;

    final tableIdx = K743Layout.modeByHwId(hwMode)?.tableIndex ?? -1;
    if (tableIdx >= 0 && 0x3B + 2 * tableIdx < 0x7E) {
      out[0x3A + 2 * tableIdx] = brightHw & 0xFF;
      out[0x3B + 2 * tableIdx] = ((speedHw & 0x0F) << 4) | (colorSlot & 0x0F);
    }

    out[0x7E] = K743Constants.magicByte0;
    out[0x7F] = K743Constants.magicByte1;
    return out;
  }
}

/// High-level K743SP-PRO-RGB (Wired & 2.4GHz HID) protocol client.
class K743Protocol {
  K743Protocol(
    this.transport, {
    this.ioDelay = const Duration(milliseconds: 20),
    this.ackTimeout = const Duration(seconds: 8),
    this.wirelessAckTimeout = const Duration(milliseconds: 1200),
  });

  final K743Transport transport;
  final Duration ioDelay;
  final Duration ackTimeout;
  final Duration wirelessAckTimeout;

  static int compute3632Checksum(Uint8List pkt20) =>
      K743WirelessPacket.checksum(pkt20);

  static Uint8List build3632Packet({
    required int cmd,
    required int totalPackets,
    required int packetIndex,
    required int subCmd,
    Uint8List? payload,
  }) => K743WirelessPacket.build(
    cmd: cmd,
    totalPackets: totalPackets,
    packetIndex: packetIndex,
    subCmd: subCmd,
    payload: payload,
  );

  static Uint8List buildFeaturePacket({
    required int cmd,
    required int subCmd,
    required int totalPackets,
    required int packetIndex,
    required Uint8List chunk,
    int byte3 = 0x00,
  }) {
    final pkt = Uint8List(K743Constants.featureReportLength);
    pkt[0] = K743Constants.reportId;
    pkt[1] = cmd & 0xFF;
    pkt[2] = subCmd & 0xFF;
    pkt[3] = byte3 & 0xFF;
    pkt[4] = totalPackets & 0xFF;
    pkt[5] = packetIndex & 0xFF;
    pkt[6] = chunk.length & 0xFF;
    pkt[7] = (chunk.length >> 8) & 0xFF;
    for (
      var i = 0;
      i < chunk.length && i < K743Constants.featurePayloadMax;
      i++
    ) {
      pkt[8 + i] = chunk[i];
    }
    return pkt;
  }

  Future<void> _sendWithRetry(Uint8List packet) async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await transport.sendFeatureReport(K743Constants.reportId, packet);
        return;
      } catch (e) {
        lastError = e;
        if (attempt < 2) {
          await Future<void>.delayed(
            ioDelay == Duration.zero
                ? Duration.zero
                : const Duration(milliseconds: 70),
          );
        }
      }
    }
    throw StateError('Feature report send failed after 3 attempts: $lastError');
  }

  Future<void> writeData({
    required int cmd,
    required int subCmd,
    required Uint8List data,
  }) async {
    final totalPackets = data.isEmpty
        ? 1
        : (data.length + K743Constants.featurePayloadMax - 1) ~/
              K743Constants.featurePayloadMax;

    for (var i = 0; i < totalPackets; i++) {
      final start = i * K743Constants.featurePayloadMax;
      final end = (start + K743Constants.featurePayloadMax).clamp(
        0,
        data.length,
      );
      final chunk = data.sublist(start, end);
      if (ioDelay > Duration.zero) await Future<void>.delayed(ioDelay);
      final pkt = buildFeaturePacket(
        cmd: cmd,
        subCmd: subCmd,
        totalPackets: totalPackets,
        packetIndex: i,
        chunk: chunk,
      );
      await _sendWithRetry(pkt);
    }
  }

  Future<Uint8List> readData({
    required int cmd,
    required int subCmd,
    required int length,
  }) async {
    final out = Uint8List(length);
    final totalPackets = length == 0
        ? 1
        : (length + K743Constants.featurePayloadMax - 1) ~/
              K743Constants.featurePayloadMax;

    for (var i = 0; i < totalPackets; i++) {
      final start = i * K743Constants.featurePayloadMax;
      final chunkLen = (length - start).clamp(
        0,
        K743Constants.featurePayloadMax,
      );
      if (ioDelay > Duration.zero) await Future<void>.delayed(ioDelay);

      final req = Uint8List(K743Constants.featureReportLength);
      req[0] = K743Constants.reportId;
      req[1] = (cmd | 0x80) & 0xFF;
      req[2] = subCmd & 0xFF;
      req[3] = 0x00;
      req[4] = totalPackets & 0xFF;
      req[5] = i & 0xFF;
      req[6] = chunkLen & 0xFF;
      req[7] = (chunkLen >> 8) & 0xFF;

      await _sendWithRetry(req);
      if (ioDelay > Duration.zero) await Future<void>.delayed(ioDelay);
      final resp = await transport.receiveFeatureReport(K743Constants.reportId);
      for (var k = 0; k < chunkLen && 8 + k < resp.length; k++) {
        out[start + k] = resp[8 + k];
      }
    }
    return out;
  }

  Future<void> _write3632({
    required int cmd,
    required int subCmd,
    required Uint8List data,
    bool waitForAck = true,
  }) async {
    final totalPackets = data.isEmpty
        ? 1
        : (data.length + K743Constants.wirelessChunkMax - 1) ~/
              K743Constants.wirelessChunkMax;

    for (var pktIdx = 0; pktIdx < totalPackets; pktIdx++) {
      final start = pktIdx * K743Constants.wirelessChunkMax;
      final end = (start + K743Constants.wirelessChunkMax).clamp(
        0,
        data.length,
      );
      final chunk = data.isEmpty ? Uint8List(0) : data.sublist(start, end);
      final pkt = build3632Packet(
        cmd: cmd,
        totalPackets: totalPackets,
        packetIndex: pktIdx,
        subCmd: subCmd,
        payload: chunk,
      );

      if (!waitForAck) {
        if (ioDelay > Duration.zero) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        await transport.sendOutputReport(K743Constants.wirelessReportId, pkt);
        continue;
      }

      var acked = false;
      for (var attempt = 0; attempt < 5; attempt++) {
        if (ioDelay > Duration.zero) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        final waiter = _arm3632Ack(cmd: cmd, packetIndex: pktIdx);
        Uint8List? ack;
        try {
          await transport.sendOutputReport(K743Constants.wirelessReportId, pkt);
          ack = await waiter.future;
        } catch (_) {
          await waiter.cancel();
          rethrow;
        }
        if (ack != null && (ack[2] & 0x80) == 0) {
          acked = true;
          break;
        }
      }
      if (!acked) {
        throw StateError(
          '2.4G write ACK failed (cmd=0x${cmd.toRadixString(16).toUpperCase()}, pkt=$pktIdx/$totalPackets)',
        );
      }
    }
  }

  _AckWaiter _arm3632Ack({required int cmd, required int packetIndex}) {
    return _AckWaiter(
      transport.inputReports,
      (r) =>
          r.length >= K743Constants.wirelessReportLength &&
          r[0] == K743Constants.wirelessReportId &&
          r[1] == (cmd & 0xFF) &&
          ((r[2] & 0x80) != 0 || r[3] == (packetIndex & 0xFF)),
      wirelessAckTimeout,
    );
  }

  Future<Uint8List> _read3632({
    required int readCmd,
    required int subCmd,
    required int length,
  }) async {
    final req = build3632Packet(
      cmd: readCmd,
      totalPackets: 0x01,
      packetIndex: 0x00,
      subCmd: subCmd,
    );

    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      final out = Uint8List(length);
      final seen = <int>{};
      int? expectedTotal;
      final completer = Completer<Uint8List>();
      Timer? timer;
      late final StreamSubscription<Uint8List> sub;

      void armTimer() {
        timer?.cancel();
        timer = Timer(wirelessAckTimeout, () {
          if (!completer.isCompleted) {
            completer.completeError(
              TimeoutException(
                '2.4G read timed out (cmd=0x${readCmd.toRadixString(16).toUpperCase()})',
              ),
            );
          }
        });
      }

      sub = transport.inputReports.listen(
        (r) {
          if (r.length < K743Constants.wirelessReportLength ||
              r[0] != K743Constants.wirelessReportId ||
              r[1] != (readCmd & 0xFF)) {
            return;
          }
          if ((r[2] & 0x80) != 0) {
            timer?.cancel();
            if (!completer.isCompleted) {
              completer.completeError(
                StateError(
                  '2.4G device reported NACK/CRC error (cmd=0x${readCmd.toRadixString(16).toUpperCase()})',
                ),
              );
            }
            return;
          }

          final totalPkts = r[2] & 0x7F;
          final pktIdx = r[3];
          final chunkLen = (r[4] & 0x0F).clamp(
            0,
            K743Constants.wirelessChunkMax,
          );
          expectedTotal ??= totalPkts;

          if (!seen.contains(pktIdx)) {
            seen.add(pktIdx);
            final dstStart = pktIdx * K743Constants.wirelessChunkMax;
            for (var k = 0; k < chunkLen && dstStart + k < length; k++) {
              out[dstStart + k] = r[5 + k];
            }
          }

          armTimer();
          if (expectedTotal == 0 || seen.length >= expectedTotal!) {
            timer?.cancel();
            if (!completer.isCompleted) {
              completer.complete(out);
            }
          }
        },
        onError: (Object err, StackTrace st) {
          timer?.cancel();
          if (!completer.isCompleted) {
            completer.completeError(err, st);
          }
        },
        onDone: () {
          timer?.cancel();
          if (!completer.isCompleted) {
            completer.completeError(
              StateError(
                'HID input stream closed during 2.4G read (cmd=0x${readCmd.toRadixString(16).toUpperCase()})',
              ),
            );
          }
        },
      );

      armTimer();
      try {
        if (ioDelay > Duration.zero) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        await transport.sendOutputReport(K743Constants.wirelessReportId, req);
        return await completer.future;
      } catch (e) {
        lastError = e;
      } finally {
        timer?.cancel();
        await sub.cancel();
      }
    }
    throw StateError('2.4G read failed after 3 attempts: $lastError');
  }

  Future<bool> checkWirelessOnline() async {
    if (!transport.isWireless24g) return true;
    final res = await _read3632(
      readCmd: K743Constants.cmd3632Online,
      subCmd: 0x00,
      length: 1,
    );
    return res.isNotEmpty && res[0] != 0;
  }

  Future<List<int>> getPassword() async {
    if (transport.isWireless24g) {
      return _read3632(
        readCmd: K743Constants.cmd3632Password,
        subCmd: 0x00,
        length: 6,
      );
    }
    return readData(cmd: K743Constants.cmdPassword, subCmd: 0x01, length: 6);
  }

  Future<bool> verifyPassword() async {
    final psd = await getPassword();
    if (psd.length != K743Constants.expectedPassword.length) return false;
    for (var i = 0; i < psd.length; i++) {
      if (psd[i] != K743Constants.expectedPassword[i]) return false;
    }
    return true;
  }

  /// Builds the 14-byte clock & telemetry payload for cmd 0x0B.
  static Uint8List buildClockPayload(
    DateTime dt, {
    int cpuUsage = 0,
    int volume = 0,
    int flag = 0,
  }) {
    final out = Uint8List(14);
    out[0] = cpuUsage.clamp(0, 100);
    out[1] = volume.clamp(0, 100);
    out[2] = flag & 0xFF;
    out[3] = dt.year & 0xFF;
    out[4] = (dt.year >> 8) & 0xFF;
    out[5] = dt.month & 0xFF;
    out[6] = dt.day & 0xFF;
    out[7] = dt.hour & 0xFF;
    out[8] = dt.minute & 0xFF;
    out[9] = dt.second & 0xFF;
    out[10] = dt.weekday % 7; // 0=Sunday .. 6=Saturday
    return out;
  }

  Future<void> syncClock([DateTime? now]) async {
    final payload = buildClockPayload(now ?? DateTime.now());
    if (transport.isWireless24g) {
      await _write3632(
        cmd: K743Constants.cmd3632ScreenParam,
        subCmd: 0x00,
        data: payload,
      );
      return;
    }
    await writeData(
      cmd: K743Constants.cmdScreenParam,
      subCmd: 0x00,
      data: payload,
    );
  }

  Future<K743LedState> getLedConfig() async {
    for (var attempt = 0; attempt < 5; attempt++) {
      final buf = transport.isWireless24g
          ? await _read3632(
              readCmd: K743Constants.cmd3632Led | 0x40,
              subCmd: 0x00,
              length: K743Constants.ledConfigLength,
            )
          : await readData(
              cmd: K743Constants.cmdLed,
              subCmd: 0x00,
              length: K743Constants.ledConfigLength,
            );
      if (buf.length == K743Constants.ledConfigLength &&
          buf[0x7E] == K743Constants.magicByte0 &&
          buf[0x7F] == K743Constants.magicByte1) {
        return K743LedState.fromRaw(buf);
      }
      if (attempt < 4) {
        await Future<void>.delayed(
          ioDelay == Duration.zero
              ? Duration.zero
              : const Duration(milliseconds: 100),
        );
      }
    }
    throw StateError('GetLED failed magic footer validation (0x5A 0xA5)');
  }

  Future<void> setLedConfig(K743LedState state) async {
    final raw = state.toRawBuffer();
    if (transport.isWireless24g) {
      await _write3632(cmd: K743Constants.cmd3632Led, subCmd: 0x00, data: raw);
      return;
    }
    await writeData(cmd: K743Constants.cmdLed, subCmd: 0x00, data: raw);
  }

  Future<Uint8List> getRgbTable() async {
    if (transport.isWireless24g) {
      return _read3632(
        readCmd: K743Constants.cmd3632LedRgbTab | 0x40,
        subCmd: 0x00,
        length: K743Constants.ledRgbTabLength,
      );
    }
    return readData(
      cmd: K743Constants.cmdLedRgbTab,
      subCmd: 0x00,
      length: K743Constants.ledRgbTabLength,
    );
  }

  Future<void> setRgbTable(Uint8List rgb420Or512) async {
    final buf = Uint8List(K743Constants.ledRgbTabLength);
    final copyLen = rgb420Or512.length.clamp(
      0,
      K743Constants.ledRgbTabDataLength,
    );
    for (var i = 0; i < copyLen; i++) {
      buf[i] = rgb420Or512[i];
    }
    buf[0x1FE] = K743Constants.magicByte0;
    buf[0x1FF] = K743Constants.magicByte1;
    if (transport.isWireless24g) {
      await _write3632(
        cmd: K743Constants.cmd3632LedRgbTab,
        subCmd: 0x00,
        data: buf,
      );
      return;
    }
    await writeData(cmd: K743Constants.cmdLedRgbTab, subCmd: 0x00, data: buf);
  }

  /// Scales an 0xRRGGBB color by per-channel white-balance gains (0.0..1.0).
  static int calibrateRgb24(
    int rgb24, {
    double rGain = 1.0,
    double gGain = 1.0,
    double bGain = 1.0,
  }) {
    final r = (((rgb24 >> 16) & 0xFF) * rGain).round().clamp(0, 255);
    final g = (((rgb24 >> 8) & 0xFF) * gGain).round().clamp(0, 255);
    final b = ((rgb24 & 0xFF) * bGain).round().clamp(0, 255);
    return (r << 16) | (g << 8) | b;
  }

  /// Builds a 512-byte SetLedRgbTab buffer applying [rGain]/[gGain]/[bGain]
  /// across all 20 modes x 7 color slots, with the required 0x5A 0xA5 footer.
  static Uint8List buildCalibratedRgbTable(
    List<int> palette7, {
    double rGain = 1.0,
    double gGain = 1.0,
    double bGain = 1.0,
  }) {
    final buf = Uint8List(K743Constants.ledRgbTabLength);
    for (var m = 0; m < 20; m++) {
      for (var c = 0; c < 7; c++) {
        final raw = c < palette7.length ? palette7[c] : 0xFFFFFF;
        final cal = calibrateRgb24(
          raw,
          rGain: rGain,
          gGain: gGain,
          bGain: bGain,
        );
        final off = (m * 7 + c) * 3;
        buf[off] = (cal >> 16) & 0xFF;
        buf[off + 1] = (cal >> 8) & 0xFF;
        buf[off + 2] = cal & 0xFF;
      }
    }
    buf[0x1FE] = K743Constants.magicByte0;
    buf[0x1FF] = K743Constants.magicByte1;
    return buf;
  }

  Future<Uint8List> getPerKeyRgb() async {
    if (transport.isWireless24g) {
      return _read3632(
        readCmd: K743Constants.cmd3632GameRgb | 0x40,
        subCmd: 0x00,
        length: K743Constants.gameRgbLength,
      );
    }
    return readData(
      cmd: K743Constants.cmdGameRgb,
      subCmd: 0x00,
      length: K743Constants.gameRgbLength,
    );
  }

  /// Packs per-key RGB map (matrixIndex -> 0xRRGGBB) into 378 planar bytes and writes cmd 0x06 (or 0x02 in 2.4G).
  Future<void> setPerKeyRgb(Map<int, int> keyColors) async {
    final buf = Uint8List(K743Constants.gameRgbLength);
    for (final entry in keyColors.entries) {
      final idx = entry.key;
      if (idx < 0 || idx >= K743Constants.gameRgbPlaneLength) continue;
      final argb = entry.value;
      buf[idx] = (argb >> 16) & 0xFF;
      buf[K743Constants.gameRgbPlaneLength + idx] = (argb >> 8) & 0xFF;
      buf[K743Constants.gameRgbPlaneLength * 2 + idx] = argb & 0xFF;
    }
    if (transport.isWireless24g) {
      await _write3632(
        cmd: K743Constants.cmd3632GameRgb,
        subCmd: 0x00,
        data: buf,
      );
      return;
    }
    await writeData(cmd: K743Constants.cmdGameRgb, subCmd: 0x00, data: buf);
  }

  Future<Uint8List> getMatrixLayer(int layer) async {
    if (layer < 0 || layer >= K743Constants.layerCount) {
      throw ArgumentError.value(layer, 'layer');
    }
    final buf = transport.isWireless24g
        ? await _read3632(
            readCmd: K743Constants.cmd3632Matrix | 0x40,
            subCmd: layer,
            length: K743Constants.matrixLayerLength,
          )
        : await readData(
            cmd: K743Constants.cmdMatrix,
            subCmd: layer,
            length: K743Constants.matrixLayerLength,
          );
    if (buf.length < K743Constants.matrixLayerLength ||
        buf[508] != 0x00 ||
        buf[509] != 0x00 ||
        buf[510] != K743Constants.magicByte0 ||
        buf[511] != K743Constants.magicByte1) {
      throw StateError(
        'GetMatrix layer $layer failed magic footer validation (00 00 5A A5)',
      );
    }
    return buf;
  }

  Future<void> setMatrixLayer(int layer, Uint8List layer512) async {
    if (layer < 0 || layer >= K743Constants.layerCount) {
      throw ArgumentError.value(layer, 'layer');
    }
    final buf = Uint8List(K743Constants.matrixLayerLength);
    final copyLen = layer512.length.clamp(
      0,
      K743Constants.matrixLayerLength - 4,
    );
    for (var i = 0; i < copyLen; i++) {
      buf[i] = layer512[i];
    }
    buf[508] = 0x00;
    buf[509] = 0x00;
    buf[510] = K743Constants.magicByte0;
    buf[511] = K743Constants.magicByte1;
    if (transport.isWireless24g) {
      await _write3632(
        cmd: K743Constants.cmd3632Matrix,
        subCmd: layer,
        data: buf,
      );
      return;
    }
    await writeData(cmd: K743Constants.cmdMatrix, subCmd: layer, data: buf);
  }

  static int encodeStandardKey({required int hidUsage, int modifierMask = 0}) {
    // [0x00, mod, 0x00, hidUsage] stored little-endian in uint32
    return ((hidUsage & 0xFF) << 24) | ((modifierMask & 0xFF) << 8);
  }

  static int encodeMediaKey(int usage16) {
    // [0x02, 0x00, usageHi, usageLo]
    final hi = (usage16 >> 8) & 0xFF;
    final lo = usage16 & 0xFF;
    return (lo << 24) | (hi << 16) | 0x02;
  }

  static int encodeFnKey(int fnIndex) {
    return ((fnIndex & 0xFF) << 8) | 0x0D;
  }

  static int readMatrixEntry(Uint8List layerBuf, int matrixIndex) {
    final off = matrixIndex * 4;
    if (off + 3 >= layerBuf.length) return 0;
    return layerBuf[off] |
        (layerBuf[off + 1] << 8) |
        (layerBuf[off + 2] << 16) |
        (layerBuf[off + 3] << 24);
  }

  static void writeMatrixEntry(Uint8List layerBuf, int matrixIndex, int raw32) {
    final off = matrixIndex * 4;
    if (off + 3 >= layerBuf.length) return;
    layerBuf[off] = raw32 & 0xFF;
    layerBuf[off + 1] = (raw32 >> 8) & 0xFF;
    layerBuf[off + 2] = (raw32 >> 16) & 0xFF;
    layerBuf[off + 3] = (raw32 >> 24) & 0xFF;
  }

  static Uint8List buildGifParamPayload({
    required int flagByte,
    required int frameCount,
    required int delayMs,
  }) {
    return Uint8List.fromList([
      flagByte & 0xFF,
      frameCount & 0xFF,
      (frameCount >> 8) & 0xFF,
      delayMs & 0xFF,
      (delayMs >> 8) & 0xFF,
    ]);
  }

  _AckWaiter _armAck({int? expectedChunkIdx}) {
    return _AckWaiter(transport.inputReports, (ack) {
      if (ack.length < 5) return false;
      if (ack[1] != K743Constants.inputAckCmd || ack[3] == 0) {
        return false;
      }
      if (expectedChunkIdx != null && ack[4] != (expectedChunkIdx & 0xFF)) {
        return false;
      }
      return true;
    }, ackTimeout);
  }

  /// Streams 1..80 Big-Endian RGB565 frames (240x135) via 0x0D + 0x0C with ACK handshakes.
  Future<bool> uploadScreenAnimation(
    List<Uint8List> framesRgb565Be, {
    required int delayMs,
    int gifIndex = 0,
    void Function(int sentChunks, int totalChunks, int currentFrame)?
    onProgress,
    CancelToken? cancelToken,
  }) async {
    if (transport.isWireless24g) {
      throw UnsupportedError(
        'TFT image/GIF upload requires Wired USB-C mode (PID 0x019D).',
      );
    }
    if (framesRgb565Be.isEmpty ||
        framesRgb565Be.length > K743Constants.screenMaxFrames) {
      throw ArgumentError(
        'Frame count must be 1..${K743Constants.screenMaxFrames}',
      );
    }
    for (final f in framesRgb565Be) {
      if (f.length != K743Constants.screenFrameBytes) {
        throw ArgumentError(
          'Each frame must be ${K743Constants.screenFrameBytes} bytes',
        );
      }
    }

    final frameCount = framesRgb565Be.length;
    final startPayload = buildGifParamPayload(
      flagByte: 0x40 | (gifIndex & 0x3F),
      frameCount: frameCount,
      delayMs: delayMs,
    );

    var started = false;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (cancelToken?.isCancelled ?? false) return false;
      final waiter = _armAck();
      Uint8List? ack;
      try {
        await writeData(
          cmd: K743Constants.cmdGifParam,
          subCmd: 0x00,
          data: startPayload,
        );
        ack = await waiter.future;
      } catch (_) {
        await waiter.cancel();
        rethrow;
      }
      if (ack != null) {
        started = true;
        break;
      }
      if (attempt < 1) {
        await Future<void>.delayed(
          ioDelay == Duration.zero
              ? Duration.zero
              : const Duration(milliseconds: 200),
        );
      }
    }
    if (!started) {
      throw StateError('SetGIFParam start ACK timed out');
    }

    if (ioDelay > Duration.zero) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }

    const chunksPerFrame = K743Constants.screenChunksPerFrame;
    final totalChunks = frameCount * chunksPerFrame;
    var sentChunks = 0;

    for (var frameIdx = 0; frameIdx < frameCount; frameIdx++) {
      final frameBytes = framesRgb565Be[frameIdx];
      for (var chunkIdx = 0; chunkIdx < chunksPerFrame; chunkIdx++) {
        if (cancelToken?.isCancelled ?? false) {
          await writeData(
            cmd: K743Constants.cmdGifParam,
            subCmd: 0x00,
            data: buildGifParamPayload(
              flagByte: 0x80,
              frameCount: frameCount,
              delayMs: delayMs,
            ),
          );
          return false;
        }

        final start = chunkIdx * K743Constants.featurePayloadMax;
        final end = (start + K743Constants.featurePayloadMax).clamp(
          0,
          frameBytes.length,
        );
        final chunk = frameBytes.sublist(start, end);

        final pkt = buildFeaturePacket(
          cmd: K743Constants.cmdScreenPage,
          subCmd: 0x00,
          byte3: frameIdx & 0xFF,
          totalPackets: chunkIdx & 0xFF,
          packetIndex: 0x00,
          chunk: chunk,
        );

        var chunkAcked = false;
        for (var retry = 0; retry < 3; retry++) {
          final waiter = _armAck(expectedChunkIdx: chunkIdx);
          Uint8List? ack;
          try {
            await _sendWithRetry(pkt);
            ack = await waiter.future;
          } catch (_) {
            await waiter.cancel();
            rethrow;
          }
          if (ack != null) {
            chunkAcked = true;
            break;
          }
          if (retry < 2) {
            await Future<void>.delayed(
              ioDelay == Duration.zero
                  ? Duration.zero
                  : const Duration(milliseconds: 25),
            );
          }
        }

        if (!chunkAcked) {
          throw StateError(
            'Screen chunk ACK failed (frame $frameIdx, chunk $chunkIdx)',
          );
        }

        sentChunks++;
        onProgress?.call(sentChunks, totalChunks, frameIdx);
      }
    }

    if (ioDelay > Duration.zero) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    await writeData(
      cmd: K743Constants.cmdGifParam,
      subCmd: 0x00,
      data: buildGifParamPayload(
        flagByte: 0x00,
        frameCount: frameCount,
        delayMs: delayMs,
      ),
    );
    return true;
  }

  Future<void> factoryReset() async {
    if (transport.isWireless24g) {
      await _write3632(
        cmd: K743Constants.cmd3632Reset,
        subCmd: 0x00,
        data: Uint8List(0),
        waitForAck: false,
      );
      return;
    }
    await writeData(
      cmd: K743Constants.cmdReset,
      subCmd: 0x00,
      data: Uint8List.fromList([0x00]),
    );
  }
}

/// Cancellable stream listener with timeout for awaiting HID ACK packets.
///
/// Ensures no timers or stream subscriptions leak if the preceding send throws
/// or if the input report stream closes unexpectedly on disconnect.
class _AckWaiter {
  _AckWaiter(
    Stream<Uint8List> stream,
    bool Function(Uint8List) predicate,
    Duration timeout,
  ) {
    _timer = Timer(timeout, () => _finish(null));
    _sub = stream.listen(
      (event) {
        if (predicate(event)) {
          _finish(event);
        }
      },
      onError: (Object _) => _finish(null),
      onDone: () => _finish(null),
    );
  }

  final Completer<Uint8List?> _completer = Completer<Uint8List?>();
  late final StreamSubscription<Uint8List> _sub;
  late final Timer _timer;

  Future<Uint8List?> get future => _completer.future;

  void _finish(Uint8List? value) {
    _timer.cancel();
    unawaited(_sub.cancel());
    if (!_completer.isCompleted) {
      _completer.complete(value);
    }
  }

  Future<void> cancel() async {
    _timer.cancel();
    await _sub.cancel();
    if (!_completer.isCompleted) {
      _completer.complete(null);
    }
  }
}
