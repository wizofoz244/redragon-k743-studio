import 'package:flutter_test/flutter_test.dart';
import 'package:redragon_k743_studio/protocol/k743_layout.dart';
import 'package:redragon_k743_studio/protocol/led_effect_simulator.dart';

void main() {
  const palette = [
    0xFF0000,
    0xFF8000,
    0xFFFF00,
    0x00FF00,
    0x00FFFF,
    0x0080FF,
    0xFFFFFF,
  ];

  group('LedEffectSimulator', () {
    test('Off mode and zero brightness output black for all keys', () {
      final off = LedEffectSimulator.sampleFrame(
        hwMode: 0,
        timeSeconds: 1.0,
        brightnessLevel: 5,
        speedLevel: 2,
        colorSlot: 0,
        paletteColors: palette,
      );
      expect(off.length, 84);
      expect(off.values.every((c) => c == 0), isTrue);

      final dimZero = LedEffectSimulator.sampleFrame(
        hwMode: 1,
        timeSeconds: 1.0,
        brightnessLevel: 0,
        speedLevel: 2,
        colorSlot: 0,
        paletteColors: palette,
      );
      expect(dimZero.values.every((c) => c == 0), isTrue);
    });

    test('Steady On applies selected palette slot and white-balance gains', () {
      final frame = LedEffectSimulator.sampleFrame(
        hwMode: 1,
        timeSeconds: 0.5,
        brightnessLevel: 5,
        speedLevel: 2,
        colorSlot: 6, // White 0xFFFFFF
        paletteColors: palette,
        rGain: 0.8,
        gGain: 1.0,
        bGain: 0.5,
      );
      final expected = (204 << 16) | (255 << 8) | 128;
      expect(frame[0], expected);
      expect(frame.values.every((c) => c == expected), isTrue);
    });

    test('Self-Define delegates to calibrated perKeyColors', () {
      final frame = LedEffectSimulator.sampleFrame(
        hwMode: 21,
        timeSeconds: 0.5,
        brightnessLevel: 5,
        speedLevel: 2,
        colorSlot: 0,
        paletteColors: palette,
        perKeyColors: {0: 0xFF0000, 12: 0x00FF00},
      );
      expect(frame[0], 0xFF0000);
      expect(frame[12], 0x00FF00);
      expect(frame[18], 0x000000);
    });

    test('Every non-Off LED mode produces non-empty 84-key frame', () {
      for (final m in K743Layout.ledModes) {
        if (m.hwMode == 0 || m.hwMode == 21) continue;
        final frame = LedEffectSimulator.sampleFrame(
          hwMode: m.hwMode,
          timeSeconds: 0.75,
          brightnessLevel: 5,
          speedLevel: 2,
          colorSlot: 7,
          paletteColors: palette,
          perKeyColors: {0: 0x00FF00},
        );
        expect(frame.length, 84, reason: 'mode ${m.name} key count');
        expect(
          frame.values.any((c) => c != 0),
          isTrue,
          reason: 'mode ${m.name} should light keys',
        );
      }
    });

    test('All custom live-stream patterns produce 84-key dynamic frames', () {
      for (final p in LedEffectSimulator.customPatterns) {
        final f0 = LedEffectSimulator.sampleCustomPattern(
          patternId: p.id,
          timeSeconds: 0.0,
        );
        final f1 = LedEffectSimulator.sampleCustomPattern(
          patternId: p.id,
          timeSeconds: 1.5,
        );
        expect(f0.length, 84, reason: '${p.id} key count');
        expect(
          f0.values.any((c) => c != 0),
          isTrue,
          reason: '${p.id} should light keys',
        );
        expect(
          f0,
          isNot(equals(f1)),
          reason: '${p.id} should animate over time',
        );
      }
    });

    test('sampleKeyframeSequence steps and interpolates user keyframes', () {
      final fA = {
        for (final k in K743Layout.keys)
          if (!k.isWheel) k.matrixIndex: 0xFF0000,
      };
      final fB = {
        for (final k in K743Layout.keys)
          if (!k.isWheel) k.matrixIndex: 0x0000FF,
      };

      final midBlend = LedEffectSimulator.sampleKeyframeSequence(
        keyframes: [fA, fB],
        timeSeconds: 0.5,
        stepRateHz: 1.0,
        interpolate: true,
      );
      expect(midBlend[0], (128 << 16) | 128);

      final stepped = LedEffectSimulator.sampleKeyframeSequence(
        keyframes: [fA, fB],
        timeSeconds: 0.5,
        stepRateHz: 1.0,
        interpolate: false,
      );
      expect(stepped[0], 0xFF0000);
    });
  });
}
