import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../protocol/k743_constants.dart';
import '../../state/studio_controller.dart';

class ScreenStudioTab extends StatefulWidget {
  const ScreenStudioTab({super.key, required this.controller});
  final StudioController controller;

  @override
  State<ScreenStudioTab> createState() => _ScreenStudioTabState();
}

class _ScreenStudioTabState extends State<ScreenStudioTab> {
  Timer? _animTimer;
  Timer? _clockTimer;
  int _previewIndex = 0;
  int _activeTimerDelayMs = -1;
  int _activeFrameCount = -1;
  bool _activeTimerPlaying = false;
  bool _previewPlaying = true;
  bool _didInitMotionPref = false;
  ui.Image? _previewImage;
  Uint8List? _lastRgbaIdentity;
  final ValueNotifier<DateTime> _clockNotifier = ValueNotifier<DateTime>(
    DateTime.now(),
  );

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _clockNotifier.value = DateTime.now();
    });
    _decodePreviewFrame();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitMotionPref) {
      _didInitMotionPref = true;
      _previewPlaying = !MediaQuery.disableAnimationsOf(context);
      _syncAnimationTimer();
    }
  }

  @override
  void didUpdateWidget(covariant ScreenStudioTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _activeTimerDelayMs = -1;
      _activeFrameCount = -1;
      _syncAnimationTimer();
      _decodePreviewFrame();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _animTimer?.cancel();
    _clockTimer?.cancel();
    _clockNotifier.dispose();
    _previewImage?.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    _syncAnimationTimer();
    _decodePreviewFrame();
  }

  void _syncAnimationTimer() {
    final delay = widget.controller.frameDelayMs.clamp(
      StudioController.minFrameDelayMs,
      StudioController.maxFrameDelayMs,
    );
    final frameCount = widget.controller.trimmedFrames.length;
    if (delay == _activeTimerDelayMs &&
        frameCount == _activeFrameCount &&
        _previewPlaying == _activeTimerPlaying) {
      return;
    }
    _activeTimerDelayMs = delay;
    _activeFrameCount = frameCount;
    _activeTimerPlaying = _previewPlaying;
    _animTimer?.cancel();
    if (frameCount <= 1 || !_previewPlaying) {
      _animTimer = null;
      return;
    }
    _animTimer = Timer.periodic(Duration(milliseconds: delay), (_) {
      final frames = widget.controller.trimmedFrames;
      if (frames.length <= 1 || !mounted || !_previewPlaying) return;
      setState(() {
        _previewIndex = (_previewIndex + 1) % frames.length;
      });
      _decodePreviewFrame();
    });
  }

  void _decodePreviewFrame() {
    final frames = widget.controller.trimmedFrames;
    if (frames.isEmpty) return;
    final idx = _previewIndex % frames.length;
    final rgba = frames[idx].rgbaPreview;
    if (identical(rgba, _lastRgbaIdentity)) return;
    _lastRgbaIdentity = rgba;

    ui.decodeImageFromPixels(
      rgba,
      K743Constants.screenWidth,
      K743Constants.screenHeight,
      ui.PixelFormat.rgba8888,
      (ui.Image img) {
        if (!mounted) {
          img.dispose();
          return;
        }
        final prev = _previewImage;
        setState(() => _previewImage = img);
        prev?.dispose();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final allFrames = c.encodedFrames;
    final trimmed = c.trimmedFrames;
    final totalBytes = trimmed.length * K743Constants.screenFrameBytes;
    final activeFrameNum = trimmed.isEmpty
        ? 0
        : (_previewIndex % trimmed.length) + 1;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Wrap(
        spacing: 20,
        runSpacing: 20,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.tv, color: Color(0xFFE53935)),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Semantics(
                                header: true,
                                child: const Text(
                                  'TFT Preview (240 x 135 · RGB565 BE)',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (trimmed.length > 1)
                          OutlinedButton.icon(
                            onPressed: () {
                              setState(() {
                                _previewPlaying = !_previewPlaying;
                                _syncAnimationTimer();
                              });
                            },
                            icon: Icon(
                              _previewPlaying ? Icons.pause : Icons.play_arrow,
                              size: 18,
                            ),
                            label: Text(_previewPlaying ? 'Pause' : 'Play'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A0D12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFF333C4D),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.5),
                              blurRadius: 16,
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            Semantics(
                              image: true,
                              label:
                                  'TFT screen preview: ${c.sourceImageName}, frame $activeFrameNum of ${trimmed.length}',
                              excludeSemantics: true,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 320,
                                ),
                                child: AspectRatio(
                                  aspectRatio: 16 / 9,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: _previewImage == null
                                        ? const ColoredBox(color: Colors.black)
                                        : RawImage(
                                            image: _previewImage,
                                            fit: BoxFit.fill,
                                            filterQuality: FilterQuality.none,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${c.sourceImageName} · ${trimmed.length} frame(s) · ${(totalBytes / 1024).toStringAsFixed(1)} KB',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: c.uploadingScreen
                              ? null
                              : c.pickAndDecodeImage,
                          icon: const Icon(Icons.upload_file),
                          label: const Text('Import PNG / JPG / GIF'),
                        ),
                        OutlinedButton(
                          onPressed: c.uploadingScreen
                              ? null
                              : () => c.loadPresetAnimation('crimson_pulse'),
                          child: const Text('Preset: Crimson Pulse'),
                        ),
                        OutlinedButton(
                          onPressed: c.uploadingScreen
                              ? null
                              : () => c.loadPresetAnimation('cyber_wave'),
                          child: const Text('Preset: Cyber Wave'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (c.uploadingScreen) ...[
                      LinearProgressIndicator(
                        value: c.uploadTotalChunks > 0
                            ? c.uploadSentChunks / c.uploadTotalChunks
                            : null,
                        semanticsLabel: 'Uploading TFT animation',
                        semanticsValue: c.uploadTotalChunks > 0
                            ? '${((c.uploadSentChunks / c.uploadTotalChunks) * 100).round()}%'
                            : null,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Frame ${c.uploadCurrentFrame + 1}/${trimmed.length} · Chunk ${c.uploadSentChunks}/${c.uploadTotalChunks}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          TextButton.icon(
                            onPressed: c.cancelScreenUpload,
                            icon: const Icon(Icons.stop_circle_outlined),
                            label: const Text('Cancel'),
                          ),
                        ],
                      ),
                    ] else ...[
                      if (c.isWireless24g) ...[
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A2636),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFF26C6DA)
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: const Text(
                            'TFT image/GIF upload requires Wired USB-C mode (PID 0x019D). Clock Sync (cmd 0x0B), Lighting, Keymaps, and Settings all work over 2.4GHz.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed:
                              c.isConnected &&
                                  !c.isIoBusy &&
                                  c.supportsTftUpload
                              ? c.uploadScreenFrames
                              : null,
                          icon: const Icon(Icons.send_to_mobile),
                          label: const Text('Upload to Keyboard TFT'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: const Text(
                            'Crop, Timing & Frame Trimmer',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text('Fit:'),
                            SegmentedButton<BoxFit>(
                              segments: const [
                                ButtonSegment(
                                  value: BoxFit.cover,
                                  label: Text('Cover'),
                                ),
                                ButtonSegment(
                                  value: BoxFit.contain,
                                  label: Text('Contain'),
                                ),
                              ],
                              selected: {c.fitMode},
                              onSelectionChanged: (sel) =>
                                  c.updateScreenCrop(fitMode: sel.first),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text('Zoom: ${c.zoom.toStringAsFixed(2)}x'),
                        Semantics(
                          label: 'Zoom',
                          child: Slider(
                            value: c.zoom,
                            min: 0.5,
                            max: 2.5,
                            divisions: 20,
                            semanticFormatterCallback: (v) =>
                                '${v.toStringAsFixed(2)}x',
                            onChanged: (v) => c.updateScreenCrop(zoom: v),
                          ),
                        ),
                        Text(
                          'Frame Delay: ${c.frameDelayMs} ms (${(1000 / c.frameDelayMs).toStringAsFixed(1)} FPS)',
                        ),
                        Semantics(
                          label: 'Frame Delay',
                          child: Slider(
                            key: const ValueKey('tft_frame_delay_slider'),
                            value: c.frameDelayMs
                                .clamp(
                                  StudioController.minFrameDelayMs,
                                  StudioController.maxFrameDelayMs,
                                )
                                .toDouble(),
                            min: StudioController.minFrameDelayMs.toDouble(),
                            max: StudioController.maxFrameDelayMs.toDouble(),
                            divisions: 97,
                            semanticFormatterCallback: (v) =>
                                '${v.round()} milliseconds',
                            onChanged: (v) =>
                                c.updateScreenCrop(frameDelayMs: v.round()),
                          ),
                        ),
                        if (allFrames.length > 1) ...[
                          Text(
                            'Frame Range: ${c.frameStart + 1} .. ${c.frameEnd + 1} (max ${K743Constants.screenMaxFrames})',
                          ),
                          Semantics(
                            label:
                                'Frame Range, frame ${c.frameStart + 1} to ${c.frameEnd + 1}',
                            child: RangeSlider(
                              values: RangeValues(
                                c.frameStart.toDouble(),
                                c.frameEnd.toDouble(),
                              ),
                              min: 0,
                              max: (allFrames.length - 1).toDouble(),
                              divisions: allFrames.length - 1,
                              onChanged: (rv) => c.updateScreenCrop(
                                frameStart: rv.start.round(),
                                frameEnd: rv.end.round(),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.schedule,
                              color: Color(0xFF4DD0E1),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: const Text(
                                  'TFT Clock & Date Sync',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ValueListenableBuilder<DateTime>(
                          valueListenable: _clockNotifier,
                          builder: (context, now, _) => Text(
                            'Local Time: ${_formatDateTime(now)}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (c.lastClockSync != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Last Synced: ${_formatDateTime(c.lastClockSync!)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF80CBC4),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            onPressed: c.isConnected && !c.isIoBusy
                                ? c.syncClockNow
                                : null,
                            icon: const Icon(Icons.sync),
                            label: const Text('Sync Clock Now (cmd 0x0B)'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _formatDateTime(DateTime d) {
    String p2(int n) => n.toString().padLeft(2, '0');
    const days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    return '${d.year}-${p2(d.month)}-${p2(d.day)} ${p2(d.hour)}:${p2(d.minute)}:${p2(d.second)} (${days[d.weekday % 7]})';
  }
}
