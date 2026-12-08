import 'dart:async';
import 'package:flutter/foundation.dart';
import 'hid_packet_log.dart';
import 'k743_constants.dart';
import 'k743_layout.dart';

/// Abstract HID transport enabling WebHID in Chrome and mock/FFI backends on desktop.
abstract class K743Transport {
  bool get isConnected;
  bool get isSimulator;
  String get deviceName;
  Stream<Uint8List> get inputReports;
  ValueNotifier<List<HidPacketLogEntry>> get logs;

  Future<void> connect();
  Future<void> disconnect();

  /// Sends a full 520-byte feature report (index 0 must equal [reportId]).
  Future<void> sendFeatureReport(int reportId, Uint8List fullReport520);

  /// Receives a normalized 520-byte feature report (index 0 equals [reportId]).
  Future<Uint8List> receiveFeatureReport(int reportId);

  void clearLogs();
  void dispose();
}

/// Full in-memory hardware simulator for offline testing and packet inspection.
class MockK743Transport implements K743Transport {
  MockK743Transport({this.ioDelay = Duration.zero}) {
    _initDefaults();
  }

  final Duration ioDelay;
  final StreamController<Uint8List> _inputController =
      StreamController<Uint8List>.broadcast();
  final HidPacketLogBuffer _logBuffer = HidPacketLogBuffer();
  @override
  final ValueNotifier<List<HidPacketLogEntry>> logs = ValueNotifier([]);

  bool _connected = false;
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
    _ledConfig[0x08] = 10; // tap delay
    _ledConfig[0x09] = 10; // sleep 10 min
    _ledConfig[0x21] = 5; // Flowing Stream (hwMode 5 -> DefLedIndex 10)
    _ledConfig[0x22] = 7; // random/rainbow color slot
    _ledConfig[0x23] = 16; // brightness level 3 (HW 16)
    _ledConfig[0x24] = 2; // speed 2
    _ledConfig[0x53 + 2 * 5] = 16;
    _ledConfig[0x54 + 2 * 5] = (2 << 4) | 7;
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
    // Subtle crimson WASD + cyan arrows default for simulator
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
            buf[off + 3] = 0xE2; // Mute press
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
  String get deviceName => '${K743Constants.modelName} (Simulator)';

  @override
  Stream<Uint8List> get inputReports => _inputController.stream;

  @override
  Future<void> connect() async {
    _connected = true;
    _record(
      HidPacketDirection.rx,
      HidPacketKind.info,
      K743Constants.reportId,
      Uint8List(0),
      'Simulator connected',
    );
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    _record(
      HidPacketDirection.rx,
      HidPacketKind.info,
      K743Constants.reportId,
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
        final offset = pktIdx * 512;
        for (var i = 0; i < payload.length && offset + i < _ledConfig.length; i++) {
          _ledConfig[offset + i] = payload[i];
        }
        break;
      case K743Constants.cmdLedRgbTab:
        final offset = pktIdx * 512;
        for (var i = 0; i < payload.length && offset + i < _rgbTab.length; i++) {
          _rgbTab[offset + i] = payload[i];
        }
        break;
      case K743Constants.cmdGameRgb:
        final offset = pktIdx * 512;
        for (var i = 0; i < payload.length && offset + i < _gameRgb.length; i++) {
          _gameRgb[offset + i] = payload[i];
        }
        break;
      case K743Constants.cmdMatrix:
        if (subCmd < _matrixLayers.length) {
          final offset = pktIdx * 512;
          final target = _matrixLayers[subCmd];
          for (var i = 0; i < payload.length && offset + i < target.length; i++) {
            target[offset + i] = payload[i];
          }
        }
        break;
      case K743Constants.cmdScreenParam:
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
        break;
      case K743Constants.cmdGifParam:
        final flag = payload.isNotEmpty ? payload[0] : 0;
        if ((flag & 0x40) != 0) {
          gifStartCount++;
          sentFrames.clear();
          _emitAck(0x00);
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
        final offset = pktOrTotal * 512;
        final frame = sentFrames[frameIdx];
        for (var i = 0; i < payload.length && offset + i < frame.length; i++) {
          frame[offset + i] = payload[i];
        }
        _emitAck(pktOrTotal);
        break;
      case K743Constants.cmdReset:
        _initDefaults();
        break;
    }
  }

  void _emitAck(int chunkIdx) {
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
    scheduleMicrotask(() {
      if (!_inputController.isClosed) {
        _record(
          HidPacketDirection.rx,
          HidPacketKind.input,
          K743Constants.reportId,
          ack,
          'ACK chunk=${chunkIdx & 0xFF}',
        );
        _inputController.add(ack);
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
    logs.value = [];
  }

  @override
  void dispose() {
    _inputController.close();
    logs.dispose();
  }
}
