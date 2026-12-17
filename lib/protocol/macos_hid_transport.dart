import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'hid_packet_log.dart';
import 'k743_constants.dart';
import 'k743_transport.dart';

/// Native macOS HID transport backed by `IOHIDManager` via MethodChannel/EventChannel.
class MacOsHidTransport implements K743Transport {
  MacOsHidTransport({this.onUnexpectedDisconnect});

  static const _methodChannel = MethodChannel('com.redragon.k743_studio/hid');
  static const _eventChannel =
      EventChannel('com.redragon.k743_studio/hid_events');

  final VoidCallback? onUnexpectedDisconnect;

  final _inputController = StreamController<Uint8List>.broadcast();
  @override
  final ValueNotifier<List<HidPacketLogEntry>> logs = ValueNotifier(const []);

  bool _connected = false;
  int _productId = K743Constants.wiredProductId;
  String _deviceName = K743Constants.modelName;
  StreamSubscription<dynamic>? _eventSub;

  @override
  bool get isConnected => _connected;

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

  @override
  Future<void> connect() async {
    if (_connected) return;

    _eventSub ??= _eventChannel.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        final type = event['type'];
        if (type == 'input') {
          final reportId = (event['reportId'] as int?) ?? 0;
          final full = event['report'] as Uint8List? ?? Uint8List(0);
          if (reportId == K743Constants.wirelessReportId && full.length >= 5) {
            _log(
              HidPacketDirection.rx,
              HidPacketKind.input,
              reportId,
              '2.4G IN cmd=0x${full[1].toRadixString(16)} pkt=${full[3]}',
              bytes: full,
            );
          } else {
            _log(
              HidPacketDirection.rx,
              HidPacketKind.input,
              reportId,
              'IN report=0x${reportId.toRadixString(16)} (${full.length}B)',
              bytes: full,
            );
          }
          _inputController.add(full);
        } else if (type == 'disconnected') {
          if (_connected) {
            _connected = false;
            onUnexpectedDisconnect?.call();
          }
        }
      }
    });

    final result = await _methodChannel.invokeMapMethod<String, dynamic>('connect');
    _productId =
        (result?['productId'] as int?) ?? K743Constants.wiredProductId;
    _deviceName =
        (result?['deviceName'] as String?) ?? K743Constants.modelName;
    _connected = true;

    _log(
      HidPacketDirection.rx,
      HidPacketKind.info,
      0,
      'Connected (${isWireless24g ? "2.4GHz Wireless" : "Wired"}): $_deviceName '
      '(VID=0x258A, PID=0x${_productId.toRadixString(16).toUpperCase()})',
    );
  }

  @override
  Future<void> sendFeatureReport(int reportId, Uint8List fullReport520) async {
    if (!_connected) throw StateError('HID device not connected.');
    _log(
      HidPacketDirection.tx,
      HidPacketKind.feature,
      reportId,
      'TX cmd=0x${(fullReport520.length > 1 ? fullReport520[1] : 0).toRadixString(16)} '
      'sub=${fullReport520.length > 2 ? fullReport520[2] : 0} '
      'len=${fullReport520.length > 7 ? (fullReport520[6] | (fullReport520[7] << 8)) : fullReport520.length}',
      bytes: Uint8List.fromList(fullReport520.take(14).toList()),
    );
    await _methodChannel.invokeMethod<void>('sendFeatureReport', {
      'reportId': reportId,
      'report': fullReport520,
    });
  }

  @override
  Future<Uint8List> receiveFeatureReport(int reportId) async {
    if (!_connected) throw StateError('HID device not connected.');
    final full = await _methodChannel.invokeMethod<Uint8List>(
          'receiveFeatureReport',
          {
            'reportId': reportId,
            'length': K743Constants.featureReportLength,
          },
        ) ??
        Uint8List(K743Constants.featureReportLength);
    _log(
      HidPacketDirection.rx,
      HidPacketKind.feature,
      reportId,
      'RX cmd=0x${(full.length > 1 ? full[1] : 0).toRadixString(16)} '
      'len=${full.length > 7 ? (full[6] | (full[7] << 8)) : full.length}',
      bytes: Uint8List.fromList(full.take(14).toList()),
    );
    return full;
  }

  @override
  Future<void> sendOutputReport(int reportId, Uint8List fullReport) async {
    if (!_connected) throw StateError('HID device not connected.');
    if (reportId == K743Constants.wirelessReportId && fullReport.length >= 5) {
      _log(
        HidPacketDirection.tx,
        HidPacketKind.output,
        reportId,
        '2.4G TX cmd=0x${fullReport[1].toRadixString(16)} pkt=${fullReport[3]}/${fullReport[2]}',
        bytes: Uint8List.fromList(fullReport.take(20).toList()),
      );
    } else {
      _log(
        HidPacketDirection.tx,
        HidPacketKind.output,
        reportId,
        'OUT report=0x${reportId.toRadixString(16)} (${fullReport.length}B)',
        bytes: Uint8List.fromList(fullReport.take(20).toList()),
      );
    }
    await _methodChannel.invokeMethod<void>('sendOutputReport', {
      'reportId': reportId,
      'report': fullReport,
    });
  }

  @override
  Future<void> disconnect() async {
    if (!_connected) return;
    _connected = false;
    await _methodChannel.invokeMethod<void>('disconnect');
    await _eventSub?.cancel();
    _eventSub = null;
  }

  @override
  void clearLogs() {
    logs.value = const [];
  }

  @override
  void dispose() {
    disconnect();
    _inputController.close();
    logs.dispose();
  }

  void _log(
    HidPacketDirection dir,
    HidPacketKind kind,
    int reportId,
    String summary, {
    Uint8List? bytes,
  }) {
    final next = List<HidPacketLogEntry>.from(logs.value);
    next.insert(
      0,
      HidPacketLogEntry(
        timestamp: DateTime.now(),
        direction: dir,
        kind: kind,
        reportId: reportId,
        summary: summary,
        bytes: bytes ?? Uint8List(0),
      ),
    );
    if (next.length > 250) next.removeRange(250, next.length);
    logs.value = next;
  }
}
