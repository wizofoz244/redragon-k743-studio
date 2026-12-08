import 'package:material_ui/material_ui.dart';
import '../../protocol/k743_layout.dart';
import '../../state/studio_controller.dart';
import '../widgets/keyboard_canvas.dart';

class LightingTab extends StatelessWidget {
  const LightingTab({super.key, required this.controller});
  final StudioController controller;

  static const List<int> _paletteSwatches = [
    0xE53935,
    0xFF6D00,
    0xFFD600,
    0x00E676,
    0x00E5FF,
    0x2979FF,
    0xD500F9,
    0xFFFFFF,
    0x000000,
  ];

  @override
  Widget build(BuildContext context) {
    final led = controller.ledState;
    final activeMode = K743Layout.modeByHwId(led.hwMode) ?? K743Layout.ledModes[9];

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
                  Row(
                    children: [
                      const Icon(Icons.light_mode, color: Color(0xFFE53935)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Hardware Lighting Mode',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: controller.isConnected && !controller.busy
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
                      SizedBox(
                        width: 260,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Brightness: ${led.brightnessLevel}/5'),
                            Slider(
                              value: led.brightnessLevel.toDouble(),
                              min: 0,
                              max: 5,
                              divisions: 5,
                              onChanged: activeMode.hasBrightness
                                  ? (v) => controller.updateLedDraft(
                                        brightnessLevel: v.round(),
                                      )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 260,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Speed: ${led.speedLevel + 1}/5'),
                            Slider(
                              value: led.speedLevel.toDouble(),
                              min: 0,
                              max: 4,
                              divisions: 4,
                              onChanged: activeMode.hasSpeed
                                  ? (v) => controller.updateLedDraft(
                                        speedLevel: v.round(),
                                      )
                                  : null,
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
                              children: [
                                for (var i = 0; i < 7; i++)
                                  ChoiceChip(
                                    label: Text('${i + 1}'),
                                    selected: led.colorSlot == i,
                                    onSelected: (_) =>
                                        controller.updateLedDraft(colorSlot: i),
                                  ),
                                if (activeMode.hasRandom)
                                  ChoiceChip(
                                    label: const Text('Rainbow'),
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.palette, color: Color(0xFF4DD0E1)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Per-Key Custom RGB Painter (Mode 18)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: controller.isConnected && !controller.busy
                            ? controller.uploadPerKeyRgb
                            : null,
                        icon: const Icon(Icons.upload),
                        label: const Text('Upload Per-Key RGB'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Brush:'),
                      for (final hex in _paletteSwatches)
                        InkWell(
                          onTap: () => controller.setSelectedPaintColor(hex),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: Color(0xFF000000 | hex),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: controller.selectedPaintColor == hex
                                    ? Colors.white
                                    : Colors.white24,
                                width: controller.selectedPaintColor == hex
                                    ? 2.5
                                    : 1,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed: () => controller.applyPerKeyPreset('gaming'),
                        child: const Text('Gaming WASD'),
                      ),
                      OutlinedButton(
                        onPressed: () => controller.applyPerKeyPreset('rainbow'),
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
                      keyColors: controller.perKeyColors,
                      onKeyTap: (k) => controller.paintKey(k.matrixIndex),
                      onKeyDragEnter: (k) => controller.paintKey(k.matrixIndex),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
