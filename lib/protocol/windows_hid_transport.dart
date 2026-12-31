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
const int _fileFlagOverlapped = 0x40000000;
const int _invalidHandleValue = -1;
const int _errorIoPending = 997;
const int _statusPending = 0x00000103;
const int _waitObject0 = 0;
const int _infinite = 0xFFFFFFFF;
const int _maxDeviceDetailBytes = 65536;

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

final class _Overlapped extends Struct {
  @IntPtr()
  external int internal;
  @IntPtr()
  external int internalHigh;
  @Uint32()
  external int offset;
  @Uint32()
  external int offsetHigh;
  @IntPtr()
  external int hEvent;
}

/// Native Windows HID transport using `dart:ffi` (`setupapi.dll`, `hid.dll`, `kernel32.dll`).
class WindowsFfiHidTransport implements K743Transport {
  WindowsFfiHidTransport({this.onUnexpectedDisconnect});

  final VoidCallback? onUnexpectedDisconnect;

  final _inputController = StreamController<Uint8List>.broadcast();
  final HidPacketLogBuffer _logBuffer = HidPacketLogBuffer();
  @override
  final ValueNotifier<List<HidPacketLogEntry>> logs = ValueNotifier(const []);

  int _handle = _invalidHandleValue;
  int _cancelEventHandle = 0;
  int _productId = K743Constants.wiredProductId;
  String _deviceName = K743Constants.modelName;
  int _outputReportByteLength = K743Constants.wirelessReportLength;
  int _featureReportByteLength = K743Constants.featureReportLength;
  bool _disposed = false;

  Isolate? _readIsolate;
  ReceivePort? _readPort;
  StreamSubscription<dynamic>? _readSub;
  ReceivePort? _exitPort;
  StreamSubscription<dynamic>? _exitSub;
  Completer<void>? _readExitCompleter;

  @override
  bool get isConnected => !_disposed && _handle != _invalidHandleValue;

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
    if (_disposed) {
      throw StateError('HID transport has been disposed.');
    }
    if (isConnected) return;

    final match = _findMatchingDevice();
    if (match == null) {
      throw StateError(
        'No Redragon K743 (VID 0x258A, PID 0x019D or 0x0150, UsagePage 0xFF02) HID interface found. '
        'Ensure the keyboard or 2.4GHz dongle is plugged in and close any other keyboard utility.',
      );
    }

    final handle = _openHandle(match.path);
    if (handle == _invalidHandleValue) {
      throw StateError(
        'Failed to open K743 HID device handle '
        '(PID 0x${match.productId.toRadixString(16).toUpperCase()}). '
        'Close any other keyboard utility and retry.',
      );
    }

    _handle = handle;
    _productId = match.productId;
    _deviceName = match.productName.isNotEmpty
        ? match.productName
        : K743Constants.modelName;
    _outputReportByteLength = match.outputLen;
    _featureReportByteLength = match.featureLen;

    try {
      await _startReadIsolate(match.path, match.inputLen);
    } catch (_) {
      await disconnect();
      rethrow;
    }

    if (_disposed) {
      await disconnect();
      return;
    }

    _record(
      HidPacketDirection.rx,
      HidPacketKind.info,
      0,
      Uint8List(0),
      'Connected (${isWireless24g ? "2.4GHz Wireless" : "Wired"}): $_deviceName '
      '(VID=0x258A, PID=0x${_productId.toRadixString(16).toUpperCase()}, '
      'in=${match.inputLen}B out=${match.outputLen}B feat=${match.featureLen}B)',
    );
  }

  Future<void> _startReadIsolate(String path, int inputLen) async {
    final cancelEvent = _createEventW(nullptr, 1, 0, nullptr);
    if (cancelEvent == 0) {
      throw StateError('CreateEventW failed for HID reader cancellation.');
    }
    _cancelEventHandle = cancelEvent;

    final port = ReceivePort();
    _readPort = port;
    _readSub = port.listen((msg) {
      if (_disposed) return;
      if (msg is Uint8List) {
        if (msg.isNotEmpty) {
          final reportId = msg[0];
          if (reportId == K743Constants.wirelessReportId && msg.length >= 5) {
            _record(
              HidPacketDirection.rx,
              HidPacketKind.input,
              reportId,
              msg,
              '2.4G IN cmd=0x${msg[1].toRadixString(16).toUpperCase()} pkt=${msg[3]}',
            );
          } else if (reportId == K743Constants.reportId && msg.length >= 5) {
            _record(
              HidPacketDirection.rx,
              HidPacketKind.input,
              reportId,
              msg,
              'IN cmd=0x${msg[1].toRadixString(16).toUpperCase()} chk=${msg[4]}',
            );
          } else {
            _record(
              HidPacketDirection.rx,
              HidPacketKind.input,
              reportId,
              msg,
              'IN report=0x${reportId.toRadixString(16).toUpperCase()} (${msg.length}B)',
            );
          }
          if (!_inputController.isClosed) {
            _inputController.add(msg);
          }
        }
      } else if (msg is String && msg.startsWith('DISCONNECTED')) {
        if (isConnected) {
          final reason = msg.contains(':')
              ? msg.substring(msg.indexOf(':') + 1).trim()
              : '';
          _record(
            HidPacketDirection.rx,
            HidPacketKind.info,
            0,
            Uint8List(0),
            reason.isNotEmpty
                ? 'USB HID device disconnected ($reason)'
                : 'USB HID device disconnected',
          );
          unawaited(disconnect().catchError((Object _) {}));
          onUnexpectedDisconnect?.call();
        }
      }
    });

    final exitPort = ReceivePort();
    final exitCompleter = Completer<void>();
    _exitPort = exitPort;
    _readExitCompleter = exitCompleter;
    _exitSub = exitPort.listen((_) {
      if (!exitCompleter.isCompleted) {
        exitCompleter.complete();
      }
    });

    _readIsolate = await Isolate.spawn(
      _win32ReadLoop,
      _ReadIsolateArgs(port.sendPort, path, inputLen, cancelEvent),
      onExit: exitPort.sendPort,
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
    Pointer<Uint8> ptr = nullptr;
    try {
      ptr = _alloc(len);
      final view = ptr.asTypedList(len);
      view.fillRange(0, len, 0);
      final copyLen = fullReport520.length.clamp(0, len);
      for (var i = 0; i < copyLen; i++) {
        view[i] = fullReport520[i];
      }
      view[0] = reportId & 0xFF;
      final pktLen = copyLen > 7 ? (view[6] | (view[7] << 8)) : copyLen;
      final logEnd = (8 + pktLen).clamp(8, len);
      _record(
        HidPacketDirection.tx,
        HidPacketKind.feature,
        reportId,
        Uint8List.fromList(view.sublist(0, logEnd)),
        'TX cmd=0x${(copyLen > 1 ? view[1] : 0).toRadixString(16).toUpperCase()} '
        'sub=${copyLen > 2 ? view[2] : 0} '
        'len=$pktLen',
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
    Pointer<Uint8> ptr = nullptr;
    try {
      ptr = _alloc(len);
      final view = ptr.asTypedList(len);
      view.fillRange(0, len, 0);
      view[0] = reportId & 0xFF;
      final ok = _hidDGetFeature(_handle, ptr, len);
      if (ok == 0) {
        throw StateError('HidD_GetFeature failed.');
      }
      final full = Uint8List.fromList(view);
      final cmdByte = full.length >= 2 ? full[1] : 0;
      final pktLen = full.length > 7 ? (full[6] | (full[7] << 8)) : full.length;
      final logEnd = (8 + pktLen).clamp(0, full.length);
      _record(
        HidPacketDirection.rx,
        HidPacketKind.feature,
        reportId,
        full.sublist(0, logEnd),
        'RX cmd=0x${cmdByte.toRadixString(16).toUpperCase()} len=$pktLen',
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
    Pointer<Uint8> ptr = nullptr;
    Pointer<Uint32> writtenPtr = nullptr;
    try {
      ptr = _alloc(len);
      writtenPtr = _alloc(4).cast<Uint32>();
      final view = ptr.asTypedList(len);
      view.fillRange(0, len, 0);
      final copyLen = fullReport.length.clamp(0, len);
      for (var i = 0; i < copyLen; i++) {
        view[i] = fullReport[i];
      }
      view[0] = reportId & 0xFF;
      if (reportId == K743Constants.wirelessReportId && copyLen >= 5) {
        _record(
          HidPacketDirection.tx,
          HidPacketKind.output,
          reportId,
          Uint8List.fromList(view.sublist(0, len.clamp(0, 20))),
          '2.4G TX cmd=0x${view[1].toRadixString(16).toUpperCase()} pkt=${view[3]}/${view[2]}',
        );
      } else {
        _record(
          HidPacketDirection.tx,
          HidPacketKind.output,
          reportId,
          Uint8List.fromList(view.sublist(0, len.clamp(0, 20))),
          'OUT report=0x${reportId.toRadixString(16).toUpperCase()} ($copyLen B)',
        );
      }
      final ok = _writeFile(_handle, ptr, len, writtenPtr, nullptr);
      if (ok == 0) {
        throw StateError('WriteFile HID output report failed.');
      }
    } finally {
      _free(writtenPtr.cast<Uint8>());
      _free(ptr);
    }
  }

  @override
  Future<void> disconnect() async {
    final isolate = _readIsolate;
    final cancelEvent = _cancelEventHandle;
    final exitCompleter = _readExitCompleter;
    final readPort = _readPort;
    final exitPort = _exitPort;
    final handle = _handle;

    _readIsolate = null;
    _cancelEventHandle = 0;
    _readExitCompleter = null;
    _readPort = null;
    _exitPort = null;
    _handle = _invalidHandleValue;

    if (cancelEvent != 0) {
      _setEvent(cancelEvent);
    }

    if (exitCompleter != null && isolate != null) {
      await exitCompleter.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          isolate.kill(priority: Isolate.immediate);
        },
      );
    } else if (isolate != null) {
      isolate.kill(priority: Isolate.immediate);
    }

    await _readSub?.cancel();
    _readSub = null;
    readPort?.close();
    await _exitSub?.cancel();
    _exitSub = null;
    exitPort?.close();

    if (cancelEvent != 0) {
      _closeHandle(cancelEvent);
    }
    if (handle != _invalidHandleValue) {
      _closeHandle(handle);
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

class _ReadIsolateArgs {
  const _ReadIsolateArgs(
    this.sendPort,
    this.devicePath,
    this.inputLen,
    this.cancelEventHandle,
  );
  final SendPort sendPort;
  final String devicePath;
  final int inputLen;
  final int cancelEventHandle;
}

void _win32ReadLoop(_ReadIsolateArgs args) {
  var handle = _invalidHandleValue;
  var readEvent = 0;
  Pointer<Uint8> buf = nullptr;
  Pointer<Uint32> bytesReadPtr = nullptr;
  Pointer<_Overlapped> overlappedPtr = nullptr;
  Pointer<IntPtr> waitHandlesPtr = nullptr;

  try {
    handle = _openHandle(args.devicePath, overlapped: true);
    if (handle == _invalidHandleValue) {
      final err = _getLastError();
      if (_waitForSingleObject(args.cancelEventHandle, 0) != _waitObject0) {
        args.sendPort.send('DISCONNECTED:reader openHandle failed (err=$err)');
      }
      return;
    }

    readEvent = _createEventW(nullptr, 1, 0, nullptr);
    if (readEvent == 0) {
      final err = _getLastError();
      if (_waitForSingleObject(args.cancelEventHandle, 0) != _waitObject0) {
        args.sendPort.send('DISCONNECTED:CreateEventW failed (err=$err)');
      }
      return;
    }

    final len = args.inputLen > 0 ? args.inputLen : 64;
    buf = _alloc(len);
    bytesReadPtr = _alloc(4).cast<Uint32>();
    overlappedPtr = _alloc(sizeOf<_Overlapped>()).cast<_Overlapped>();
    waitHandlesPtr = _alloc(sizeOf<IntPtr>() * 2).cast<IntPtr>();
    waitHandlesPtr[0] = readEvent;
    waitHandlesPtr[1] = args.cancelEventHandle;

    while (true) {
      if (_waitForSingleObject(args.cancelEventHandle, 0) == _waitObject0) {
        break;
      }

      _resetEvent(readEvent);
      overlappedPtr.ref.internal = 0;
      overlappedPtr.ref.internalHigh = 0;
      overlappedPtr.ref.offset = 0;
      overlappedPtr.ref.offsetHigh = 0;
      overlappedPtr.ref.hEvent = readEvent;
      bytesReadPtr.value = 0;

      final ok = _readFile(
        handle,
        buf,
        len,
        nullptr,
        overlappedPtr.cast<Void>(),
      );
      if (ok != 0) {
        final gorOk = _getOverlappedResult(
          handle,
          overlappedPtr.cast<Void>(),
          bytesReadPtr,
          0,
        );
        if (gorOk == 0) {
          bytesReadPtr.value = overlappedPtr.ref.internalHigh.clamp(0, len);
        }
      } else {
        final err = _getLastError();
        final internalStatus = overlappedPtr.ref.internal & 0xFFFFFFFF;
        final eventSignaled =
            _waitForSingleObject(readEvent, 0) == _waitObject0;
        final isPending =
            err == _errorIoPending ||
            internalStatus == _statusPending ||
            eventSignaled;
        if (isPending) {
          final waitRes = _waitForMultipleObjects(
            2,
            waitHandlesPtr,
            0,
            _infinite,
          );
          if (waitRes == _waitObject0) {
            final gorOk = _getOverlappedResult(
              handle,
              overlappedPtr.cast<Void>(),
              bytesReadPtr,
              1,
            );
            if (gorOk == 0) {
              final gorErr = _getLastError();
              if (_waitForSingleObject(args.cancelEventHandle, 0) !=
                  _waitObject0) {
                args.sendPort.send(
                  'DISCONNECTED:GetOverlappedResult failed (err=$gorErr)',
                );
              }
              break;
            }
          } else if (waitRes == _waitObject0 + 1) {
            // Cancel requested: cancel pending I/O and wait for kernel completion
            // before freeing OVERLAPPED and read buffer.
            _cancelIoEx(handle, overlappedPtr.cast<Void>());
            _getOverlappedResult(
              handle,
              overlappedPtr.cast<Void>(),
              bytesReadPtr,
              1,
            );
            break;
          } else {
            final waitErr = _getLastError();
            _cancelIoEx(handle, overlappedPtr.cast<Void>());
            _getOverlappedResult(
              handle,
              overlappedPtr.cast<Void>(),
              bytesReadPtr,
              1,
            );
            if (_waitForSingleObject(args.cancelEventHandle, 0) !=
                _waitObject0) {
              args.sendPort.send(
                'DISCONNECTED:WaitForMultipleObjects failed (res=$waitRes, err=$waitErr)',
              );
            }
            break;
          }
        } else {
          if (_waitForSingleObject(args.cancelEventHandle, 0) != _waitObject0) {
            args.sendPort.send(
              'DISCONNECTED:ReadFile failed (err=$err, status=0x${internalStatus.toRadixString(16)}, inLen=$len)',
            );
          }
          break;
        }
      }

      final readCount = bytesReadPtr.value.clamp(0, len);
      if (readCount > 0) {
        args.sendPort.send(Uint8List.fromList(buf.asTypedList(readCount)));
      }
    }
  } finally {
    _free(waitHandlesPtr.cast<Uint8>());
    _free(overlappedPtr.cast<Uint8>());
    _free(bytesReadPtr.cast<Uint8>());
    _free(buf);
    if (readEvent != 0) {
      _closeHandle(readEvent);
    }
    if (handle != _invalidHandleValue) {
      _closeHandle(handle);
    }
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
  Pointer<_Guid> guidPtr = nullptr;
  Pointer<_SpDeviceInterfaceData> ifaceData = nullptr;
  Pointer<Uint32> reqSizePtr = nullptr;
  var devInfo = _invalidHandleValue;
  _WinHidDeviceMatch? best;

  try {
    guidPtr = _alloc(sizeOf<_Guid>()).cast<_Guid>();
    _hidDGetHidGuid(guidPtr);

    devInfo = _setupDiGetClassDevsW(
      guidPtr,
      nullptr,
      nullptr,
      _digcfPresent | _digcfDeviceInterface,
    );
    if (devInfo == _invalidHandleValue) {
      return null;
    }

    ifaceData = _alloc(sizeOf<_SpDeviceInterfaceData>())
        .cast<_SpDeviceInterfaceData>();
    reqSizePtr = _alloc(4).cast<Uint32>();

    // On 64-bit Windows SP_DEVICE_INTERFACE_DETAIL_DATA_W.cbSize == 8; on 32-bit == 6.
    final expectedCbSize = sizeOf<IntPtr>() == 8 ? 8 : 6;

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
      if (detailSize < expectedCbSize || detailSize > _maxDeviceDetailBytes) {
        continue;
      }

      Pointer<Uint8> detailBuf = nullptr;
      try {
        detailBuf = _alloc(detailSize);
        detailBuf.cast<Uint32>().value = expectedCbSize;
        final detailOk = _setupDiGetDeviceInterfaceDetailW(
          devInfo,
          ifaceData,
          detailBuf,
          detailSize,
          reqSizePtr,
          nullptr,
        );
        if (detailOk == 0) continue;

        final pathBytes = detailSize - 4;
        if (pathBytes < 2) continue;
        final path = _readUtf16(detailBuf + 4, pathBytes ~/ 2);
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
    if (devInfo != _invalidHandleValue) {
      _setupDiDestroyDeviceInfoList(devInfo);
    }
    _free(reqSizePtr.cast<Uint8>());
    _free(ifaceData.cast<Uint8>());
    _free(guidPtr.cast<Uint8>());
  }

  return best;
}

_WinHidDeviceMatch? _inspectDevice(String path) {
  final handle = _openHandle(path);
  if (handle == _invalidHandleValue) return null;

  Pointer<_HiddAttributes> attrs = nullptr;
  Pointer<Pointer<Void>> preparsedPtr = nullptr;
  Pointer<_HidpCaps> caps = nullptr;
  try {
    attrs = _alloc(sizeOf<_HiddAttributes>()).cast<_HiddAttributes>();
    preparsedPtr = _alloc(sizeOf<IntPtr>()).cast<Pointer<Void>>();
    caps = _alloc(sizeOf<_HidpCaps>()).cast<_HidpCaps>();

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
    if (caps.ref.inputReportByteLength > 0) score += 6;
    if (isWireless &&
        caps.ref.inputReportByteLength == K743Constants.wirelessReportLength) {
      score += 4;
    }
    if (!isWireless &&
        caps.ref.inputReportByteLength == K743Constants.inputReportLength) {
      score += 4;
    }
    if (isWireless &&
        caps.ref.outputReportByteLength == K743Constants.wirelessReportLength) {
      score += 4;
    }
    if (!isWireless &&
        caps.ref.featureReportByteLength == K743Constants.featureReportLength) {
      score += 4;
    }

    Pointer<Uint8> prodBuf = nullptr;
    var prodName = '';
    try {
      prodBuf = _alloc(256);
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

int _openHandle(String path, {bool overlapped = false}) {
  final pathPtr = _toUtf16(path);
  try {
    return _createFileW(
      pathPtr,
      _genericRead | _genericWrite,
      _fileShareRead | _fileShareWrite,
      nullptr,
      _openExisting,
      overlapped ? _fileFlagOverlapped : 0,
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

String _system32DllPath(String dllName) {
  final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
  final cleanRoot = sysRoot.endsWith(r'\') || sysRoot.endsWith('/')
      ? sysRoot.substring(0, sysRoot.length - 1)
      : sysRoot;
  return '$cleanRoot\\System32\\$dllName';
}

// Lazy-loaded Win32 FFI bindings loaded from %SystemRoot%\System32 (only resolved on Windows).
final DynamicLibrary _kernel32 = DynamicLibrary.open(
  _system32DllPath('kernel32.dll'),
);
final DynamicLibrary _hidDll = DynamicLibrary.open(_system32DllPath('hid.dll'));
final DynamicLibrary _setupApi = DynamicLibrary.open(
  _system32DllPath('setupapi.dll'),
);

final _localAlloc = _kernel32
    .lookupFunction<
      Pointer<Void> Function(Uint32, IntPtr),
      Pointer<Void> Function(int, int)
    >('LocalAlloc');
final _localFree = _kernel32
    .lookupFunction<
      Pointer<Void> Function(Pointer<Void>),
      Pointer<Void> Function(Pointer<Void>)
    >('LocalFree');
final _createFileW = _kernel32
    .lookupFunction<
      IntPtr Function(
        Pointer<Uint16>,
        Uint32,
        Uint32,
        Pointer<Void>,
        Uint32,
        Uint32,
        Pointer<Void>,
      ),
      int Function(
        Pointer<Uint16>,
        int,
        int,
        Pointer<Void>,
        int,
        int,
        Pointer<Void>,
      )
    >('CreateFileW');
final _closeHandle = _kernel32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
final _readFile = _kernel32
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Uint8>,
        Uint32,
        Pointer<Uint32>,
        Pointer<Void>,
      ),
      int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
    >('ReadFile');
final _writeFile = _kernel32
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Uint8>,
        Uint32,
        Pointer<Uint32>,
        Pointer<Void>,
      ),
      int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
    >('WriteFile');
final _createEventW = _kernel32
    .lookupFunction<
      IntPtr Function(Pointer<Void>, Int32, Int32, Pointer<Uint16>),
      int Function(Pointer<Void>, int, int, Pointer<Uint16>)
    >('CreateEventW');
final _setEvent = _kernel32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('SetEvent');
final _resetEvent = _kernel32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('ResetEvent');
final _waitForSingleObject = _kernel32
    .lookupFunction<Uint32 Function(IntPtr, Uint32), int Function(int, int)>(
      'WaitForSingleObject',
    );
final _waitForMultipleObjects = _kernel32
    .lookupFunction<
      Uint32 Function(Uint32, Pointer<IntPtr>, Int32, Uint32),
      int Function(int, Pointer<IntPtr>, int, int)
    >('WaitForMultipleObjects');
final _getOverlappedResult = _kernel32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Void>, Pointer<Uint32>, Int32),
      int Function(int, Pointer<Void>, Pointer<Uint32>, int)
    >('GetOverlappedResult');
final _cancelIoEx = _kernel32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Void>),
      int Function(int, Pointer<Void>)
    >('CancelIoEx');
final _getLastError = _kernel32
    .lookupFunction<Uint32 Function(), int Function()>(
      'GetLastError',
      isLeaf: true,
    );

final _hidDGetHidGuid = _hidDll
    .lookupFunction<
      Void Function(Pointer<_Guid>),
      void Function(Pointer<_Guid>)
    >('HidD_GetHidGuid');
final _hidDGetAttributes = _hidDll
    .lookupFunction<
      Uint8 Function(IntPtr, Pointer<_HiddAttributes>),
      int Function(int, Pointer<_HiddAttributes>)
    >('HidD_GetAttributes');
final _hidDGetPreparsedData = _hidDll
    .lookupFunction<
      Uint8 Function(IntPtr, Pointer<Pointer<Void>>),
      int Function(int, Pointer<Pointer<Void>>)
    >('HidD_GetPreparsedData');
final _hidDFreePreparsedData = _hidDll
    .lookupFunction<Uint8 Function(Pointer<Void>), int Function(Pointer<Void>)>(
      'HidD_FreePreparsedData',
    );
final _hidPGetCaps = _hidDll
    .lookupFunction<
      Int32 Function(Pointer<Void>, Pointer<_HidpCaps>),
      int Function(Pointer<Void>, Pointer<_HidpCaps>)
    >('HidP_GetCaps');
final _hidDSetFeature = _hidDll
    .lookupFunction<
      Uint8 Function(IntPtr, Pointer<Uint8>, Uint32),
      int Function(int, Pointer<Uint8>, int)
    >('HidD_SetFeature');
final _hidDGetFeature = _hidDll
    .lookupFunction<
      Uint8 Function(IntPtr, Pointer<Uint8>, Uint32),
      int Function(int, Pointer<Uint8>, int)
    >('HidD_GetFeature');
final _hidDGetProductString = _hidDll
    .lookupFunction<
      Uint8 Function(IntPtr, Pointer<Uint16>, Uint32),
      int Function(int, Pointer<Uint16>, int)
    >('HidD_GetProductString');

final _setupDiGetClassDevsW = _setupApi
    .lookupFunction<
      IntPtr Function(Pointer<_Guid>, Pointer<Uint16>, Pointer<Void>, Uint32),
      int Function(Pointer<_Guid>, Pointer<Uint16>, Pointer<Void>, int)
    >('SetupDiGetClassDevsW');
final _setupDiEnumDeviceInterfaces = _setupApi
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Void>,
        Pointer<_Guid>,
        Uint32,
        Pointer<_SpDeviceInterfaceData>,
      ),
      int Function(
        int,
        Pointer<Void>,
        Pointer<_Guid>,
        int,
        Pointer<_SpDeviceInterfaceData>,
      )
    >('SetupDiEnumDeviceInterfaces');
final _setupDiGetDeviceInterfaceDetailW = _setupApi
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<_SpDeviceInterfaceData>,
        Pointer<Uint8>,
        Uint32,
        Pointer<Uint32>,
        Pointer<Void>,
      ),
      int Function(
        int,
        Pointer<_SpDeviceInterfaceData>,
        Pointer<Uint8>,
        int,
        Pointer<Uint32>,
        Pointer<Void>,
      )
    >('SetupDiGetDeviceInterfaceDetailW');
final _setupDiDestroyDeviceInfoList = _setupApi
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
      'SetupDiDestroyDeviceInfoList',
    );
