import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redragon_k743_studio/protocol/k743_constants.dart';
import 'package:redragon_k743_studio/protocol/rgb565_encoder.dart';

Future<Uint8List> _createSolidPngBytes(
  int width,
  int height,
  Color color,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(
    recorder,
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
  );
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = color,
  );
  final picture = recorder.endRecording();
  final img = await picture.toImage(width, height);
  try {
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData!.buffer.asUint8List();
  } finally {
    img.dispose();
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Rgb565Encoder', () {
    test('encodes primary colors, white, and black as Big-Endian RGB565', () {
      // 5 pixels: Red, Green, Blue, White, Black
      final rgba = Uint8List.fromList([
        255,
        0,
        0,
        255,
        0,
        255,
        0,
        255,
        0,
        0,
        255,
        255,
        255,
        255,
        255,
        255,
        0,
        0,
        0,
        255,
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

    test(
      'throws ArgumentError when RGBA buffer is smaller than dimensions',
      () {
        expect(
          () => Rgb565Encoder.encodeRgbaToRgb565Be(Uint8List(4), 2, 2),
          throwsArgumentError,
        );
      },
    );

    test(
      'built-in preset generates exact 240x135 (64,800B) BE RGB565 frames',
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
      },
    );

    test(
      'decodeAndRasterizeFrames decodes real PNG to 240x135 BE RGB565',
      () async {
        final pngBytes = await _createSolidPngBytes(
          16,
          16,
          const Color(0xFFFF0000),
        );
        final frames = await Rgb565Encoder.decodeAndRasterizeFrames(
          pngBytes,
          fit: BoxFit.cover,
          background: Colors.black,
        );
        expect(frames.length, 1);
        expect(frames.first.rgb565Be.length, K743Constants.screenFrameBytes);
        expect(frames.first.rgbaPreview.length, 240 * 135 * 4);
        // Center pixel should be pure red (0xF8, 0x00)
        final centerPixel = (67 * 240 + 120) * 2;
        expect(frames.first.rgb565Be[centerPixel], 0xF8);
        expect(frames.first.rgb565Be[centerPixel + 1], 0x00);
      },
    );
  });
}
