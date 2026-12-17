import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

import 'hid_packet_log.dart';
import 'k743_constants.dart';
import 'k743_transport.dart';

@JS('navigator.hid')
external _WebHidApi? get _navigatorHid;

extension type _WebHidApi(JSObject _) implements JSObject {
  external JSPromise<JSArray<_WebHidDevice>> requestDevice(JSObject options);
  external JSPromise<JSArray<_WebHidDevice>> getDevices();
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
}

extension type _WebHidDevice(JSObject _) implements JSObject {
  external bool get opened;
  external int get vendorId;
  external int get productId;
  external String get productName;
  external JSArray<_WebHidCollection> get collections;
  external JSPromise<JSAny?> open();
  external JSPromise<JSAny?> close();
  external JSPromise<JSAny?> sendReport(int reportId, JSUint8Array data);
  external JSPromise<JSAny?> sendFeatureReport(int reportId, JSUint8Array data);
  external JSPromise<JSDataView> receiveFeatureReport(int reportId);
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
}

extension type _WebHidCollection(JSObject _) implements JSObject {
  external int get usagePage;
  external int get usage;
  external JSArray<JSObject>? get featureReports;
  external JSArray<JSObject>? get outputReports;
  external JSArray<JSObject>? get inputReports;
}

extension type _HidInputReportEvent(JSObject _) implements JSObject {
  external int get reportId;
  external JSDataView get data;
}

extension type _HidConnectionEvent(JSObject _) implements JSObject {
  external _WebHidDevice get device;
}

bool get isWebHidSupported => _navigatorHid != null;

/// Chrome WebHID transport for K743SP-PRO-RGB (Wired 0x019D + 2.4GHz 0x0150).
class WebHidTransport implements K743Transport {
  WebHidTransport({this.onUnexpectedDisconnect});

  final VoidCallback? onUnexpectedDisconnect;

  final StreamController<Uint8List> _inputController =
      StreamController<Uint8List>.broadcast();
  final HidPacketLogBuffer _logBuffer = HidPacketLogBuffer();
  @override
  final ValueNotifier<List<HidPacketLogEntry>> logs = ValueNotifier([]);

  _WebHidDevice? _device;
  JSFunction? _inputListener;
  JSFunction? _disconnectListener;
  bool _connected = false;

  @override
  bool get isConnected => _connected && (_device?.opened ?? false);

  @override
  bool get isSimulator => false;

  @override
  int get productId => _device?.productId ?? K743Constants.wiredProductId;

  @override
  bool get isWireless24g =>
      (_device?.productId ?? 0) == K743Constants.wirelessProductId;

  @override
  String get deviceName => _device?.productName ?? K743Constants.modelName;

  @override
  Stream<Uint8List> get inputReports => _inputController.stream;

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

  static JSObject _buildRequestOptions() {
    final wiredFilter = JSObject();
    wiredFilter['vendorId'] = K743Constants.vendorId.toJS;
    wiredFilter['productId'] = K743Constants.wiredProductId.toJS;
    wiredFilter['usagePage'] = K743Constants.hidUsagePage.toJS;

    final wirelessFilter = JSObject();
    wirelessFilter['vendorId'] = K743Constants.vendorId.toJS;
    wirelessFilter['productId'] = K743Constants.wirelessProductId.toJS;
    wirelessFilter['usagePage'] = K743Constants.hidUsagePage.toJS;

    final options = JSObject();
    options['filters'] = <JSObject>[wiredFilter, wirelessFilter].toJS;
    return options;
  }

  static bool _hasReportId(JSArray<JSObject>? list, int reportId) {
    if (list == null) return false;
    for (final rep in list.toDart) {
      final rid = rep['reportId'];
      if (rid != null && (rid as JSNumber).toDartInt == reportId) {
        return true;
      }
    }
    return false;
  }

  static int _scoreDevice(_WebHidDevice d) {
    var score = 0;
    for (final c in d.collections.toDart) {
      if (c.usagePage == K743Constants.hidUsagePage) {
        score += 10;
        if (c.usage == K743Constants.hidUsagePrimary) score += 20;
        if (c.usage == K743Constants.hidUsageSecondary) score += 5;
        if (_hasReportId(c.featureReports, K743Constants.reportId)) {
          score += 50;
        }
        if (_hasReportId(c.outputReports, K743Constants.wirelessReportId) ||
            _hasReportId(c.inputReports, K743Constants.wirelessReportId)) {
          score += 50;
        }
      }
    }
    return score;
  }

  @override
  Future<void> connect() async {
    final hid = _navigatorHid;
    if (hid == null) {
      throw UnsupportedError(
        'WebHID is unavailable. Use Chrome, Edge, Brave, or Arc on HTTPS/localhost.',
      );
    }

    final devicesJs = await hid.requestDevice(_buildRequestOptions()).toDart;
    final devices = devicesJs.toDart;
    if (devices.isEmpty) {
      throw StateError('No K743 keyboard selected.');
    }

    devices.sort((a, b) => _scoreDevice(b).compareTo(_scoreDevice(a)));
    final chosen = devices.first;

    if (!chosen.opened) {
      await chosen.open().toDart;
    }

    _detachListeners();
    _device = chosen;
    _connected = true;

    _inputListener = ((JSObject ev) {
      final event = _HidInputReportEvent(ev);
      final rid = event.reportId;
      if (rid != K743Constants.reportId &&
          rid != K743Constants.wirelessReportId) {
        return;
      }
      final view = event.data.toDart;
      final raw = view.buffer.asUint8List(
        view.offsetInBytes,
        view.lengthInBytes,
      );
      final targetLen = rid == K743Constants.wirelessReportId
          ? K743Constants.wirelessReportLength
          : K743Constants.inputReportLength;
      final normalized = _normalizeReport(rid, raw, targetLen);
      final summary = rid == K743Constants.wirelessReportId
          ? '2.4G IN cmd=0x${normalized[1].toRadixString(16).toUpperCase()} pkt=${normalized[3]}'
          : 'IN cmd=0x${normalized[1].toRadixString(16).toUpperCase()} chk=${normalized[4]}';
      _record(
        HidPacketDirection.rx,
        HidPacketKind.input,
        rid,
        normalized,
        summary,
      );
      if (!_inputController.isClosed) {
        _inputController.add(normalized);
      }
    }).toJS;
    chosen.addEventListener('inputreport', _inputListener!);

    _disconnectListener = ((JSObject ev) {
      final connEv = _HidConnectionEvent(ev);
      if (connEv.device == _device) {
        _connected = false;
        _detachListeners();
        _record(
          HidPacketDirection.rx,
          HidPacketKind.info,
          K743Constants.reportId,
          Uint8List(0),
          'USB HID device disconnected',
        );
        onUnexpectedDisconnect?.call();
      }
    }).toJS;
    hid.addEventListener('disconnect', _disconnectListener!);

    final modeTag = chosen.productId == K743Constants.wirelessProductId
        ? '2.4GHz Wireless'
        : 'Wired USB-C';
    _record(
      HidPacketDirection.rx,
      HidPacketKind.info,
      chosen.productId == K743Constants.wirelessProductId
          ? K743Constants.wirelessReportId
          : K743Constants.reportId,
      Uint8List(0),
      'Connected ($modeTag): ${chosen.productName} (VID=0x${chosen.vendorId.toRadixString(16).toUpperCase()}, PID=0x${chosen.productId.toRadixString(16).toUpperCase()})',
    );
  }

  void _detachListeners() {
    if (_device != null && _inputListener != null) {
      _device!.removeEventListener('inputreport', _inputListener!);
    }
    if (_navigatorHid != null && _disconnectListener != null) {
      _navigatorHid!.removeEventListener('disconnect', _disconnectListener!);
    }
    _inputListener = null;
    _disconnectListener = null;
  }

  static Uint8List _normalizeReport(int reportId, Uint8List raw, int totalLen) {
    if (raw.length == totalLen && raw[0] == reportId) {
      return Uint8List.fromList(raw);
    }
    final out = Uint8List(totalLen);
    out[0] = reportId;
    final copyLen = raw.length.clamp(0, totalLen - 1);
    for (var i = 0; i < copyLen; i++) {
      out[1 + i] = raw[i];
    }
    return out;
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    _detachListeners();
    final dev = _device;
    _device = null;
    if (dev != null && dev.opened) {
      await dev.close().toDart;
    }
  }

  @override
  Future<void> sendFeatureReport(int reportId, Uint8List fullReport520) async {
    final dev = _device;
    if (!isConnected || dev == null) {
      throw StateError('WebHID device not connected');
    }
    if (fullReport520.length != K743Constants.featureReportLength) {
      throw ArgumentError('Expected 520-byte feature report');
    }
    // WebHID prepends reportId automatically; pass bytes 1..519 (519 bytes).
    final payload519 = Uint8List.sublistView(fullReport520, 1);
    final len = fullReport520[6] | (fullReport520[7] << 8);
    _record(
      HidPacketDirection.tx,
      HidPacketKind.feature,
      reportId,
      fullReport520.sublist(0, (8 + len).clamp(8, 520)),
      'TX cmd=0x${fullReport520[1].toRadixString(16).toUpperCase()} sub=${fullReport520[2]} len=$len',
    );
    await dev.sendFeatureReport(reportId, payload519.toJS).toDart;
  }

  @override
  Future<Uint8List> receiveFeatureReport(int reportId) async {
    final dev = _device;
    if (!isConnected || dev == null) {
      throw StateError('WebHID device not connected');
    }
    final view = (await dev.receiveFeatureReport(reportId).toDart).toDart;
    final raw = view.buffer.asUint8List(view.offsetInBytes, view.lengthInBytes);
    final normalized = _normalizeReport(
      reportId,
      raw,
      K743Constants.featureReportLength,
    );
    final len = normalized[6] | (normalized[7] << 8);
    _record(
      HidPacketDirection.rx,
      HidPacketKind.feature,
      reportId,
      normalized.sublist(0, (8 + len).clamp(8, 520)),
      'RX cmd=0x${normalized[1].toRadixString(16).toUpperCase()} len=$len',
    );
    return normalized;
  }

  @override
  Future<void> sendOutputReport(int reportId, Uint8List fullReport) async {
    final dev = _device;
    if (!isConnected || dev == null) {
      throw StateError('WebHID device not connected');
    }
    if (fullReport.isEmpty || fullReport[0] != reportId) {
      throw ArgumentError('Output report byte[0] must match reportId');
    }
    // WebHID prepends reportId automatically; pass bytes 1..end.
    final payload = Uint8List.sublistView(fullReport, 1);
    _record(
      HidPacketDirection.tx,
      HidPacketKind.output,
      reportId,
      fullReport,
      '2.4G TX cmd=0x${fullReport[1].toRadixString(16).toUpperCase()} pkt=${fullReport[3]}/${fullReport[2]}',
    );
    await dev.sendReport(reportId, payload.toJS).toDart;
  }

  @override
  void clearLogs() {
    _logBuffer.clear();
    logs.value = [];
  }

  @override
  void dispose() {
    _detachListeners();
    _inputController.close();
    logs.dispose();
  }
}

K743Transport createWebHidTransport({VoidCallback? onUnexpectedDisconnect}) {
  return WebHidTransport(onUnexpectedDisconnect: onUnexpectedDisconnect);
}
