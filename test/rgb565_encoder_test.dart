import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:redragon_k743_studio/protocol/k743_constants.dart';
import 'package:redragon_k743_studio/protocol/rgb565_encoder.dart';

void main() {
  group('Rgb565Encoder', () {
    test('encodes primary colors, white, and black as Big-Endian RGB565', () {
      // 5 pixels: Red, Green, Blue, White, Black
      final rgba = Uint8List.fromList([
        255, 0, 0, 255,
        0, 255, 0, 255,
        0, 0, 255, 255,
        255, 255, 255, 255,
        0, 0, 0, 255,
      ]);

      final out = Rgb565Encoder.encodeRgbaToRgb565Be(rgba, 5, 1);
      expect(out, [
        0xF8, 0x00, // Red: 11111 000000 00000
        0x07, 0xE0, // Green: 00000 111111 00000
        0x00, 0x1F, // Blue: 00000 000000 11111
        0xFF, 0xFF, // White
        0x00, 0x00, // Black
      ]);
    });

    test('built-in preset generates exact 240x135 (64,800B) BE RGB565 frames',
        () {
      final frames = Rgb565Encoder.generateBuiltInAnimation(
        presetId: 'cyber_wave',
        frameCount: 4,
        delayMs: 75,
      );
      expect(frames.length, 4);
      for (final f in frames) {
        expect(f.rgb565Be.length, K743Constants.screenFrameBytes);
        expect(f.rgbaPreview.length, 240 * 135 * 4);
        expect(f.durationMs, 75);
      }
    });
  });
}
