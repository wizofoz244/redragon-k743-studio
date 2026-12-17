import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../platform/image_file_picker.dart';
import '../protocol/hid_packet_log.dart';
import '../protocol/k743_constants.dart';
import '../protocol/k743_layout.dart';
import '../protocol/k743_protocol.dart';
import '../protocol/k743_transport.dart';
import '../protocol/led_effect_simulator.dart';
import '../protocol/rgb565_encoder.dart';
import '../protocol/web_hid_factory.dart';

class StudioController extends ChangeNotifier {
  StudioController({K743Transport? initialTransport}) {
    if (initialTransport != null) {
      _transport = initialTransport;
      _protocol = K743Protocol(_transport!);
      _attachLogs();
    }
    loadPresetAnimation('crimson_pulse');
  }

  static const int minFrameDelayMs = 30;
  static const int maxFrameDelayMs = 1000;

  K743Transport? _transport;
  K743Protocol? _protocol;

  bool _disposed = false;
  bool _busy = false;
  String? _statusMessage;
  String? _errorMessage;
  bool? _passwordVerified;
  DateTime? _lastClockSync;

  // LED & Device Config
  K743LedState? _ledState;
  final Map<int, int> _perKeyColors = {
    for (final k in K743Layout.keys) k.matrixIndex: 0x00B0FF,
  };
  int _selectedPaintColor = 0xE53935;
  double _rGain = 1.0;
  double _gGain = 1.0;
  double _bGain = 1.0;
  final List<int> _paletteColors = [
    0xFF0000,
    0xFF8000,
    0xFFFF00,
    0x00FF00,
    0x00FFFF,
    0x0080FF,
    0xFFFFFF,
  ];

  String _customPatternId = LedEffectSimulator.customKeyframesId;
  double _customPatternFps = 1.5;
  bool _streamingCustomPattern = false;
  int _streamEpoch = 0;
  final List<Map<int, int>> _customKeyframes = [
    {
      for (final k in K743Layout.keys)
        if (!k.isWheel) k.matrixIndex: 0xE53935,
    },
    {
      for (final k in K743Layout.keys)
        if (!k.isWheel) k.matrixIndex: 0x2979FF,
    },
  ];
  int _selectedKeyframeIndex = 0;
  bool _interpolateKeyframes = true;

  // Matrix layers (4 x 512B) + RMW tracking
  final List<Uint8List> _matrixLayers = List.generate(
    K743Constants.layerCount,
    (i) {
      final buf = Uint8List(K743Constants.matrixLayerLength);
      if (i == 0) {
        for (final k in K743Layout.keys) {
          final val = k.label == 'FN'
              ? K743Protocol.encodeFnKey(0)
              : k.isWheel
              ? K743Protocol.encodeMediaKey(0x00E2)
              : K743Protocol.encodeStandardKey(hidUsage: k.defaultHidUsage);
          K743Protocol.writeMatrixEntry(buf, k.matrixIndex, val);
        }
      }
      buf[510] = K743Constants.magicByte0;
      buf[511] = K743Constants.magicByte1;
      return buf;
    },
  );
  final Set<int> _loadedMatrixLayers = <int>{};
  final Map<int, Map<int, int>> _pendingMatrixEdits = <int, Map<int, int>>{};
  int _activeLayer = 0;
  int _selectedKeyNum = 1;

  // TFT Screen Studio state
  Uint8List? _sourceImageBytes;
  String _sourceImageName = 'Built-in: Crimson Pulse';
  List<EncodedTftFrame> _encodedFrames = [];
  BoxFit _fitMode = BoxFit.cover;
  double _zoom = 1.0;
  Color _bgColor = Colors.black;
  int _frameDelayMs = 80;
  int _frameStart = 0;
  int _frameEnd = 0;
  bool _uploadingScreen = false;
  int _uploadSentChunks = 0;
  int _uploadTotalChunks = 0;
  int _uploadCurrentFrame = 0;
  CancelToken? _uploadCancelToken;

  VoidCallback? _logsListener;
  List<HidPacketLogEntry> _packetLogs = const [];

  bool get isConnected => _transport?.isConnected ?? false;
  bool get isSimulator => _transport?.isSimulator ?? false;
  bool get isWireless24g => _transport?.isWireless24g ?? false;
  bool get supportsTftUpload => !isWireless24g;
  bool get webHidSupported => isWebHidSupported;
  String get deviceName => _transport?.deviceName ?? 'No Keyboard Connected';
  bool get busy => _busy;
  bool get isIoBusy => _busy || _uploadingScreen || _streamingCustomPattern;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  bool? get passwordVerified => _passwordVerified;
  DateTime? get lastClockSync => _lastClockSync;
  List<HidPacketLogEntry> get packetLogs => _packetLogs;

  bool isMatrixLayerLoaded(int layer) => _loadedMatrixLayers.contains(layer);

  K743LedState get ledState =>
      _ledState ??
      K743LedState(
        rawBuffer: Uint8List(K743Constants.ledConfigLength)
          ..[0x7E] = K743Constants.magicByte0
          ..[0x7F] = K743Constants.magicByte1,
        hwMode: 5,
        colorSlot: 7,
        brightnessLevel: 3,
        speedLevel: 2,
        debounceLevel: 2,
        tapDelay: 10,
        sleepMinutes: 10,
      );

  Map<int, int> get perKeyColors => Map.unmodifiable(_perKeyColors);
  int get selectedPaintColor => _selectedPaintColor;
  double get rGain => _rGain;
  double get gGain => _gGain;
  double get bGain => _bGain;
  List<int> get paletteColors => List.unmodifiable(_paletteColors);
  String get customPatternId => _customPatternId;
  double get customPatternFps => _customPatternFps;
  double get maxCustomPatternFps => isWireless24g ? 2.0 : 20.0;
  bool get streamingCustomPattern => _streamingCustomPattern;
  List<Map<int, int>> get customKeyframes =>
      List.unmodifiable(_customKeyframes);
  int get selectedKeyframeIndex => _selectedKeyframeIndex;
  bool get interpolateKeyframes => _interpolateKeyframes;
  int get activeLayer => _activeLayer;
  int get selectedKeyNum => _selectedKeyNum;
  Uint8List get activeLayerBuffer => _matrixLayers[_activeLayer];

  String get sourceImageName => _sourceImageName;
  List<EncodedTftFrame> get encodedFrames => _encodedFrames;
  List<EncodedTftFrame> get trimmedFrames {
    if (_encodedFrames.isEmpty) return const [];
    final s = _frameStart.clamp(0, _encodedFrames.length - 1);
    final e = _frameEnd.clamp(s, _encodedFrames.length - 1);
    return _encodedFrames.sublist(s, e + 1);
  }

  BoxFit get fitMode => _fitMode;
  double get zoom => _zoom;
  Color get bgColor => _bgColor;
  int get frameDelayMs => _frameDelayMs;
  int get frameStart => _frameStart;
  int get frameEnd => _frameEnd;
  bool get uploadingScreen => _uploadingScreen;
  int get uploadSentChunks => _uploadSentChunks;
  int get uploadTotalChunks => _uploadTotalChunks;
  int get uploadCurrentFrame => _uploadCurrentFrame;

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void dismissMessages() {
    if (_statusMessage == null && _errorMessage == null) return;
    _clearMessages();
    _safeNotifyListeners();
  }

  void _attachLogs() {
    final t = _transport;
    if (t == null) return;
    _logsListener = () {
      _packetLogs = t.logs.value;
      _safeNotifyListeners();
    };
    t.logs.addListener(_logsListener!);
    _packetLogs = t.logs.value;
  }

  void _detachLogs() {
    if (_transport != null && _logsListener != null) {
      _transport!.logs.removeListener(_logsListener!);
    }
    _logsListener = null;
  }

  Future<void> connectHardware() async {
    await connectTransport(
      createWebHidTransport(
        onUnexpectedDisconnect: _handleUnexpectedDisconnect,
      ),
      ioDelay: const Duration(milliseconds: 20),
    );
  }

  Future<void> connectSimulator({bool wireless24g = false}) async {
    await connectTransport(
      MockK743Transport(simulateWireless24g: wireless24g),
      ioDelay: Duration.zero,
    );
  }

  @visibleForTesting
  Future<void> connectTransport(
    K743Transport nextTransport, {
    required Duration ioDelay,
  }) async {
    if (isIoBusy) return;
    _clearMessages();
    _busy = true;
    _safeNotifyListeners();

    try {
      await _disconnectInternal();
      _transport = nextTransport;
      _attachLogs();
      await nextTransport.connect();
      final proto = K743Protocol(nextTransport, ioDelay: ioDelay);
      _protocol = proto;
      if (nextTransport.isWireless24g) {
        final online = await proto.checkWirelessOnline();
        if (!online) {
          throw StateError(
            '2.4GHz dongle connected, but keyboard appears asleep or offline. Wake the keyboard by pressing a key and retry.',
          );
        }
      }
      _passwordVerified = await proto.verifyPassword();
      final skipped = await _readAllFromDeviceInternal(proto);
      final baseStatus =
          'Connected (${nextTransport.isWireless24g ? "2.4GHz" : "Wired"}) to ${nextTransport.deviceName} (Psd ${_passwordVerified == true ? "OK" : "Mismatch"})';
      _statusMessage = skipped.isEmpty
          ? baseStatus
          : '$baseStatus · Skipped: ${skipped.join(", ")}';
    } catch (e) {
      _errorMessage = '$e';
      await _disconnectInternal();
    } finally {
      _busy = false;
      _safeNotifyListeners();
    }
  }

  void _handleUnexpectedDisconnect() {
    stopCustomPatternStream(silent: true);
    _uploadCancelToken?.cancel();
    _uploadingScreen = false;
    _uploadCancelToken = null;
    _detachLogs();
    final old = _transport;
    _transport = null;
    _protocol = null;
    _passwordVerified = null;
    _loadedMatrixLayers.clear();
    _pendingMatrixEdits.clear();
    if (old != null) {
      unawaited(_closeAndDisposeTransport(old));
    }
    _errorMessage = null;
    _statusMessage = 'Keyboard disconnected.';
    _safeNotifyListeners();
  }

  Future<void> _closeAndDisposeTransport(K743Transport old) async {
    try {
      await old.disconnect();
    } catch (_) {}
    old.dispose();
  }

  Future<void> _disconnectInternal() async {
    stopCustomPatternStream(silent: true);
    _uploadCancelToken?.cancel();
    _uploadingScreen = false;
    _uploadCancelToken = null;
    _detachLogs();
    final old = _transport;
    _transport = null;
    _protocol = null;
    _passwordVerified = null;
    _loadedMatrixLayers.clear();
    _pendingMatrixEdits.clear();
    if (old != null) {
      await _closeAndDisposeTransport(old);
    }
  }

  Future<void> disconnect({bool silent = false}) async {
    await _disconnectInternal();
    if (!silent) {
      _statusMessage = 'Disconnected.';
      _safeNotifyListeners();
    }
  }

  Future<List<String>> _readAllFromDeviceInternal(K743Protocol proto) async {
    _ledState = await proto.getLedConfig();
    _loadedMatrixLayers.clear();
    _pendingMatrixEdits.clear();

    final skipped = <String>[];
    if (isWireless24g) {
      skipped.add('Matrix L0..L3 & Per-Key RGB (2.4GHz write-only)');
    } else {
      for (var layer = 0; layer < K743Constants.layerCount; layer++) {
        try {
          _matrixLayers[layer] = await proto.getMatrixLayer(layer);
          _loadedMatrixLayers.add(layer);
        } catch (_) {
          skipped.add('Matrix L$layer');
        }
      }

      try {
        final gameBuf = await proto.getPerKeyRgb();
        for (final k in K743Layout.keys) {
          final m = k.matrixIndex;
          if (m < K743Constants.gameRgbPlaneLength) {
            final r = gameBuf[m];
            final g = gameBuf[K743Constants.gameRgbPlaneLength + m];
            final b = gameBuf[K743Constants.gameRgbPlaneLength * 2 + m];
            _perKeyColors[m] = (r << 16) | (g << 8) | b;
          }
        }
      } catch (_) {
        skipped.add('Per-Key RGB');
      }
    }
    return skipped;
  }

  Future<void> readAllFromDevice() async {
    final proto = _protocol;
    if (proto == null || !isConnected || isIoBusy) return;
    _clearMessages();
    _busy = true;
    _safeNotifyListeners();
    try {
      final skipped = await _readAllFromDeviceInternal(proto);
      _statusMessage = skipped.isEmpty
          ? 'Loaded configuration from keyboard.'
          : 'Loaded LED config (skipped unsupported reads: ${skipped.join(", ")}).';
    } catch (e) {
      _errorMessage = 'Read failed: $e';
    } finally {
      _busy = false;
      _safeNotifyListeners();
    }
  }

  Future<void> syncClockNow() async {
    final proto = _protocol;
    if (proto == null || !isConnected) {
      _errorMessage = 'Connect keyboard or enable Simulator Mode first.';
      _safeNotifyListeners();
      return;
    }
    if (isIoBusy) return;
    _clearMessages();
    _busy = true;
    _safeNotifyListeners();
    try {
      final now = DateTime.now();
      await proto.syncClock(now);
      _lastClockSync = now;
      _statusMessage = 'Clock synced to keyboard (${_fmtTime(now)}).';
    } catch (e) {
      _errorMessage = 'Clock sync failed: $e';
    } finally {
      _busy = false;
      _safeNotifyListeners();
    }
  }

  // --- Lighting & Settings ---
  void updateLedDraft({
    int? hwMode,
    int? colorSlot,
    int? brightnessLevel,
    int? speedLevel,
    int? debounceLevel,
    int? tapDelay,
    int? sleepMinutes,
  }) {
    final current = ledState;
    _ledState = K743LedState(
      rawBuffer: current.rawBuffer,
      hwMode: hwMode ?? current.hwMode,
      colorSlot: colorSlot ?? current.colorSlot,
      brightnessLevel: brightnessLevel ?? current.brightnessLevel,
      speedLevel: speedLevel ?? current.speedLevel,
      debounceLevel: debounceLevel ?? current.debounceLevel,
      tapDelay: tapDelay ?? current.tapDelay,
      sleepMinutes: sleepMinutes ?? current.sleepMinutes,
    );
    _safeNotifyListeners();
  }

  Future<void> _applyLedConfigInternal(K743Protocol proto) async {
    // Read-Modify-Write against latest hardware buffer
    final fresh = await proto.getLedConfig();
    final draft = ledState;
    fresh.hwMode = draft.hwMode;
    fresh.colorSlot = draft.colorSlot;
    fresh.brightnessLevel = draft.brightnessLevel;
    fresh.speedLevel = draft.speedLevel;
    fresh.debounceLevel = draft.debounceLevel;
    fresh.tapDelay = draft.tapDelay;
    fresh.sleepMinutes = draft.sleepMinutes;
    await proto.setLedConfig(fresh);
    _ledState = fresh;
  }

  Future<void> applyLedConfig() async {
    final proto = _protocol;
    if (proto == null || !isConnected) {
      _errorMessage = 'Connect keyboard or enable Simulator Mode first.';
      _safeNotifyListeners();
      return;
    }
    if (isIoBusy) return;
    _clearMessages();
    _busy = true;
    _safeNotifyListeners();
    try {
      await _applyLedConfigInternal(proto);
      _statusMessage = 'Applied LED & device settings.';
    } catch (e) {
      _errorMessage = 'Apply settings failed: $e';
    } finally {
      _busy = false;
      _safeNotifyListeners();
    }
  }

  void setSelectedPaintColor(int rgb24) {
    _selectedPaintColor = rgb24 & 0xFFFFFF;
    _safeNotifyListeners();
  }

  void paintKey(int matrixIndex, [int? rgb24]) {
    _perKeyColors[matrixIndex] = (rgb24 ?? _selectedPaintColor) & 0xFFFFFF;
    _safeNotifyListeners();
  }

  void applyPerKeyPreset(String preset) {
    if (preset == 'all') {
      for (final k in K743Layout.keys) {
        _perKeyColors[k.matrixIndex] = _selectedPaintColor;
      }
    } else if (preset == 'clear') {
      for (final k in K743Layout.keys) {
        _perKeyColors[k.matrixIndex] = 0x000000;
      }
    } else if (preset == 'gaming') {
      const wasd = {'W', 'A', 'S', 'D', 'Up', 'Down', 'Left', 'Right', 'Esc'};
      for (final k in K743Layout.keys) {
        _perKeyColors[k.matrixIndex] = wasd.contains(k.label)
            ? 0xE53935
            : 0x00B8D4;
      }
    } else if (preset == 'rainbow') {
      for (final k in K743Layout.keys) {
        final hue = ((k.x1 / K743Layout.canvasWidth) * 360).clamp(0.0, 360.0);
        final c = HSVColor.fromAHSV(1.0, hue, 0.9, 1.0).toColor();
        _perKeyColors[k.matrixIndex] = c.toARGB32() & 0xFFFFFF;
      }
    }
    _safeNotifyListeners();
  }

  void setWhiteBalance({double? rGain, double? gGain, double? bGain}) {
    if (rGain != null) _rGain = rGain.clamp(0.4, 1.0);
    if (gGain != null) _gGain = gGain.clamp(0.4, 1.0);
    if (bGain != null) _bGain = bGain.clamp(0.4, 1.0);
    _safeNotifyListeners();
  }

  void applyNeutralWhitePreset() {
    _rGain = 0.84;
    _gGain = 1.0;
    _bGain = 0.96;
    _safeNotifyListeners();
  }

  void resetWhiteBalance() {
    _rGain = 1.0;
    _gGain = 1.0;
    _bGain = 1.0;
    _safeNotifyListeners();
  }

  Future<void> uploadCalibratedPalette() async {
    final proto = _protocol;
    if (proto == null || !isConnected) {
      _errorMessage = 'Connect keyboard or enable Simulator Mode first.';
      _safeNotifyListeners();
      return;
    }
    if (isIoBusy) return;
    _clearMessages();
    _busy = true;
    _safeNotifyListeners();
    try {
      final table = K743Protocol.buildCalibratedRgbTable(
        _paletteColors,
        rGain: _rGain,
        gGain: _gGain,
        bGain: _bGain,
      );
      await proto.setRgbTable(table);
      _statusMessage =
          'Applied calibrated 7-color palette to hardware effects.';
    } catch (e) {
      _errorMessage = 'Palette upload failed: $e';
    } finally {
      _busy = false;
      _safeNotifyListeners();
    }
  }

  Future<void> uploadPerKeyRgb() async {
    final proto = _protocol;
    if (proto == null || !isConnected) {
      _errorMessage = 'Connect keyboard or enable Simulator Mode first.';
      _safeNotifyListeners();
      return;
    }
    if (isIoBusy) return;
    _clearMessages();
    _busy = true;
    _safeNotifyListeners();
    try {
      final calibrated = {
        for (final e in _perKeyColors.entries)
          e.key: K743Protocol.calibrateRgb24(
            e.value,
            rGain: _rGain,
            gGain: _gGain,
            bGain: _bGain,
          ),
      };
      await proto.setPerKeyRgb(calibrated);
      // Switch LED mode to Self-Define (hwMode 21, buf[0x09]=1) via RMW
      updateLedDraft(hwMode: 21);
      await _applyLedConfigInternal(proto);
      _statusMessage = 'Uploaded calibrated Per-Key RGB map.';
    } catch (e) {
      _errorMessage = 'Per-key RGB upload failed: $e';
    } finally {
      _busy = false;
      _safeNotifyListeners();
    }
  }

  void setCustomPatternId(String id) {
    _customPatternId = id;
    _safeNotifyListeners();
  }

  void setCustomPatternFps(double fps) {
    _customPatternFps = fps.clamp(0.5, maxCustomPatternFps);
    _safeNotifyListeners();
  }

  void setInterpolateKeyframes(bool value) {
    _interpolateKeyframes = value;
    _safeNotifyListeners();
  }

  void selectKeyframe(int index) {
    if (index < 0 || index >= _customKeyframes.length) return;
    _selectedKeyframeIndex = index;
    _perKeyColors
      ..clear()
      ..addAll(_customKeyframes[index]);
    _safeNotifyListeners();
  }

  void capturePainterToNewKeyframe() {
    _customKeyframes.add(Map<int, int>.from(_perKeyColors));
    _selectedKeyframeIndex = _customKeyframes.length - 1;
    _statusMessage =
        'Captured Frame ${_selectedKeyframeIndex + 1} from painter.';
    _safeNotifyListeners();
  }

  void updateSelectedKeyframeFromPainter() {
    if (_selectedKeyframeIndex < 0 ||
        _selectedKeyframeIndex >= _customKeyframes.length) {
      return;
    }
    _customKeyframes[_selectedKeyframeIndex] = Map<int, int>.from(
      _perKeyColors,
    );
    _statusMessage =
        'Updated Frame ${_selectedKeyframeIndex + 1} from painter.';
    _safeNotifyListeners();
  }

  void deleteSelectedKeyframe() {
    if (_customKeyframes.length <= 1) return;
    _customKeyframes.removeAt(_selectedKeyframeIndex);
    _selectedKeyframeIndex = _selectedKeyframeIndex.clamp(
      0,
      _customKeyframes.length - 1,
    );
    _perKeyColors
      ..clear()
      ..addAll(_customKeyframes[_selectedKeyframeIndex]);
    _statusMessage = 'Deleted keyframe (${_customKeyframes.length} remaining).';
    _safeNotifyListeners();
  }

  Future<void> startCustomPatternStream() async {
    final proto = _protocol;
    if (proto == null || !isConnected) {
      _errorMessage = 'Connect keyboard or enable Simulator Mode first.';
      _safeNotifyListeners();
      return;
    }
    if (isIoBusy) return;

    _clearMessages();
    _streamingCustomPattern = true;
    final epoch = ++_streamEpoch;
    _customPatternFps = _customPatternFps.clamp(0.5, maxCustomPatternFps);
    _safeNotifyListeners();

    try {
      if (ledState.hwMode != 21) {
        updateLedDraft(hwMode: 21);
        await _applyLedConfigInternal(proto);
      }

      if (!_streamingCustomPattern || epoch != _streamEpoch) return;

      _statusMessage =
          'Streaming custom pattern ($_customPatternId @ ${_customPatternFps.toStringAsFixed(1)} FPS).';
      _safeNotifyListeners();

      final watch = Stopwatch()..start();
      while (_streamingCustomPattern &&
          epoch == _streamEpoch &&
          isConnected &&
          _protocol == proto) {
        final frameStartMs = watch.elapsedMilliseconds;
        final tSec = frameStartMs / 1000.0;
        final rawFrame =
            _customPatternId == LedEffectSimulator.customKeyframesId
            ? LedEffectSimulator.sampleKeyframeSequence(
                keyframes: _customKeyframes,
                timeSeconds: tSec,
                stepRateHz: _interpolateKeyframes ? 0.5 : _customPatternFps,
                interpolate: _interpolateKeyframes,
              )
            : LedEffectSimulator.sampleCustomPattern(
                patternId: _customPatternId,
                timeSeconds: tSec,
              );
        _perKeyColors
          ..clear()
          ..addAll(rawFrame);
        _safeNotifyListeners();

        final calibrated = {
          for (final e in rawFrame.entries)
            e.key: K743Protocol.calibrateRgb24(
              e.value,
              rGain: _rGain,
              gGain: _gGain,
              bGain: _bGain,
            ),
        };
        await proto.setPerKeyRgb(calibrated);

        if (!_streamingCustomPattern || epoch != _streamEpoch) break;
        final targetMs = (1000.0 / _customPatternFps).round();
        final elapsedMs = watch.elapsedMilliseconds - frameStartMs;
        final waitMs = (targetMs - elapsedMs).clamp(16, 5000);
        await Future<void>.delayed(Duration(milliseconds: waitMs));
      }
    } catch (e) {
      if (_streamingCustomPattern && epoch == _streamEpoch) {
        _errorMessage = 'Custom pattern stream stopped: $e';
      }
    } finally {
      if (epoch == _streamEpoch) {
        _streamingCustomPattern = false;
        _safeNotifyListeners();
      }
    }
  }

  void stopCustomPatternStream({bool silent = false}) {
    if (!_streamingCustomPattern) return;
    _streamEpoch++;
    _streamingCustomPattern = false;
    if (!silent) {
      _statusMessage = 'Stopped custom pattern stream.';
      _safeNotifyListeners();
    }
  }

  // --- Keymap ---
  void setActiveLayer(int layer) {
    _activeLayer = layer.clamp(0, K743Constants.layerCount - 1);
    _safeNotifyListeners();
  }

  void selectKey(int keyNum) {
    _selectedKeyNum = keyNum;
    _safeNotifyListeners();
  }

  int getKeyBinding(int matrixIndex, [int? layer]) {
    return K743Protocol.readMatrixEntry(
      _matrixLayers[layer ?? _activeLayer],
      matrixIndex,
    );
  }

  void setKeyBindingLocal(int matrixIndex, int raw32) {
    K743Protocol.writeMatrixEntry(
      _matrixLayers[_activeLayer],
      matrixIndex,
      raw32,
    );
    _pendingMatrixEdits.putIfAbsent(
      _activeLayer,
      () => <int, int>{},
    )[matrixIndex] = raw32;
    _safeNotifyListeners();
  }

  Future<void> writeActiveLayerToDevice({
    bool allowOverwriteUnread = false,
  }) async {
    final proto = _protocol;
    if (proto == null || !isConnected) {
      _errorMessage = 'Connect keyboard or enable Simulator Mode first.';
      _safeNotifyListeners();
      return;
    }
    if (isIoBusy) return;

    final layer = _activeLayer;
    final layerName = K743Layout.layerNames[layer];
    final wasLoaded = _loadedMatrixLayers.contains(layer);

    if (isWireless24g && !wasLoaded && !allowOverwriteUnread) {
      _errorMessage =
          '$layerName layer has not been read from hardware (2.4GHz is write-only). Confirm overwrite to write all keys on this layer.';
      _safeNotifyListeners();
      return;
    }

    _clearMessages();
    _busy = true;
    _safeNotifyListeners();
    try {
      Uint8List toWrite;
      if (!isWireless24g) {
        try {
          final fresh = await proto.getMatrixLayer(layer);
          final edits = _pendingMatrixEdits[layer];
          if (edits != null && edits.isNotEmpty) {
            for (final entry in edits.entries) {
              K743Protocol.writeMatrixEntry(fresh, entry.key, entry.value);
            }
          } else if (wasLoaded) {
            // Preserve local buffer if loaded and mutated directly
            for (var i = 0; i < K743Constants.matrixLayerLength - 4; i++) {
              fresh[i] = _matrixLayers[layer][i];
            }
          }
          toWrite = fresh;
          _loadedMatrixLayers.add(layer);
        } catch (readErr) {
          if (!allowOverwriteUnread) {
            throw StateError(
              'Read-Modify-Write aborted: could not read $layerName layer from hardware ($readErr).',
            );
          }
          toWrite = Uint8List.fromList(_matrixLayers[layer]);
        }
      } else {
        toWrite = Uint8List.fromList(_matrixLayers[layer]);
      }

      await proto.setMatrixLayer(layer, toWrite);
      _matrixLayers[layer] = toWrite;
      _pendingMatrixEdits.remove(layer);
      _statusMessage = 'Saved $layerName layer to keyboard.';
    } catch (e) {
      _errorMessage = 'Write layer failed: $e';
    } finally {
      _busy = false;
      _safeNotifyListeners();
    }
  }

  // --- TFT Screen Studio ---
  void loadPresetAnimation(String presetId) {
    _sourceImageBytes = null;
    _sourceImageName = presetId == 'cyber_wave'
        ? 'Built-in: Cyber Wave'
        : 'Built-in: Crimson Pulse';
    _encodedFrames = Rgb565Encoder.generateBuiltInAnimation(
      presetId: presetId,
      frameCount: 12,
      delayMs: _frameDelayMs,
    );
    _frameStart = 0;
    _frameEnd = _encodedFrames.isEmpty ? 0 : _encodedFrames.length - 1;
    _safeNotifyListeners();
  }

  Future<void> pickAndDecodeImage() async {
    if (_uploadingScreen) return;
    _clearMessages();
    try {
      final picked = await pickImageFile();
      if (picked == null) return;
      _sourceImageBytes = picked.bytes;
      _sourceImageName = picked.name;
      await _reencodeSourceImage();
    } catch (e) {
      _errorMessage = 'Failed to load image: $e';
      _safeNotifyListeners();
    }
  }

  Future<void> updateScreenCrop({
    BoxFit? fitMode,
    double? zoom,
    Color? bgColor,
    int? frameDelayMs,
    int? frameStart,
    int? frameEnd,
  }) async {
    final needsReencode =
        (fitMode != null && fitMode != _fitMode) ||
        (zoom != null && zoom != _zoom) ||
        (bgColor != null && bgColor != _bgColor);

    if (fitMode != null) _fitMode = fitMode;
    if (zoom != null) _zoom = zoom;
    if (bgColor != null) _bgColor = bgColor;
    if (frameDelayMs != null) {
      _frameDelayMs = frameDelayMs.clamp(minFrameDelayMs, maxFrameDelayMs);
    }
    if (frameStart != null) _frameStart = frameStart;
    if (frameEnd != null) _frameEnd = frameEnd;

    if (needsReencode && _sourceImageBytes != null) {
      await _reencodeSourceImage();
    } else {
      _safeNotifyListeners();
    }
  }

  Future<void> _reencodeSourceImage() async {
    final src = _sourceImageBytes;
    if (src == null) return;
    _busy = true;
    _safeNotifyListeners();
    try {
      _encodedFrames = await Rgb565Encoder.decodeAndRasterizeFrames(
        src,
        fit: _fitMode,
        zoom: _zoom,
        background: _bgColor,
      );
      if (_encodedFrames.isNotEmpty) {
        _frameDelayMs = _encodedFrames.first.durationMs.clamp(
          minFrameDelayMs,
          maxFrameDelayMs,
        );
      }
      _frameStart = 0;
      _frameEnd = _encodedFrames.isEmpty ? 0 : _encodedFrames.length - 1;
      _statusMessage =
          'Prepared ${_encodedFrames.length} frame(s) at 240x135 RGB565.';
    } catch (e) {
      _errorMessage = 'Image decode failed: $e';
    } finally {
      _busy = false;
      _safeNotifyListeners();
    }
  }

  Future<void> uploadScreenFrames() async {
    final proto = _protocol;
    if (proto == null || !isConnected) {
      _errorMessage = 'Connect keyboard or enable Simulator Mode first.';
      _safeNotifyListeners();
      return;
    }
    if (isIoBusy) return;
    final frames = trimmedFrames;
    if (frames.isEmpty) {
      _errorMessage = 'No screen frames prepared.';
      _safeNotifyListeners();
      return;
    }

    _clearMessages();
    _uploadingScreen = true;
    _uploadSentChunks = 0;
    _uploadTotalChunks = frames.length * K743Constants.screenChunksPerFrame;
    _uploadCurrentFrame = 0;
    _uploadCancelToken = CancelToken();
    _safeNotifyListeners();

    try {
      final ok = await proto.uploadScreenAnimation(
        frames.map((f) => f.rgb565Be).toList(),
        delayMs: _frameDelayMs,
        cancelToken: _uploadCancelToken,
        onProgress: (sent, total, frame) {
          _uploadSentChunks = sent;
          _uploadTotalChunks = total;
          _uploadCurrentFrame = frame;
          _safeNotifyListeners();
        },
      );
      _statusMessage = ok
          ? 'Uploaded ${frames.length} frame(s) to TFT screen!'
          : 'Screen upload cancelled.';
    } catch (e) {
      _errorMessage = 'Screen upload failed: $e';
    } finally {
      _uploadingScreen = false;
      _uploadCancelToken = null;
      _safeNotifyListeners();
    }
  }

  void cancelScreenUpload() {
    _uploadCancelToken?.cancel();
  }

  Future<void> factoryResetDevice() async {
    final proto = _protocol;
    if (proto == null || !isConnected || isIoBusy) return;
    _clearMessages();
    _busy = true;
    _safeNotifyListeners();
    try {
      await proto.factoryReset();
      await _readAllFromDeviceInternal(proto);
      _statusMessage = 'Factory reset command sent.';
    } catch (e) {
      _errorMessage = 'Factory reset failed: $e';
    } finally {
      _busy = false;
      _safeNotifyListeners();
    }
  }

  void clearPacketLogs() {
    _transport?.clearLogs();
    _packetLogs = const [];
    _safeNotifyListeners();
  }

  void _clearMessages() {
    _statusMessage = null;
    _errorMessage = null;
  }

  static String _fmtTime(DateTime d) {
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${p2(d.month)}-${p2(d.day)} ${p2(d.hour)}:${p2(d.minute)}:${p2(d.second)}';
  }

  @override
  void dispose() {
    _disposed = true;
    stopCustomPatternStream(silent: true);
    _uploadCancelToken?.cancel();
    _detachLogs();
    _transport?.dispose();
    super.dispose();
  }
}
