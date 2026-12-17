import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';

const int _maxImageFileBytes = 25 * 1024 * 1024;

class PickedImageFile {
  const PickedImageFile({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;
}

Future<PickedImageFile?> pickImageFile() async {
  if (Platform.isMacOS) {
    return _pickImageFileMacOs();
  }
  if (Platform.isWindows) {
    return _pickImageFileWindows();
  }
  return null;
}

Future<PickedImageFile?> _pickImageFileMacOs() async {
  const channel = MethodChannel('io.github.wizofoz244.k743studio/hid');
  final res = await channel.invokeMapMethod<String, dynamic>('pickImageFile');
  if (res == null) return null;
  final name = (res['name'] as String?) ?? 'image';
  final bytes = res['bytes'] as Uint8List?;
  if (bytes == null) return null;
  if (bytes.length > _maxImageFileBytes) {
    throw StateError('Image exceeds the 25 MB maximum size limit.');
  }
  return PickedImageFile(name: name, bytes: bytes);
}

// Win32 OPENFILENAMEW flags
const int _ofnHideReadOnly = 0x00000004;
const int _ofnNoChangeDir = 0x00000008;
const int _ofnPathMustExist = 0x00000800;
const int _ofnFileMustExist = 0x00001000;
const int _ofnExplorer = 0x00080000;

final class _OpenFileNameW extends Struct {
  @Uint32()
  external int lStructSize;
  @IntPtr()
  external int hwndOwner;
  @IntPtr()
  external int hInstance;
  external Pointer<Uint16> lpstrFilter;
  external Pointer<Uint16> lpstrCustomFilter;
  @Uint32()
  external int nMaxCustFilter;
  @Uint32()
  external int nFilterIndex;
  external Pointer<Uint16> lpstrFile;
  @Uint32()
  external int nMaxFile;
  external Pointer<Uint16> lpstrFileTitle;
  @Uint32()
  external int nMaxFileTitle;
  external Pointer<Uint16> lpstrInitialDir;
  external Pointer<Uint16> lpstrTitle;
  @Uint32()
  external int flags;
  @Uint16()
  external int nFileOffset;
  @Uint16()
  external int nFileExtension;
  external Pointer<Uint16> lpstrDefExt;
  @IntPtr()
  external int lCustData;
  external Pointer<Void> lpfnHook;
  external Pointer<Uint16> lpTemplateName;
  external Pointer<Void> pvReserved;
  @Uint32()
  external int dwReserved;
  @Uint32()
  external int flagsEx;
}

Future<PickedImageFile?> _pickImageFileWindows() async {
  const maxFileChars = 4096;
  const filterSpec =
      'Images (*.png;*.jpg;*.jpeg;*.webp;*.gif;*.bmp)\u0000'
      '*.png;*.jpg;*.jpeg;*.webp;*.gif;*.bmp\u0000'
      'All Files (*.*)\u0000*.*\u0000\u0000';
  const dialogTitle = 'Select Image or Animated GIF';

  Pointer<_OpenFileNameW> ofnPtr = nullptr;
  Pointer<Uint16> fileBuf = nullptr;
  Pointer<Uint16> filterBuf = nullptr;
  Pointer<Uint16> titleBuf = nullptr;

  String? selectedPath;
  try {
    ofnPtr = _allocZeroed(sizeOf<_OpenFileNameW>()).cast<_OpenFileNameW>();
    fileBuf = _allocZeroed(maxFileChars * 2).cast<Uint16>();
    filterBuf = _toUtf16Raw(filterSpec);
    titleBuf = _toUtf16NullTerminated(dialogTitle);

    ofnPtr.ref.lStructSize = sizeOf<_OpenFileNameW>();
    ofnPtr.ref.hwndOwner = 0;
    ofnPtr.ref.hInstance = 0;
    ofnPtr.ref.lpstrFilter = filterBuf;
    ofnPtr.ref.lpstrCustomFilter = nullptr;
    ofnPtr.ref.nMaxCustFilter = 0;
    ofnPtr.ref.nFilterIndex = 1;
    ofnPtr.ref.lpstrFile = fileBuf;
    ofnPtr.ref.nMaxFile = maxFileChars;
    ofnPtr.ref.lpstrFileTitle = nullptr;
    ofnPtr.ref.nMaxFileTitle = 0;
    ofnPtr.ref.lpstrInitialDir = nullptr;
    ofnPtr.ref.lpstrTitle = titleBuf;
    ofnPtr.ref.flags =
        _ofnExplorer |
        _ofnFileMustExist |
        _ofnPathMustExist |
        _ofnNoChangeDir |
        _ofnHideReadOnly;
    ofnPtr.ref.lpstrDefExt = nullptr;
    ofnPtr.ref.lpfnHook = nullptr;
    ofnPtr.ref.lpTemplateName = nullptr;
    ofnPtr.ref.pvReserved = nullptr;

    final ok = _getOpenFileNameW(ofnPtr);
    if (ok != 0) {
      selectedPath = _readUtf16(fileBuf, maxFileChars);
    }
  } finally {
    _freeMem(titleBuf.cast<Uint8>());
    _freeMem(filterBuf.cast<Uint8>());
    _freeMem(fileBuf.cast<Uint8>());
    _freeMem(ofnPtr.cast<Uint8>());
  }

  if (selectedPath == null || selectedPath.isEmpty) {
    return null;
  }

  final file = File(selectedPath);
  final fileLen = await file.length();
  if (fileLen > _maxImageFileBytes) {
    throw StateError('Image exceeds the 25 MB maximum size limit.');
  }
  final bytes = await file.readAsBytes();
  if (bytes.length > _maxImageFileBytes) {
    throw StateError('Image exceeds the 25 MB maximum size limit.');
  }
  final parts = selectedPath.split(RegExp(r'[/\\]'));
  final name = parts.isNotEmpty && parts.last.isNotEmpty ? parts.last : 'image';
  return PickedImageFile(name: name, bytes: bytes);
}

String _system32DllPath(String dllName) {
  final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
  final cleanRoot = sysRoot.endsWith(r'\') || sysRoot.endsWith('/')
      ? sysRoot.substring(0, sysRoot.length - 1)
      : sysRoot;
  return '$cleanRoot\\System32\\$dllName';
}

Pointer<Uint8> _allocZeroed(int bytes) {
  final p = _localAlloc(0x40, bytes); // LPTR (LMEM_FIXED | LMEM_ZEROINIT)
  if (p == nullptr) throw StateError('LocalAlloc($bytes) failed.');
  return p.cast<Uint8>();
}

void _freeMem(Pointer<Uint8> ptr) {
  if (ptr != nullptr) {
    _localFree(ptr.cast<Void>());
  }
}

Pointer<Uint16> _toUtf16NullTerminated(String s) {
  final units = s.codeUnits;
  final ptr = _allocZeroed((units.length + 1) * 2).cast<Uint16>();
  final view = ptr.asTypedList(units.length + 1);
  for (var i = 0; i < units.length; i++) {
    view[i] = units[i];
  }
  view[units.length] = 0;
  return ptr;
}

Pointer<Uint16> _toUtf16Raw(String s) {
  final units = s.codeUnits;
  final ptr = _allocZeroed(units.length * 2).cast<Uint16>();
  final view = ptr.asTypedList(units.length);
  for (var i = 0; i < units.length; i++) {
    view[i] = units[i];
  }
  return ptr;
}

String _readUtf16(Pointer<Uint16> ptr, int maxCodeUnits) {
  final view = ptr.asTypedList(maxCodeUnits);
  final units = <int>[];
  for (final u in view) {
    if (u == 0) break;
    units.add(u);
  }
  return String.fromCharCodes(units);
}

// Lazy-loaded Win32 FFI bindings (top-level finals are evaluated lazily on Windows).
final DynamicLibrary _kernel32 = DynamicLibrary.open(
  _system32DllPath('kernel32.dll'),
);
final DynamicLibrary _comdlg32 = DynamicLibrary.open(
  _system32DllPath('comdlg32.dll'),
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
final _getOpenFileNameW = _comdlg32
    .lookupFunction<
      Int32 Function(Pointer<_OpenFileNameW>),
      int Function(Pointer<_OpenFileNameW>)
    >('GetOpenFileNameW');
