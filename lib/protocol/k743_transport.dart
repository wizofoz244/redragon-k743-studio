import 'dart:async';

import 'package:flutter/foundation.dart';

import 'hid_packet_log.dart';
import 'k743_constants.dart';
import 'k743_layout.dart';

/// Shared 20-byte packet codec for the 2.4GHz Wireless HID protocol (Report 0x13).
class K743WirelessPacket {
  K743WirelessPacket._();

  static int checksum(Uint8List pkt20) {
    var sum = 0;
    for (var i = 0; i < K743Constants.wirelessReportLength - 1; i++) {
      sum += pkt20[i];
    }
    return sum & 0xFF;
  }

  static bool verifyChecksum(Uint8List pkt20) {
    if (pkt20.length < K743Constants.wirelessReportLength) return false;
    return checksum(pkt20) == pkt20[K743Constants.wirelessReportLength - 1];
  }

  static Uint8List build({
    required int cmd,
    required int totalPackets,
    required int packetIndex,
    required int subCmd,
    Uint8List? payload,
  }) {
    final pkt = Uint8List(K743Constants.wirelessReportLength);
    final chunkLen = payload == null
        ? 0
        : payload.length.clamp(0, K743Constants.wirelessChunkMax);
    pkt[0] = K743Constants.wirelessReportId;
    pkt[1] = cmd & 0xFF;
    pkt[2] = totalPackets & 0xFF;
    pkt[3] = packetIndex & 0xFF;
    pkt[4] = ((subCmd & 0x0F) << 4) | (chunkLen & 0x0F);
    if (payload != null) {
      for (var i = 0; i < chunkLen; i++) {
        pkt[5 + i] = payload[i];
      }
    }
    pkt[19] = checksum(pkt);
    return pkt;
  }
}

/// Abstract HID transport enabling WebHID in Chrome and mock/FFI backends on desktop.
abstract class K743Transport {
  bool get isConnected;
  bool get isSimulator;
  int get productId;
  bool get isWireless24g;
  String get deviceName;
  Stream<Uint8List> get inputReports;
  ValueNotifier<List<HidPacketLogEntry>> get logs;

  Future<void> connect();
  Future<void> disconnect();

  /// Sends a full 520-byte feature report (index 0 must equal [reportId]).
  Future<void> sendFeatureReport(int reportId, Uint8List fullReport520);

  /// Receives a normalized 520-byte feature report (index 0 equals [reportId]).
  Future<Uint8List> receiveFeatureReport(int reportId);

  /// Sends a full output report (index 0 must equal [reportId]).
  Future<void> sendOutputReport(int reportId, Uint8List fullReport);

  void clearLogs();
  void dispose();
}

/// Full in-memory hardware simulator for offline testing and packet inspection.
class MockK743Transport implements K743Transport {
  MockK743Transport({
    this.ioDelay = Duration.zero,
    this.simulateWireless24g = false,
    this.wirelessOnline = true,
  }) {
    _initDefaults();
  }

  final Duration ioDelay;
  final bool simulateWireless24g;
  bool wirelessOnline;

  final StreamController<Uint8List> _inputController =
      StreamController<Uint8List>.broadcast();
  final HidPacketLogBuffer _logBuffer = HidPacketLogBuffer();
  @override
  final ValueNotifier<List<HidPacketLogEntry>> logs = ValueNotifier([]);

  bool _connected = false;
  bool _disposed = false;
  int _pendingReadCmd = 0;
  int _pendingReadSubCmd = 0;
  int _pendingReadPktIdx = 0;
  int _pendingReadLen = 0;

  late Uint8List _ledConfig;
  late Uint8List _rgbTab;
  late Uint8List _gameRgb;
  late List<Uint8List> _matrixLayers;

  final List<Uint8List> sentFrames = [];
  DateTime? lastSyncedClock;
  Uint8List? lastClockPayload;
  int gifStartCount = 0;
  int gifCommitCount = 0;
  int gifCancelCount = 0;

  void _initDefaults() {
    _ledConfig = Uint8List(K743Constants.ledConfigLength);
    _ledConfig[0x02] = 2; // debounce
    _ledConfig[0x03] = 2;
    _ledConfig[0x0A] =
        10; // Retro Snake (hwMode 10 -> DefLedIndex 10, tableIndex 9)
    _ledConfig[0x16] = 10; // tap delay
    _ledConfig[0x18] = 10; // sleep 10 min
    _ledConfig[0x38] = 0xFF;
    _ledConfig[0x39] = 0xFF;
    _ledConfig[0x3A + 2 * 9] = 16; // brightness level 3 (HW 16)
    _ledConfig[0x3B + 2 * 9] =
        (2 << 4) | 7; // speed 2, random/rainbow color slot
    _ledConfig[0x7E] = K743Constants.magicByte0;
    _ledConfig[0x7F] = K743Constants.magicByte1;

    _rgbTab = Uint8List(K743Constants.ledRgbTabLength);
    final defaults = [
      [255, 0, 0],
      [255, 128, 0],
      [255, 255, 0],
      [0, 255, 0],
      [0, 255, 255],
      [0, 128, 255],
      [180, 0, 255],
    ];
    for (var m = 0; m < 20; m++) {
      for (var c = 0; c < 7; c++) {
        final off = (m * 7 + c) * 3;
        _rgbTab[off] = defaults[c][0];
        _rgbTab[off + 1] = defaults[c][1];
        _rgbTab[off + 2] = defaults[c][2];
      }
    }
    _rgbTab[0x1FE] = K743Constants.magicByte0;
    _rgbTab[0x1FF] = K743Constants.magicByte1;

    _gameRgb = Uint8List(K743Constants.gameRgbLength);
    for (final k in K743Layout.keys) {
      final m = k.matrixIndex;
      if (['W', 'A', 'S', 'D'].contains(k.label)) {
        _gameRgb[m] = 255;
        _gameRgb[K743Constants.gameRgbPlaneLength + m] = 40;
        _gameRgb[K743Constants.gameRgbPlaneLength * 2 + m] = 40;
      } else {
        _gameRgb[m] = 0;
        _gameRgb[K743Constants.gameRgbPlaneLength + m] = 180;
        _gameRgb[K743Constants.gameRgbPlaneLength * 2 + m] = 255;
      }
    }

    _matrixLayers = List.generate(K743Constants.layerCount, (layer) {
      final buf = Uint8List(K743Constants.matrixLayerLength);
      if (layer == 0) {
        for (final k in K743Layout.keys) {
          final off = k.matrixIndex * 4;
          if (k.label == 'FN') {
            buf[off] = 0x0D;
          } else if (k.isWheel) {
            buf[off] = 0x02;
            buf[off + 2] = 0x00;
            buf[off + 3] = 0xE2;
          } else {
            buf[off] = 0x00;
            buf[off + 1] = 0x00;
            buf[off + 2] = 0x00;
            buf[off + 3] = k.defaultHidUsage;
          }
        }
      }
      buf[508] = 0x00;
      buf[509] = 0x00;
      buf[510] = K743Constants.magicByte0;
      buf[511] = K743Constants.magicByte1;
      return buf;
    });
  }

  void _record(
    HidPacketDirection dir,
    HidPacketKind kind,
    int reportId,
    Uint8List bytes,
    String summary,
  ) {
    if (_disposed) return;
    _logBuffer.add(
      HidPacketLogEntry(
        timestamp: DateTime.now(),
        direction: dir,
        kind: kind,
        reportId: reportId,
        bytes: Uint8List.fromList(bytes),
        summary: summary,
      ),
    );
    logs.value = _logBuffer.entries;
  }

  @override
  bool get isConnected => _connected;

  @override
  bool get isSimulator => true;

  @override
  int get productId => simulateWireless24g
      ? K743Constants.wirelessProductId
      : K743Constants.wiredProductId;

  @override
  bool get isWireless24g => simulateWireless24g;

  @override
  String get deviceName => simulateWireless24g
      ? '${K743Constants.modelName} (2.4G Sim)'
      : '${K743Constants.modelName} (Simulator)';

  @override
  Stream<Uint8List> get inputReports => _inputController.stream;

  @override
  Future<void> connect() async {
    _connected = true;
    _record(
      HidPacketDirection.rx,
      HidPacketKind.info,
      simulateWireless24g
          ? K743Constants.wirelessReportId
          : K743Constants.reportId,
      Uint8List(0),
      'Simulator connected (${simulateWireless24g ? "2.4GHz" : "Wired"})',
    );
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    _record(
      HidPacketDirection.rx,
      HidPacketKind.info,
      simulateWireless24g
          ? K743Constants.wirelessReportId
          : K743Constants.reportId,
      Uint8List(0),
      'Simulator disconnected',
    );
  }

  @override
  Future<void> sendFeatureReport(int reportId, Uint8List fullReport520) async {
    if (!_connected) throw StateError('Simulator not connected');
    if (ioDelay > Duration.zero) await Future<void>.delayed(ioDelay);

    final cmd = fullReport520[1];
    final subCmd = fullReport520[2];
    final frameIdx = fullReport520[3];
    final pktOrTotal = fullReport520[4];
    final pktIdx = fullReport520[5];
    final len = fullReport520[6] | (fullReport520[7] << 8);
    final payload = fullReport520.sublist(8, 8 + len.clamp(0, 512));

    _record(
      HidPacketDirection.tx,
      HidPacketKind.feature,
      reportId,
      fullReport520.sublist(0, (8 + len).clamp(8, 520)),
      _describeCmd(cmd, subCmd, pktIdx, len),
    );

    if ((cmd & 0x80) != 0) {
      _pendingReadCmd = cmd & 0x7F;
      _pendingReadSubCmd = subCmd;
      _pendingReadPktIdx = pktIdx;
      _pendingReadLen = len;
      return;
    }

    switch (cmd) {
      case K743Constants.cmdLed:
        _copySlice(_ledConfig, pktIdx * 512, payload);
        break;
      case K743Constants.cmdLedRgbTab:
        _copySlice(_rgbTab, pktIdx * 512, payload);
        break;
      case K743Constants.cmdGameRgb:
        _copySlice(_gameRgb, pktIdx * 512, payload);
        break;
      case K743Constants.cmdMatrix:
        if (subCmd < _matrixLayers.length) {
          _copySlice(_matrixLayers[subCmd], pktIdx * 512, payload);
        }
        break;
      case K743Constants.cmdScreenParam:
        _handleClockPayload(payload);
        break;
      case K743Constants.cmdGifParam:
        final flag = payload.isNotEmpty ? payload[0] : 0;
        if ((flag & 0x40) != 0) {
          gifStartCount++;
          sentFrames.clear();
          _emitWiredAck(0x00);
        } else if ((flag & 0x80) != 0) {
          gifCancelCount++;
        } else {
          gifCommitCount++;
        }
        break;
      case K743Constants.cmdScreenPage:
        while (sentFrames.length <= frameIdx) {
          sentFrames.add(Uint8List(K743Constants.screenFrameBytes));
        }
        _copySlice(sentFrames[frameIdx], pktOrTotal * 512, payload);
        _emitWiredAck(pktOrTotal);
        break;
      case K743Constants.cmdReset:
        _initDefaults();
        break;
    }
  }

  @override
  Future<void> sendOutputReport(int reportId, Uint8List fullReport) async {
    if (!_connected) throw StateError('Simulator not connected');
    if (ioDelay > Duration.zero) await Future<void>.delayed(ioDelay);
    if (reportId != K743Constants.wirelessReportId ||
        fullReport.length != K743Constants.wirelessReportLength) {
      throw ArgumentError('Expected 20-byte Report 0x13 output packet');
    }

    final cmd = fullReport[1];
    final totalPkts = fullReport[2];
    final pktIdx = fullReport[3];
    final subCmd = (fullReport[4] >> 4) & 0x0F;
    final len = (fullReport[4] & 0x0F).clamp(0, K743Constants.wirelessChunkMax);
    final payload = fullReport.sublist(5, 5 + len);

    _record(
      HidPacketDirection.tx,
      HidPacketKind.output,
      reportId,
      fullReport,
      '2.4G CMD 0x${cmd.toRadixString(16).toUpperCase()} sub=$subCmd pkt=$pktIdx/$totalPkts len=$len',
    );

    if (!K743WirelessPacket.verifyChecksum(fullReport)) {
      _emitWirelessNack(cmd, pktIdx);
      return;
    }

    switch (cmd) {
      case K743Constants.cmd3632Password:
        _emitWirelessReadResponses(
          cmd,
          subCmd,
          Uint8List.fromList(K743Constants.expectedPassword),
          zeroChecksum: true,
        );
        return;
      case K743Constants.cmd3632Online:
        _emitWirelessReadResponses(
          cmd,
          subCmd,
          Uint8List.fromList([wirelessOnline ? 1 : 0]),
        );
        return;
      case 0x41: // GetMatrix
        if (subCmd < _matrixLayers.length) {
          _emitWirelessReadResponses(cmd, subCmd, _matrixLayers[subCmd]);
        }
        return;
      case 0x42: // GetGame
        _emitWirelessReadResponses(cmd, subCmd, _gameRgb);
        return;
      case 0x44: // GetLED
        _emitWirelessReadResponses(cmd, subCmd, _ledConfig);
        return;
      case 0x49: // GetLedRgbTab
        _emitWirelessReadResponses(cmd, subCmd, _rgbTab);
        return;
      case K743Constants.cmd3632Matrix:
        if (subCmd < _matrixLayers.length) {
          _copySlice(
            _matrixLayers[subCmd],
            pktIdx * K743Constants.wirelessChunkMax,
            payload,
          );
        }
        break;
      case K743Constants.cmd3632GameRgb:
        _copySlice(_gameRgb, pktIdx * K743Constants.wirelessChunkMax, payload);
        break;
      case K743Constants.cmd3632Led:
        _copySlice(
          _ledConfig,
          pktIdx * K743Constants.wirelessChunkMax,
          payload,
        );
        break;
      case K743Constants.cmd3632LedRgbTab:
        _copySlice(_rgbTab, pktIdx * K743Constants.wirelessChunkMax, payload);
        break;
      case K743Constants.cmd3632ScreenParam:
        _handleClockPayload(payload);
        break;
      case K743Constants.cmd3632Reset:
        _initDefaults();
        return; // Reset does not wait for ACK in 2.4GHz Wireless mode
    }

    _emitWirelessAck(cmd, pktIdx, subCmd);
  }

  void _copySlice(Uint8List dst, int offset, Uint8List payload) {
    for (var i = 0; i < payload.length && offset + i < dst.length; i++) {
      dst[offset + i] = payload[i];
    }
  }

  void _handleClockPayload(Uint8List payload) {
    lastClockPayload = Uint8List.fromList(payload);
    if (payload.length >= 11) {
      final yr = payload[3] | (payload[4] << 8);
      lastSyncedClock = DateTime(
        yr,
        payload[5],
        payload[6],
        payload[7],
        payload[8],
        payload[9],
      );
    }
  }

  void _emitWiredAck(int chunkIdx) {
    final ack = Uint8List.fromList([
      K743Constants.reportId,
      K743Constants.inputAckCmd,
      0x00,
      0x01,
      chunkIdx & 0xFF,
      0x00,
      0x00,
      0x00,
    ]);
    _pushInput(ack, 'ACK chunk=${chunkIdx & 0xFF}');
  }

  void _emitWirelessAck(int cmd, int pktIdx, int subCmd) {
    final ack = K743WirelessPacket.build(
      cmd: cmd,
      totalPackets: 1,
      packetIndex: pktIdx,
      subCmd: subCmd,
    );
    _pushInput(
      ack,
      '2.4G ACK cmd=0x${cmd.toRadixString(16).toUpperCase()} pkt=$pktIdx',
    );
  }

  void _emitWirelessNack(int cmd, int pktIdx) {
    final nack = K743WirelessPacket.build(
      cmd: cmd,
      totalPackets: 0x81,
      packetIndex: pktIdx,
      subCmd: 0,
    );
    _pushInput(nack, '2.4G NACK cmd=0x${cmd.toRadixString(16).toUpperCase()}');
  }

  void _emitWirelessReadResponses(
    int cmd,
    int subCmd,
    Uint8List data, {
    bool zeroChecksum = false,
  }) {
    final total = data.isEmpty
        ? 1
        : (data.length + K743Constants.wirelessChunkMax - 1) ~/
              K743Constants.wirelessChunkMax;
    for (var i = 0; i < total; i++) {
      final start = i * K743Constants.wirelessChunkMax;
      final end = (start + K743Constants.wirelessChunkMax).clamp(
        0,
        data.length,
      );
      final pkt = K743WirelessPacket.build(
        cmd: cmd,
        totalPackets: total,
        packetIndex: i,
        subCmd: subCmd,
        payload: data.sublist(start, end),
      );
      if (zeroChecksum) {
        pkt[19] = 0x00;
      }
      _pushInput(
        pkt,
        '2.4G DATA cmd=0x${cmd.toRadixString(16).toUpperCase()} pkt=$i/$total',
      );
    }
  }

  void _pushInput(Uint8List bytes, String summary) {
    scheduleMicrotask(() {
      if (!_inputController.isClosed) {
        _record(
          HidPacketDirection.rx,
          HidPacketKind.input,
          bytes[0],
          bytes,
          summary,
        );
        _inputController.add(bytes);
      }
    });
  }

  @override
  Future<Uint8List> receiveFeatureReport(int reportId) async {
    if (!_connected) throw StateError('Simulator not connected');
    if (ioDelay > Duration.zero) await Future<void>.delayed(ioDelay);

    final out = Uint8List(K743Constants.featureReportLength);
    out[0] = reportId;
    out[1] = _pendingReadCmd | 0x80;
    out[2] = _pendingReadSubCmd;
    out[5] = _pendingReadPktIdx;
    out[6] = _pendingReadLen & 0xFF;
    out[7] = (_pendingReadLen >> 8) & 0xFF;

    Uint8List? src;
    switch (_pendingReadCmd) {
      case K743Constants.cmdPassword:
        src = Uint8List.fromList(K743Constants.expectedPassword);
        break;
      case K743Constants.cmdLed:
        src = _ledConfig;
        break;
      case K743Constants.cmdLedRgbTab:
        src = _rgbTab;
        break;
      case K743Constants.cmdGameRgb:
        src = _gameRgb;
        break;
      case K743Constants.cmdMatrix:
        if (_pendingReadSubCmd < _matrixLayers.length) {
          src = _matrixLayers[_pendingReadSubCmd];
        }
        break;
    }

    if (src != null) {
      final start = _pendingReadPktIdx * 512;
      for (var i = 0; i < _pendingReadLen && start + i < src.length; i++) {
        out[8 + i] = src[start + i];
      }
    }

    _record(
      HidPacketDirection.rx,
      HidPacketKind.feature,
      reportId,
      out.sublist(0, (8 + _pendingReadLen).clamp(8, 520)),
      'READ 0x${(_pendingReadCmd | 0x80).toRadixString(16).toUpperCase()} (${_pendingReadLen}B)',
    );
    return out;
  }

  static String _describeCmd(int cmd, int subCmd, int pktIdx, int len) {
    final c = cmd.toRadixString(16).padLeft(2, '0').toUpperCase();
    return 'CMD 0x$c sub=$subCmd pkt=$pktIdx len=$len';
  }

  @override
  void clearLogs() {
    _logBuffer.clear();
    if (!_disposed) {
      logs.value = [];
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (!_inputController.isClosed) {
      unawaited(_inputController.close());
    }
    logs.dispose();
  }
}
