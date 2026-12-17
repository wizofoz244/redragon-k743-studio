import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'hid_packet_log.dart';
import 'k743_constants.dart';
import 'k743_transport.dart';

/// Native macOS HID transport backed by `IOHIDManager` via MethodChannel/EventChannel.
class MacOsHidTransport implements K743Transport {
  MacOsHidTransport({this.onUnexpectedDisconnect});

  static const _methodChannel = MethodChannel(
    'io.github.wizofoz244.k743studio/hid',
  );
  static const _eventChannel = EventChannel(
    'io.github.wizofoz244.k743studio/hid_events',
  );

  final VoidCallback? onUnexpectedDisconnect;

  final _inputController = StreamController<Uint8List>.broadcast();
  final HidPacketLogBuffer _logBuffer = HidPacketLogBuffer();
  @override
  final ValueNotifier<List<HidPacketLogEntry>> logs = ValueNotifier(const []);

  bool _connected = false;
  bool _disposed = false;
  int _productId = K743Constants.wiredProductId;
  String _deviceName = K743Constants.modelName;
  StreamSubscription<dynamic>? _eventSub;

  @override
  bool get isConnected => _connected && !_disposed;

  @override
  bool get isSimulator => false;

  @override
  int get productId => _productId;

  @override
  bool get isWireless24g => _productId == K743Constants.wirelessProductId;

  @override
  String get deviceName => _deviceName;

  @override
  Stream<Uint8List> get inputReports => _inputController.stream;

  static Uint8List normalizeReport(int reportId, Uint8List raw, int totalLen) {
    if (totalLen <= 0) return Uint8List(0);
    if (raw.length == totalLen && raw[0] == reportId) {
      return Uint8List.fromList(raw);
    }
    final out = Uint8List(totalLen);
    out[0] = reportId & 0xFF;
    if (raw.isNotEmpty && raw[0] == reportId && raw.length != totalLen - 1) {
      final copyLen = raw.length.clamp(0, totalLen);
      for (var i = 0; i < copyLen; i++) {
        out[i] = raw[i];
      }
      return out;
    }
    final copyLen = raw.length.clamp(0, totalLen - 1);
    for (var i = 0; i < copyLen; i++) {
      out[1 + i] = raw[i];
    }
    return out;
  }

  @override
  Future<void> connect() async {
    if (_disposed) {
      throw StateError('HID transport has been disposed.');
    }
    if (_connected) return;

    await _eventSub?.cancel();
    _eventSub = _eventChannel.receiveBroadcastStream().listen(
      (event) {
        if (_disposed) return;
        if (event is Map) {
          final type = event['type'];
          if (type == 'input') {
            final reportId = (event['reportId'] as int?) ?? 0;
            final raw = event['report'] as Uint8List? ?? Uint8List(0);
            final targetLen = switch (reportId) {
              K743Constants.wirelessReportId =>
                K743Constants.wirelessReportLength,
              K743Constants.reportId => K743Constants.inputReportLength,
              _ =>
                raw.isNotEmpty && raw[0] == reportId
                    ? raw.length
                    : raw.length + 1,
            };
            final full = normalizeReport(reportId, raw, targetLen);
            if (reportId == K743Constants.wirelessReportId &&
                full.length >= 5) {
              _record(
                HidPacketDirection.rx,
                HidPacketKind.input,
                reportId,
                full,
                '2.4G IN cmd=0x${full[1].toRadixString(16).toUpperCase()} pkt=${full[3]}',
              );
            } else if (reportId == K743Constants.reportId && full.length >= 5) {
              _record(
                HidPacketDirection.rx,
                HidPacketKind.input,
                reportId,
                full,
                'IN cmd=0x${full[1].toRadixString(16).toUpperCase()} chk=${full[4]}',
              );
            } else {
              _record(
                HidPacketDirection.rx,
                HidPacketKind.input,
                reportId,
                full,
                'IN report=0x${reportId.toRadixString(16).toUpperCase()} (${full.length}B)',
              );
            }
            if (!_inputController.isClosed) {
              _inputController.add(full);
            }
          } else if (type == 'disconnected') {
            if (_connected) {
              _connected = false;
              _record(
                HidPacketDirection.rx,
                HidPacketKind.info,
                0,
                Uint8List(0),
                'USB HID device disconnected',
              );
              onUnexpectedDisconnect?.call();
            }
          }
        }
      },
      onError: (Object err) {
        if (_disposed) return;
        _record(
          HidPacketDirection.rx,
          HidPacketKind.info,
          0,
          Uint8List(0),
          'HID event stream error: $err',
        );
        if (_connected) {
          _connected = false;
          onUnexpectedDisconnect?.call();
        }
      },
    );

    try {
      final result = await _methodChannel.invokeMapMethod<String, dynamic>(
        'connect',
      );
      if (_disposed) {
        await disconnect();
        return;
      }
      _productId =
          (result?['productId'] as int?) ?? K743Constants.wiredProductId;
      _deviceName =
          (result?['deviceName'] as String?) ?? K743Constants.modelName;
      _connected = true;

      _record(
        HidPacketDirection.rx,
        HidPacketKind.info,
        0,
        Uint8List(0),
        'Connected (${isWireless24g ? "2.4GHz Wireless" : "Wired"}): $_deviceName '
        '(VID=0x258A, PID=0x${_productId.toRadixString(16).toUpperCase()})',
      );
    } catch (_) {
      await _eventSub?.cancel();
      _eventSub = null;
      rethrow;
    }
  }

  @override
  Future<void> sendFeatureReport(int reportId, Uint8List fullReport520) async {
    if (!isConnected) throw StateError('HID device not connected.');
    final len = fullReport520.length > 7
        ? (fullReport520[6] | (fullReport520[7] << 8))
        : fullReport520.length;
    final logEnd = (8 + len).clamp(8, fullReport520.length);
    _record(
      HidPacketDirection.tx,
      HidPacketKind.feature,
      reportId,
      fullReport520.sublist(0, logEnd),
      'TX cmd=0x${(fullReport520.length > 1 ? fullReport520[1] : 0).toRadixString(16).toUpperCase()} '
      'sub=${fullReport520.length > 2 ? fullReport520[2] : 0} '
      'len=$len',
    );
    await _methodChannel.invokeMethod<void>('sendFeatureReport', {
      'reportId': reportId,
      'report': fullReport520,
    });
  }

  @override
  Future<Uint8List> receiveFeatureReport(int reportId) async {
    if (!isConnected) throw StateError('HID device not connected.');
    final raw =
        await _methodChannel.invokeMethod<Uint8List>('receiveFeatureReport', {
          'reportId': reportId,
          'length': K743Constants.featureReportLength,
        }) ??
        Uint8List(0);
    final full = normalizeReport(
      reportId,
      raw,
      K743Constants.featureReportLength,
    );
    final len = full[6] | (full[7] << 8);
    _record(
      HidPacketDirection.rx,
      HidPacketKind.feature,
      reportId,
      full.sublist(0, (8 + len).clamp(8, K743Constants.featureReportLength)),
      'RX cmd=0x${full[1].toRadixString(16).toUpperCase()} len=$len',
    );
    return full;
  }

  @override
  Future<void> sendOutputReport(int reportId, Uint8List fullReport) async {
    if (!isConnected) throw StateError('HID device not connected.');
    if (reportId == K743Constants.wirelessReportId && fullReport.length >= 5) {
      _record(
        HidPacketDirection.tx,
        HidPacketKind.output,
        reportId,
        fullReport.sublist(0, fullReport.length.clamp(0, 20)),
        '2.4G TX cmd=0x${fullReport[1].toRadixString(16).toUpperCase()} pkt=${fullReport[3]}/${fullReport[2]}',
      );
    } else {
      _record(
        HidPacketDirection.tx,
        HidPacketKind.output,
        reportId,
        fullReport.sublist(0, fullReport.length.clamp(0, 20)),
        'OUT report=0x${reportId.toRadixString(16).toUpperCase()} (${fullReport.length}B)',
      );
    }
    await _methodChannel.invokeMethod<void>('sendOutputReport', {
      'reportId': reportId,
      'report': fullReport,
    });
  }

  @override
  Future<void> disconnect() async {
    final wasConnected = _connected;
    _connected = false;
    final sub = _eventSub;
    _eventSub = null;
    await sub?.cancel();
    if (wasConnected) {
      try {
        await _methodChannel.invokeMethod<void>('disconnect');
      } catch (_) {
        // Ignore platform errors during disconnect/teardown.
      }
    }
  }

  @override
  void clearLogs() {
    _logBuffer.clear();
    if (!_disposed) {
      logs.value = const [];
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final sub = _eventSub;
    _eventSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    unawaited(disconnect().catchError((Object _) {}));
    if (!_inputController.isClosed) {
      unawaited(_inputController.close());
    }
    logs.dispose();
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
}
