import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'hid_packet_log.dart';
import 'k743_constants.dart';
import 'k743_transport.dart';

// Win32 constants
const int _digcfPresent = 0x00000002;
const int _digcfDeviceInterface = 0x00000010;
const int _genericRead = 0x80000000;
const int _genericWrite = 0x40000000;
const int _fileShareRead = 0x00000001;
const int _fileShareWrite = 0x00000002;
const int _openExisting = 3;
const int _invalidHandleValue = -1;

final class _Guid extends Struct {
  @Uint32()
  external int data1;
  @Uint16()
  external int data2;
  @Uint16()
  external int data3;
  @Array(8)
  external Array<Uint8> data4;
}

final class _HiddAttributes extends Struct {
  @Uint32()
  external int size;
  @Uint16()
  external int vendorId;
  @Uint16()
  external int productId;
  @Uint16()
  external int versionNumber;
}

final class _HidpCaps extends Struct {
  @Uint16()
  external int usage;
  @Uint16()
  external int usagePage;
  @Uint16()
  external int inputReportByteLength;
  @Uint16()
  external int outputReportByteLength;
  @Uint16()
  external int featureReportByteLength;
  @Array(17)
  external Array<Uint16> reserved;
  @Uint16()
  external int numberLinkCollectionNodes;
  @Uint16()
  external int numberInputButtonCaps;
  @Uint16()
  external int numberInputValueCaps;
  @Uint16()
  external int numberInputDataIndices;
  @Uint16()
  external int numberOutputButtonCaps;
  @Uint16()
  external int numberOutputValueCaps;
  @Uint16()
  external int numberOutputDataIndices;
  @Uint16()
  external int numberFeatureButtonCaps;
  @Uint16()
  external int numberFeatureValueCaps;
  @Uint16()
  external int numberFeatureDataIndices;
}

final class _SpDeviceInterfaceData extends Struct {
  @Uint32()
  external int cbSize;
  external _Guid interfaceClassGuid;
  @Uint32()
  external int flags;
  @IntPtr()
  external int reserved;
}

/// Native Windows HID transport using `dart:ffi` (`setupapi.dll`, `hid.dll`, `kernel32.dll`).
class WindowsFfiHidTransport implements K743Transport {
  WindowsFfiHidTransport({this.onUnexpectedDisconnect});

  final VoidCallback? onUnexpectedDisconnect;

  final _inputController = StreamController<Uint8List>.broadcast();
  @override
  final ValueNotifier<List<HidPacketLogEntry>> logs = ValueNotifier(const []);

  int _handle = _invalidHandleValue;
  int _productId = K743Constants.wiredProductId;
  String _deviceName = K743Constants.modelName;
  int _outputReportByteLength = K743Constants.wirelessReportLength;
  int _featureReportByteLength = K743Constants.featureReportLength;

  Isolate? _readIsolate;
  ReceivePort? _readPort;
  StreamSubscription<dynamic>? _readSub;

  @override
  bool get isConnected => _handle != _invalidHandleValue;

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
    if (!Platform.isWindows) {
      throw UnsupportedError('WindowsFfiHidTransport only runs on Windows.');
    }
    if (isConnected) return;

    final match = _findMatchingDevice();
    if (match == null) {
      throw StateError(
        'No Redragon K743 (VID 0x258A, PID 0x019D or 0x0150, UsagePage 0xFF02) HID interface found. '
        'Ensure the keyboard or 2.4GHz dongle is plugged in and close the official Redragon software.',
      );
    }

    final handle = _openHandle(match.path);
    if (handle == _invalidHandleValue) {
      throw StateError(
        'Failed to open HID device handle (${match.path}). Close any other keyboard utility and retry.',
      );
    }

    _handle = handle;
    _productId = match.productId;
    _deviceName = match.productName.isNotEmpty
        ? match.productName
        : K743Constants.modelName;
    _outputReportByteLength = match.outputLen;
    _featureReportByteLength = match.featureLen;

    await _startReadIsolate(match.path, match.inputLen);
    _log(
      HidPacketDirection.rx,
      HidPacketKind.info,
      0,
      'Connected (${isWireless24g ? "2.4GHz Wireless" : "Wired"}): $_deviceName '
      '(VID=0x258A, PID=0x${_productId.toRadixString(16).toUpperCase()})',
    );
  }

  Future<void> _startReadIsolate(String path, int inputLen) async {
    final port = ReceivePort();
    _readPort = port;
    _readSub = port.listen((msg) {
      if (msg is Uint8List) {
        if (msg.isNotEmpty) {
          final reportId = msg[0];
          if (reportId == K743Constants.wirelessReportId && msg.length >= 5) {
            _log(
              HidPacketDirection.rx,
              HidPacketKind.input,
              reportId,
              '2.4G IN cmd=0x${msg[1].toRadixString(16)} pkt=${msg[3]}',
              bytes: msg,
            );
          } else {
            _log(
              HidPacketDirection.rx,
              HidPacketKind.input,
              reportId,
              'IN report=0x${reportId.toRadixString(16)} (${msg.length}B)',
              bytes: msg,
            );
          }
          _inputController.add(msg);
        }
      } else if (msg == 'DISCONNECTED') {
        if (isConnected) {
          disconnect();
          onUnexpectedDisconnect?.call();
        }
      }
    });

    _readIsolate = await Isolate.spawn(
      _win32ReadLoop,
      _ReadIsolateArgs(port.sendPort, path, inputLen),
      debugName: 'K743Win32HidReader',
    );
  }

  @override
  Future<void> sendFeatureReport(int reportId, Uint8List fullReport520) async {
    if (!isConnected) {
      throw StateError('HID device not connected.');
    }
    final len = _featureReportByteLength > 0
        ? _featureReportByteLength
        : K743Constants.featureReportLength;
    final ptr = _alloc(len);
    try {
      final view = ptr.asTypedList(len);
      view.fillRange(0, len, 0);
      final copyLen = fullReport520.length.clamp(0, len);
      for (var i = 0; i < copyLen; i++) {
        view[i] = fullReport520[i];
      }
      view[0] = reportId & 0xFF;
      _log(
        HidPacketDirection.tx,
        HidPacketKind.feature,
        reportId,
        'TX cmd=0x${(copyLen > 1 ? view[1] : 0).toRadixString(16)} '
        'sub=${copyLen > 2 ? view[2] : 0} '
        'len=${copyLen > 7 ? (view[6] | (view[7] << 8)) : copyLen}',
        bytes: Uint8List.fromList(view.take(14).toList()),
      );
      final ok = _hidDSetFeature(_handle, ptr, len);
      if (ok == 0) {
        throw StateError('HidD_SetFeature failed.');
      }
    } finally {
      _free(ptr);
    }
  }

  @override
  Future<Uint8List> receiveFeatureReport(int reportId) async {
    if (!isConnected) {
      throw StateError('HID device not connected.');
    }
    final len = _featureReportByteLength > 0
        ? _featureReportByteLength
        : K743Constants.featureReportLength;
    final ptr = _alloc(len);
    try {
      final view = ptr.asTypedList(len);
      view.fillRange(0, len, 0);
      view[0] = reportId & 0xFF;
      final ok = _hidDGetFeature(_handle, ptr, len);
      if (ok == 0) {
        throw StateError('HidD_GetFeature failed.');
      }
      final full = Uint8List.fromList(view);
      _log(
        HidPacketDirection.rx,
        HidPacketKind.feature,
        reportId,
        'RX cmd=0x${full[1].toRadixString(16)} '
        'len=${full.length > 7 ? (full[6] | (full[7] << 8)) : full.length}',
        bytes: Uint8List.fromList(full.take(14).toList()),
      );
      return full;
    } finally {
      _free(ptr);
    }
  }

  @override
  Future<void> sendOutputReport(int reportId, Uint8List fullReport) async {
    if (!isConnected) {
      throw StateError('HID device not connected.');
    }
    final len = _outputReportByteLength > 0
        ? _outputReportByteLength
        : K743Constants.wirelessReportLength;
    final ptr = _alloc(len);
    final writtenPtr = _alloc(4).cast<Uint32>();
    try {
      final view = ptr.asTypedList(len);
      view.fillRange(0, len, 0);
      final copyLen = fullReport.length.clamp(0, len);
      for (var i = 0; i < copyLen; i++) {
        view[i] = fullReport[i];
      }
      view[0] = reportId & 0xFF;
      if (reportId == K743Constants.wirelessReportId && copyLen >= 5) {
        _log(
          HidPacketDirection.tx,
          HidPacketKind.output,
          reportId,
          '2.4G TX cmd=0x${view[1].toRadixString(16)} pkt=${view[3]}/${view[2]}',
          bytes: Uint8List.fromList(view.take(20).toList()),
        );
      } else {
        _log(
          HidPacketDirection.tx,
          HidPacketKind.output,
          reportId,
          'OUT report=0x${reportId.toRadixString(16)} ($copyLen B)',
          bytes: Uint8List.fromList(view.take(20).toList()),
        );
      }
      final ok = _writeFile(_handle, ptr, len, writtenPtr, nullptr);
      if (ok == 0) {
        throw StateError('WriteFile HID output report failed.');
      }
    } finally {
      _free(ptr);
      _free(writtenPtr.cast<Uint8>());
    }
  }

  @override
  Future<void> disconnect() async {
    await _readSub?.cancel();
    _readSub = null;
    _readPort?.close();
    _readPort = null;
    _readIsolate?.kill(priority: Isolate.immediate);
    _readIsolate = null;

    if (_handle != _invalidHandleValue) {
      _closeHandle(_handle);
      _handle = _invalidHandleValue;
    }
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

class _ReadIsolateArgs {
  const _ReadIsolateArgs(this.sendPort, this.devicePath, this.inputLen);
  final SendPort sendPort;
  final String devicePath;
  final int inputLen;
}

void _win32ReadLoop(_ReadIsolateArgs args) {
  final handle = _openHandle(args.devicePath);
  if (handle == _invalidHandleValue) {
    args.sendPort.send('DISCONNECTED');
    return;
  }
  final len = args.inputLen > 0 ? args.inputLen : 64;
  final buf = _alloc(len);
  final bytesReadPtr = _alloc(4).cast<Uint32>();
  try {
    while (true) {
      bytesReadPtr.value = 0;
      final ok = _readFile(handle, buf, len, bytesReadPtr, nullptr);
      if (ok == 0) {
        args.sendPort.send('DISCONNECTED');
        break;
      }
      final readCount = bytesReadPtr.value;
      if (readCount > 0) {
        args.sendPort.send(Uint8List.fromList(buf.asTypedList(readCount)));
      }
    }
  } finally {
    _free(buf);
    _free(bytesReadPtr.cast<Uint8>());
    _closeHandle(handle);
  }
}

class _WinHidDeviceMatch {
  const _WinHidDeviceMatch({
    required this.path,
    required this.productId,
    required this.productName,
    required this.inputLen,
    required this.outputLen,
    required this.featureLen,
    required this.score,
  });

  final String path;
  final int productId;
  final String productName;
  final int inputLen;
  final int outputLen;
  final int featureLen;
  final int score;
}

_WinHidDeviceMatch? _findMatchingDevice() {
  final guidPtr = _alloc(sizeOf<_Guid>()).cast<_Guid>();
  _hidDGetHidGuid(guidPtr);

  final devInfo = _setupDiGetClassDevsW(
    guidPtr,
    nullptr,
    nullptr,
    _digcfPresent | _digcfDeviceInterface,
  );
  if (devInfo == _invalidHandleValue) {
    _free(guidPtr.cast<Uint8>());
    return null;
  }

  final ifaceData =
      _alloc(sizeOf<_SpDeviceInterfaceData>()).cast<_SpDeviceInterfaceData>();
  final reqSizePtr = _alloc(4).cast<Uint32>();
  _WinHidDeviceMatch? best;

  try {
    for (var i = 0; i < 256; i++) {
      ifaceData.ref.cbSize = sizeOf<_SpDeviceInterfaceData>();
      final enumOk = _setupDiEnumDeviceInterfaces(
        devInfo,
        nullptr,
        guidPtr,
        i,
        ifaceData,
      );
      if (enumOk == 0) break;

      reqSizePtr.value = 0;
      _setupDiGetDeviceInterfaceDetailW(
        devInfo,
        ifaceData,
        nullptr,
        0,
        reqSizePtr,
        nullptr,
      );
      final detailSize = reqSizePtr.value;
      if (detailSize <= 4) continue;

      final detailBuf = _alloc(detailSize);
      try {
        // On 64-bit Windows SP_DEVICE_INTERFACE_DETAIL_DATA_W.cbSize == 8; on 32-bit == 6.
        detailBuf.cast<Uint32>().value = sizeOf<IntPtr>() == 8 ? 8 : 6;
        final detailOk = _setupDiGetDeviceInterfaceDetailW(
          devInfo,
          ifaceData,
          detailBuf,
          detailSize,
          reqSizePtr,
          nullptr,
        );
        if (detailOk == 0) continue;

        final path = _readUtf16(detailBuf + 4, (detailSize - 4) ~/ 2);
        final candidate = _inspectDevice(path);
        if (candidate != null) {
          if (best == null || candidate.score > best.score) {
            best = candidate;
          }
        }
      } finally {
        _free(detailBuf);
      }
    }
  } finally {
    _setupDiDestroyDeviceInfoList(devInfo);
    _free(reqSizePtr.cast<Uint8>());
    _free(ifaceData.cast<Uint8>());
    _free(guidPtr.cast<Uint8>());
  }

  return best;
}

_WinHidDeviceMatch? _inspectDevice(String path) {
  final handle = _openHandle(path);
  if (handle == _invalidHandleValue) return null;

  final attrs = _alloc(sizeOf<_HiddAttributes>()).cast<_HiddAttributes>();
  final preparsedPtr = _alloc(sizeOf<IntPtr>()).cast<Pointer<Void>>();
  final caps = _alloc(sizeOf<_HidpCaps>()).cast<_HidpCaps>();
  try {
    attrs.ref.size = sizeOf<_HiddAttributes>();
    if (_hidDGetAttributes(handle, attrs) == 0) return null;

    final vid = attrs.ref.vendorId;
    final pid = attrs.ref.productId;
    if (vid != K743Constants.vendorId) return null;
    if (pid != K743Constants.wiredProductId &&
        pid != K743Constants.wirelessProductId) {
      return null;
    }

    if (_hidDGetPreparsedData(handle, preparsedPtr) == 0) return null;
    try {
      if (_hidPGetCaps(preparsedPtr.value, caps) < 0) return null;
    } finally {
      _hidDFreePreparsedData(preparsedPtr.value);
    }

    final usagePage = caps.ref.usagePage;
    final usage = caps.ref.usage;
    if (usagePage != K743Constants.hidUsagePage) return null;

    final isWireless = pid == K743Constants.wirelessProductId;
    var score = isWireless ? 10 : 20; // Prefer Wired if both are attached
    if (usage == K743Constants.hidUsagePrimary) score += 5;
    if (isWireless &&
        caps.ref.outputReportByteLength == K743Constants.wirelessReportLength) {
      score += 4;
    }
    if (!isWireless &&
        caps.ref.featureReportByteLength == K743Constants.featureReportLength) {
      score += 4;
    }

    final prodBuf = _alloc(256);
    var prodName = '';
    try {
      if (_hidDGetProductString(handle, prodBuf.cast<Uint16>(), 256) != 0) {
        prodName = _readUtf16(prodBuf, 128).trim();
      }
    } finally {
      _free(prodBuf);
    }

    return _WinHidDeviceMatch(
      path: path,
      productId: pid,
      productName: prodName,
      inputLen: caps.ref.inputReportByteLength,
      outputLen: caps.ref.outputReportByteLength,
      featureLen: caps.ref.featureReportByteLength,
      score: score,
    );
  } finally {
    _free(caps.cast<Uint8>());
    _free(preparsedPtr.cast<Uint8>());
    _free(attrs.cast<Uint8>());
    _closeHandle(handle);
  }
}

int _openHandle(String path) {
  final pathPtr = _toUtf16(path);
  try {
    return _createFileW(
      pathPtr,
      _genericRead | _genericWrite,
      _fileShareRead | _fileShareWrite,
      nullptr,
      _openExisting,
      0,
      nullptr,
    );
  } finally {
    _free(pathPtr.cast<Uint8>());
  }
}

Pointer<Uint8> _alloc(int bytes) {
  final p = _localAlloc(0x40, bytes);
  if (p == nullptr) throw StateError('LocalAlloc($bytes) failed.');
  return p.cast<Uint8>();
}

void _free(Pointer<Uint8> ptr) {
  if (ptr != nullptr) _localFree(ptr.cast<Void>());
}

Pointer<Uint16> _toUtf16(String s) {
  final units = s.codeUnits;
  final ptr = _alloc((units.length + 1) * 2).cast<Uint16>();
  final view = ptr.asTypedList(units.length + 1);
  for (var i = 0; i < units.length; i++) {
    view[i] = units[i];
  }
  view[units.length] = 0;
  return ptr;
}

String _readUtf16(Pointer<Uint8> ptr, int maxCodeUnits) {
  final view = ptr.cast<Uint16>().asTypedList(maxCodeUnits);
  final units = <int>[];
  for (final u in view) {
    if (u == 0) break;
    units.add(u);
  }
  return String.fromCharCodes(units);
}

// Lazy-loaded Win32 FFI bindings (only resolved when called on Windows)
final DynamicLibrary _kernel32 = DynamicLibrary.open('kernel32.dll');
final DynamicLibrary _hidDll = DynamicLibrary.open('hid.dll');
final DynamicLibrary _setupApi = DynamicLibrary.open('setupapi.dll');

final _localAlloc = _kernel32.lookupFunction<
    Pointer<Void> Function(Uint32, IntPtr),
    Pointer<Void> Function(int, int)>('LocalAlloc');
final _localFree = _kernel32.lookupFunction<
    Pointer<Void> Function(Pointer<Void>),
    Pointer<Void> Function(Pointer<Void>)>('LocalFree');
final _createFileW = _kernel32.lookupFunction<
    IntPtr Function(Pointer<Uint16>, Uint32, Uint32, Pointer<Void>, Uint32,
        Uint32, Pointer<Void>),
    int Function(Pointer<Uint16>, int, int, Pointer<Void>, int, int,
        Pointer<Void>)>('CreateFileW');
final _closeHandle = _kernel32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
final _readFile = _kernel32.lookupFunction<
    Int32 Function(
        IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>),
    int Function(
        int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)>('ReadFile');
final _writeFile = _kernel32.lookupFunction<
    Int32 Function(
        IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>),
    int Function(
        int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)>('WriteFile');

final _hidDGetHidGuid = _hidDll.lookupFunction<
    Void Function(Pointer<_Guid>),
    void Function(Pointer<_Guid>)>('HidD_GetHidGuid');
final _hidDGetAttributes = _hidDll.lookupFunction<
    Uint8 Function(IntPtr, Pointer<_HiddAttributes>),
    int Function(int, Pointer<_HiddAttributes>)>('HidD_GetAttributes');
final _hidDGetPreparsedData = _hidDll.lookupFunction<
    Uint8 Function(IntPtr, Pointer<Pointer<Void>>),
    int Function(int, Pointer<Pointer<Void>>)>('HidD_GetPreparsedData');
final _hidDFreePreparsedData = _hidDll.lookupFunction<
    Uint8 Function(Pointer<Void>),
    int Function(Pointer<Void>)>('HidD_FreePreparsedData');
final _hidPGetCaps = _hidDll.lookupFunction<
    Int32 Function(Pointer<Void>, Pointer<_HidpCaps>),
    int Function(Pointer<Void>, Pointer<_HidpCaps>)>('HidP_GetCaps');
final _hidDSetFeature = _hidDll.lookupFunction<
    Uint8 Function(IntPtr, Pointer<Uint8>, Uint32),
    int Function(int, Pointer<Uint8>, int)>('HidD_SetFeature');
final _hidDGetFeature = _hidDll.lookupFunction<
    Uint8 Function(IntPtr, Pointer<Uint8>, Uint32),
    int Function(int, Pointer<Uint8>, int)>('HidD_GetFeature');
final _hidDGetProductString = _hidDll.lookupFunction<
    Uint8 Function(IntPtr, Pointer<Uint16>, Uint32),
    int Function(int, Pointer<Uint16>, int)>('HidD_GetProductString');

final _setupDiGetClassDevsW = _setupApi.lookupFunction<
    IntPtr Function(
        Pointer<_Guid>, Pointer<Uint16>, Pointer<Void>, Uint32),
    int Function(Pointer<_Guid>, Pointer<Uint16>, Pointer<Void>,
        int)>('SetupDiGetClassDevsW');
final _setupDiEnumDeviceInterfaces = _setupApi.lookupFunction<
    Int32 Function(IntPtr, Pointer<Void>, Pointer<_Guid>, Uint32,
        Pointer<_SpDeviceInterfaceData>),
    int Function(int, Pointer<Void>, Pointer<_Guid>, int,
        Pointer<_SpDeviceInterfaceData>)>('SetupDiEnumDeviceInterfaces');
final _setupDiGetDeviceInterfaceDetailW = _setupApi.lookupFunction<
    Int32 Function(IntPtr, Pointer<_SpDeviceInterfaceData>, Pointer<Uint8>,
        Uint32, Pointer<Uint32>, Pointer<Void>),
    int Function(int, Pointer<_SpDeviceInterfaceData>, Pointer<Uint8>, int,
        Pointer<Uint32>, Pointer<Void>)>('SetupDiGetDeviceInterfaceDetailW');
final _setupDiDestroyDeviceInfoList = _setupApi.lookupFunction<
    Int32 Function(IntPtr),
    int Function(int)>('SetupDiDestroyDeviceInfoList');
