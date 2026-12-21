import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../protocol/k743_layout.dart';
import '../../protocol/k743_protocol.dart';
import '../../protocol/led_effect_simulator.dart';
import '../../state/studio_controller.dart';
import '../widgets/keyboard_canvas.dart';

class LightingTab extends StatefulWidget {
  const LightingTab({super.key, required this.controller});
  final StudioController controller;

  @override
  State<LightingTab> createState() => _LightingTabState();
}

class _LightingTabState extends State<LightingTab> {
  static const List<({int hex, String name})> _paletteSwatches = [
    (hex: 0xE53935, name: 'Red'),
    (hex: 0xFF6D00, name: 'Orange'),
    (hex: 0xFFD600, name: 'Yellow'),
    (hex: 0x00E676, name: 'Green'),
    (hex: 0x00E5FF, name: 'Cyan'),
    (hex: 0x2979FF, name: 'Blue'),
    (hex: 0xD500F9, name: 'Purple'),
    (hex: 0xFFFFFF, name: 'White'),
    (hex: 0x000000, name: 'Off / Black'),
  ];

  final Stopwatch _clock = Stopwatch();
  final ValueNotifier<double> _timeNotifier = ValueNotifier<double>(0.0);
  Timer? _previewTimer;
  double _triggerNx = 0.5;
  double _triggerNy = 0.5;
  double? _lastTriggerSeconds;
  bool _modePreviewPlaying = true;
  bool _customPreviewPlaying = true;
  bool _didInitMotionPref = false;

  StudioController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _clock.start();
    _previewTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted) return;
      final led = controller.ledState;
      final isStaticHardwareMode =
          led.hwMode == 0 || led.hwMode == 1 || led.hwMode == 21;
      final shouldAnimateMode = _modePreviewPlaying && !isStaticHardwareMode;
      if (!shouldAnimateMode && !_customPreviewPlaying) return;
      _timeNotifier.value = _clock.elapsedMilliseconds / 1000.0;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitMotionPref) {
      _didInitMotionPref = true;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      _modePreviewPlaying = !reduceMotion;
      _customPreviewPlaying = !reduceMotion;
    }
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    _clock.stop();
    _timeNotifier.dispose();
    super.dispose();
  }

  void _onPreviewKeyTap(K743KeyDef key) {
    final cx = ((key.x1 + key.x2) / 2) / K743Layout.canvasWidth;
    final cy = ((key.y1 + key.y2) / 2) / K743Layout.canvasHeight;
    final nowSec = _clock.elapsedMilliseconds / 1000.0;
    _triggerNx = cx;
    _triggerNy = cy;
    _lastTriggerSeconds = nowSec;
    _timeNotifier.value = nowSec;
  }

  @override
  Widget build(BuildContext context) {
    final led = controller.ledState;
    final activeMode =
        K743Layout.modeByHwId(led.hwMode) ?? K743Layout.ledModes[7];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.light_mode,
                            color: Color(0xFFE53935),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Semantics(
                              header: true,
                              child: const Text(
                                'Hardware Lighting Mode',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed:
                            controller.isConnected && !controller.isIoBusy
                            ? controller.applyLedConfig
                            : null,
                        icon: const Icon(Icons.check),
                        label: const Text('Apply Lighting'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in K743Layout.ledModes)
                        ChoiceChip(
                          label: Text(mode.name),
                          selected: led.hwMode == mode.hwMode,
                          onSelected: (_) =>
                              controller.updateLedDraft(hwMode: mode.hwMode),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 24,
                    runSpacing: 12,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Brightness: ${led.brightnessLevel}/5'),
                            Semantics(
                              label: 'Brightness',
                              child: Slider(
                                value: led.brightnessLevel.toDouble(),
                                min: 0,
                                max: 5,
                                divisions: 5,
                                semanticFormatterCallback: (v) =>
                                    '${v.round()} of 5',
                                onChanged: activeMode.hasBrightness
                                    ? (v) => controller.updateLedDraft(
                                        brightnessLevel: v.round(),
                                      )
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Speed: ${led.speedLevel + 1}/5'),
                            Semantics(
                              label: 'Speed',
                              child: Slider(
                                value: led.speedLevel.toDouble(),
                                min: 0,
                                max: 4,
                                divisions: 4,
                                semanticFormatterCallback: (v) =>
                                    '${v.round() + 1} of 5',
                                onChanged: activeMode.hasSpeed
                                    ? (v) => controller.updateLedDraft(
                                        speedLevel: v.round(),
                                      )
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (activeMode.hasColor)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Color Slot: ${led.colorSlot == 7 ? "Rainbow" : "#${led.colorSlot + 1}"}',
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (var i = 0; i < 7; i++)
                                  _buildColorSlotChip(
                                    index: i,
                                    selected: led.colorSlot == i,
                                    rgb24: K743Protocol.calibrateRgb24(
                                      controller.paletteColors[i],
                                      rGain: controller.rGain,
                                      gGain: controller.gGain,
                                      bGain: controller.bGain,
                                    ),
                                  ),
                                if (activeMode.hasRandom)
                                  ChoiceChip(
                                    key: const ValueKey(
                                      'color_slot_chip_rainbow',
                                    ),
                                    label: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ExcludeSemantics(
                                          child: Container(
                                            width: 12,
                                            height: 12,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white54,
                                                width: 1,
                                              ),
                                              gradient: const SweepGradient(
                                                colors: [
                                                  Color(0xFFFF0000),
                                                  Color(0xFFFFFF00),
                                                  Color(0xFF00FF00),
                                                  Color(0xFF00FFFF),
                                                  Color(0xFF0080FF),
                                                  Color(0xFFFF00FF),
                                                  Color(0xFFFF0000),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Text('Rainbow'),
                                      ],
                                    ),
                                    selected: led.colorSlot == 7,
                                    onSelected: (_) =>
                                        controller.updateLedDraft(colorSlot: 7),
                                  ),
                              ],
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildModePreview(activeMode, led),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          _buildCalibrationCard(),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.palette, color: Color(0xFF4DD0E1)),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Semantics(
                              header: true,
                              child: const Text(
                                'Per-Key Custom RGB Painter · Self-Define (Mode 21)',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed:
                            controller.isConnected && !controller.isIoBusy
                            ? controller.uploadPerKeyRgb
                            : null,
                        icon: const Icon(Icons.upload),
                        label: const Text('Upload Per-Key RGB'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Brush:'),
                      for (final swatch in _paletteSwatches)
                        _BrushSwatch(
                          hex: swatch.hex,
                          name: swatch.name,
                          selected: controller.selectedPaintColor == swatch.hex,
                          onTap: () =>
                              controller.setSelectedPaintColor(swatch.hex),
                        ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () => controller.applyPerKeyPreset('gaming'),
                        child: const Text('Gaming WASD'),
                      ),
                      OutlinedButton(
                        onPressed: () =>
                            controller.applyPerKeyPreset('rainbow'),
                        child: const Text('Rainbow'),
                      ),
                      OutlinedButton(
                        onPressed: () => controller.applyPerKeyPreset('all'),
                        child: const Text('Fill All'),
                      ),
                      OutlinedButton(
                        onPressed: () => controller.applyPerKeyPreset('clear'),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 300,
                    child: KeyboardCanvas(
                      semanticLabel: 'Per-key RGB painter keyboard',
                      keyColors: controller.perKeyColors,
                      onKeyTap: (k) => controller.paintKey(k.matrixIndex),
                      onKeyDragEnter: (k) => controller.paintKey(k.matrixIndex),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildCustomPatternStreamCard(),
        ],
      ),
    );
  }

  Widget _buildCustomPatternStreamCard() {
    final maxFps = controller.maxCustomPatternFps;
    final fps = controller.customPatternFps.clamp(0.5, maxFps);
    final selectedPattern = LedEffectSimulator.customPatterns.firstWhere(
      (p) => p.id == controller.customPatternId,
      orElse: () => LedEffectSimulator.customPatterns.first,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.animation, color: Color(0xFFFFB74D)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Semantics(
                        header: true,
                        child: const Text(
                          'Custom Live Animation Stream (Self-Define)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: () => setState(
                    () => _customPreviewPlaying = !_customPreviewPlaying,
                  ),
                  icon: Icon(
                    _customPreviewPlaying ? Icons.pause : Icons.play_arrow,
                    size: 18,
                  ),
                  label: Text(
                    _customPreviewPlaying ? 'Pause Preview' : 'Play Preview',
                  ),
                ),
                FilledButton.icon(
                  onPressed: !controller.isConnected
                      ? null
                      : controller.streamingCustomPattern
                      ? controller.stopCustomPatternStream
                      : (controller.isIoBusy
                            ? null
                            : controller.startCustomPatternStream),
                  icon: Icon(
                    controller.streamingCustomPattern
                        ? Icons.stop
                        : Icons.play_arrow,
                  ),
                  label: Text(
                    controller.streamingCustomPattern
                        ? 'Stop Stream'
                        : 'Start Stream',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              controller.isWireless24g
                  ? '2.4GHz Wireless: capped at 2.0 FPS (27 packets/frame) for slow ambient fades. Switch to Wired USB for smooth 20 FPS waves.'
                  : 'Wired USB / Simulator: 1 packet per frame, supporting smooth animations up to 20 FPS.',
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in LedEffectSimulator.customPatterns)
                  ChoiceChip(
                    label: Text(p.name),
                    selected: controller.customPatternId == p.id,
                    onSelected: (_) => controller.setCustomPatternId(p.id),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              selectedPattern.description,
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
            if (controller.customPatternId ==
                LedEffectSimulator.customKeyframesId) ...[
              const SizedBox(height: 12),
              _buildKeyframeBuilder(),
            ],
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Frame Rate: ${fps.toStringAsFixed(1)} FPS'),
                  Semantics(
                    label: 'Custom animation frame rate',
                    child: Slider(
                      value: fps,
                      min: 0.5,
                      max: maxFps,
                      divisions: ((maxFps - 0.5) * 2).round().clamp(1, 39),
                      semanticFormatterCallback: (v) =>
                          '${v.toStringAsFixed(1)} frames per second',
                      onChanged: controller.setCustomPatternFps,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _buildCustomPatternPreview(fps),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomPatternPreview(double fps) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Custom Animation Preview (${_customPreviewPlaying ? "Playing" : "Paused"})',
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          height: 220,
          child: ValueListenableBuilder<double>(
            valueListenable: _timeNotifier,
            builder: (context, timeSeconds, _) {
              final t = _customPreviewPlaying ? timeSeconds : 0.0;
              final raw =
                  controller.customPatternId ==
                      LedEffectSimulator.customKeyframesId
                  ? LedEffectSimulator.sampleKeyframeSequence(
                      keyframes: controller.customKeyframes,
                      timeSeconds: t,
                      stepRateHz: controller.interpolateKeyframes ? 0.5 : fps,
                      interpolate: controller.interpolateKeyframes,
                    )
                  : LedEffectSimulator.sampleCustomPattern(
                      patternId: controller.customPatternId,
                      timeSeconds: t,
                    );
              final calibrated = {
                for (final e in raw.entries)
                  e.key: K743Protocol.calibrateRgb24(
                    e.value,
                    rGain: controller.rGain,
                    gGain: controller.gGain,
                    bGain: controller.bGain,
                  ),
              };
              return KeyboardCanvas(
                key: const ValueKey('custom_preview_keyboard'),
                keyColors: calibrated,
                onKeyTap: null,
                semanticLabel:
                    'Custom animation preview (${_customPreviewPlaying ? "playing" : "paused"})',
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildKeyframeBuilder() {
    final frames = controller.customKeyframes;
    final selectedIdx = controller.selectedKeyframeIndex;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Keyframes:',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              for (var i = 0; i < frames.length; i++)
                ChoiceChip(
                  label: Text('Frame ${i + 1}'),
                  selected: selectedIdx == i,
                  onSelected: controller.streamingCustomPattern
                      ? null
                      : (_) => controller.selectKeyframe(i),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: controller.streamingCustomPattern
                    ? null
                    : controller.capturePainterToNewKeyframe,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Frame from Painter'),
              ),
              OutlinedButton.icon(
                onPressed: controller.streamingCustomPattern
                    ? null
                    : controller.updateSelectedKeyframeFromPainter,
                icon: const Icon(Icons.save_alt, size: 18),
                label: Text('Update Frame ${selectedIdx + 1}'),
              ),
              OutlinedButton.icon(
                onPressed:
                    controller.streamingCustomPattern || frames.length <= 1
                    ? null
                    : controller.deleteSelectedKeyframe,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Delete Frame'),
              ),
              FilterChip(
                label: const Text('Smooth Blend'),
                selected: controller.interpolateKeyframes,
                onSelected: controller.setInterpolateKeyframes,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModePreview(K743LedMode activeMode, K743LedState led) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.visibility,
                  size: 16,
                  color: Color(0xFF4DD0E1),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Simulated Mode Preview: ${activeMode.name} (software approximation · tap keys for reactive modes)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ],
            ),
            OutlinedButton.icon(
              onPressed: () =>
                  setState(() => _modePreviewPlaying = !_modePreviewPlaying),
              icon: Icon(
                _modePreviewPlaying ? Icons.pause : Icons.play_arrow,
                size: 16,
              ),
              label: Text(
                _modePreviewPlaying ? 'Pause Preview' : 'Play Preview',
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          height: 220,
          child: ValueListenableBuilder<double>(
            valueListenable: _timeNotifier,
            builder: (context, timeSeconds, _) {
              final previewColors = LedEffectSimulator.sampleFrame(
                hwMode: led.hwMode,
                timeSeconds: _modePreviewPlaying ? timeSeconds : 0.0,
                brightnessLevel: led.brightnessLevel,
                speedLevel: led.speedLevel,
                colorSlot: led.colorSlot,
                paletteColors: controller.paletteColors,
                rGain: controller.rGain,
                gGain: controller.gGain,
                bGain: controller.bGain,
                perKeyColors: controller.perKeyColors,
                triggerNx: _triggerNx,
                triggerNy: _triggerNy,
                lastTriggerSeconds: _lastTriggerSeconds,
              );
              return KeyboardCanvas(
                key: const ValueKey('mode_preview_keyboard'),
                semanticLabel: 'Simulated mode preview: ${activeMode.name}',
                keyColors: previewColors,
                onKeyTap: _onPreviewKeyTap,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildColorSlotChip({
    required int index,
    required bool selected,
    required int rgb24,
  }) {
    final slotColor = Color(0xFF000000 | rgb24);
    final hex = (rgb24 & 0xFFFFFF)
        .toRadixString(16)
        .padLeft(6, '0')
        .toUpperCase();
    return Semantics(
      label: 'Color slot ${index + 1}, #$hex',
      child: ChoiceChip(
        key: ValueKey('color_slot_chip_$index'),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Container(
                key: ValueKey('color_slot_swatch_$index'),
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: slotColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white54, width: 1),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text('${index + 1}'),
          ],
        ),
        selected: selected,
        onSelected: (_) => controller.updateLedDraft(colorSlot: index),
      ),
    );
  }

  Widget _buildCalibrationCard() {
    final calWhite = K743Protocol.calibrateRgb24(
      0xFFFFFF,
      rGain: controller.rGain,
      gGain: controller.gGain,
      bGain: controller.bGain,
    );
    final wr = (calWhite >> 16) & 0xFF;
    final wg = (calWhite >> 8) & 0xFF;
    final wb = calWhite & 0xFF;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.tonality, color: Colors.white),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Semantics(
                        header: true,
                        child: const Text(
                          'White-Balance Calibration (Per-Channel RGB Gain)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                FilledButton.tonalIcon(
                  onPressed: controller.isConnected && !controller.isIoBusy
                      ? controller.uploadCalibratedPalette
                      : null,
                  icon: const Icon(Icons.colorize),
                  label: const Text('Apply to 7-Color Palette'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Compensates for warm/pinkish SMD LED white tint. Scales Per-Key Custom RGB and the 7-slot color palette used by color-slot effects (firmware Rainbow/Prism/Aurora cycles are hardware-fixed).',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 20,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Red Gain: ${(controller.rGain * 100).round()}%'),
                      Semantics(
                        label: 'Red Gain',
                        child: Slider(
                          activeColor: const Color(0xFFE53935),
                          value: controller.rGain,
                          min: 0.4,
                          max: 1.0,
                          divisions: 60,
                          semanticFormatterCallback: (v) =>
                              '${(v * 100).round()} percent',
                          onChanged: (v) =>
                              controller.setWhiteBalance(rGain: v),
                        ),
                      ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Green Gain: ${(controller.gGain * 100).round()}%'),
                      Semantics(
                        label: 'Green Gain',
                        child: Slider(
                          activeColor: const Color(0xFF00E676),
                          value: controller.gGain,
                          min: 0.4,
                          max: 1.0,
                          divisions: 60,
                          semanticFormatterCallback: (v) =>
                              '${(v * 100).round()} percent',
                          onChanged: (v) =>
                              controller.setWhiteBalance(gGain: v),
                        ),
                      ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Blue Gain: ${(controller.bGain * 100).round()}%'),
                      Semantics(
                        label: 'Blue Gain',
                        child: Slider(
                          activeColor: const Color(0xFF2979FF),
                          value: controller.bGain,
                          min: 0.4,
                          max: 1.0,
                          divisions: 60,
                          semanticFormatterCallback: (v) =>
                              '${(v * 100).round()} percent',
                          onChanged: (v) =>
                              controller.setWhiteBalance(bGain: v),
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExcludeSemantics(
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: Color(0xFF000000 | calWhite),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.white38),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'White -> ($wr, $wg, $wb)',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: controller.applyNeutralWhitePreset,
                          child: const Text('Neutral White (84/100/96)'),
                        ),
                        OutlinedButton(
                          onPressed: controller.resetWhiteBalance,
                          child: const Text('Reset 100%'),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BrushSwatch extends StatefulWidget {
  const _BrushSwatch({
    required this.hex,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final int hex;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_BrushSwatch> createState() => _BrushSwatchState();
}

class _BrushSwatchState extends State<_BrushSwatch> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final color = Color(0xFF000000 | widget.hex);
    final checkColor = color.computeLuminance() > 0.35
        ? Colors.black
        : Colors.white;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: '${widget.name} brush',
      excludeSemantics: true,
      child: Tooltip(
        message: widget.name,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onTap,
            onFocusChange: (focused) {
              if (_focused != focused) setState(() => _focused = focused);
            },
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: _focused
                  ? BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF4DD0E1),
                        width: 2.5,
                      ),
                    )
                  : null,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.selected ? Colors.white : Colors.white38,
                    width: widget.selected ? 2.5 : 1.2,
                  ),
                ),
                child: widget.selected
                    ? Icon(Icons.check, size: 16, color: checkColor)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
