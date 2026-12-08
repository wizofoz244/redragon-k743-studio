import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'k743_constants.dart';

class EncodedTftFrame {
  const EncodedTftFrame({
    required this.rgbaPreview,
    required this.rgb565Be,
    required this.durationMs,
  });

  final Uint8List rgbaPreview; // 240 * 135 * 4
  final Uint8List rgb565Be; // 240 * 135 * 2 = 64,800
  final int durationMs;
}

class Rgb565Encoder {
  Rgb565Encoder._();

  /// Encodes row-major RGBA8888 pixels into Big-Endian RGB565 bytes.
  /// Matches OemDrv.exe CBurnScreenDlg encoder (0x49a1e5..0x49a218).
  static Uint8List encodeRgbaToRgb565Be(
    Uint8List rgba,
    int width,
    int height,
  ) {
    final pixelCount = width * height;
    if (rgba.length < pixelCount * 4) {
      throw ArgumentError(
        'RGBA buffer too small: expected ${pixelCount * 4}, got ${rgba.length}',
      );
    }

    final out = Uint8List(pixelCount * 2);
    for (var i = 0; i < pixelCount; i++) {
      final s = i * 4;
      final r = rgba[s];
      final g = rgba[s + 1];
      final b = rgba[s + 2];
      final rgb565 = ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3);
      final d = i * 2;
      out[d] = (rgb565 >> 8) & 0xFF;
      out[d + 1] = rgb565 & 0xFF;
    }
    return out;
  }

  /// Decodes PNG/JPG/WebP/animated GIF bytes via dart:ui and rasterizes up to
  /// [maxFrames] into 240x135 Big-Endian RGB565 frames.
  static Future<List<EncodedTftFrame>> decodeAndRasterizeFrames(
    Uint8List fileBytes, {
    int targetWidth = K743Constants.screenWidth,
    int targetHeight = K743Constants.screenHeight,
    BoxFit fit = BoxFit.cover,
    double zoom = 1.0,
    Offset pan = Offset.zero,
    int maxFrames = K743Constants.screenMaxFrames,
    Color background = const Color(0xFF000000),
  }) async {
    final codec = await ui.instantiateImageCodec(fileBytes);
    try {
      final total = codec.frameCount;
      final sampleIndices = _pickFrameIndices(total, maxFrames);
      final results = <EncodedTftFrame>[];

      // Step through codec sequentially so animated GIF disposal/compositing works
      var currentIdx = 0;
      var targetPtr = 0;
      while (currentIdx < total && targetPtr < sampleIndices.length) {
        final frameInfo = await codec.getNextFrame();
        try {
          if (currentIdx == sampleIndices[targetPtr]) {
            final frame = await _rasterizeImage(
              frameInfo.image,
              targetWidth: targetWidth,
              targetHeight: targetHeight,
              fit: fit,
              zoom: zoom,
              pan: pan,
              background: background,
              durationMs: frameInfo.duration.inMilliseconds > 0
                  ? frameInfo.duration.inMilliseconds
                  : 100,
            );
            results.add(frame);
            targetPtr++;
          }
        } finally {
          frameInfo.image.dispose();
        }
        currentIdx++;
      }
      return results;
    } finally {
      codec.dispose();
    }
  }

  static List<int> _pickFrameIndices(int total, int maxFrames) {
    if (total <= 0) return const [];
    if (total <= maxFrames) {
      return List.generate(total, (i) => i);
    }
    final step = total / maxFrames;
    return List.generate(
      maxFrames,
      (i) => (i * step).floor().clamp(0, total - 1),
    );
  }

  static Future<EncodedTftFrame> _rasterizeImage(
    ui.Image src, {
    required int targetWidth,
    required int targetHeight,
    required BoxFit fit,
    required double zoom,
    required Offset pan,
    required Color background,
    required int durationMs,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, targetWidth.toDouble(), targetHeight.toDouble()),
    );

    canvas.drawRect(
      Rect.fromLTWH(0, 0, targetWidth.toDouble(), targetHeight.toDouble()),
      Paint()..color = background,
    );

    final srcSize = Size(src.width.toDouble(), src.height.toDouble());
    final dstSize = Size(targetWidth.toDouble(), targetHeight.toDouble());
    final fitted = applyBoxFit(fit, srcSize, dstSize);

    final scaledW = fitted.destination.width * zoom;
    final scaledH = fitted.destination.height * zoom;
    final dx = (dstSize.width - scaledW) / 2 + pan.dx;
    final dy = (dstSize.height - scaledH) / 2 + pan.dy;

    final srcRect = Rect.fromLTWH(0, 0, srcSize.width, srcSize.height);
    final dstRect = Rect.fromLTWH(dx, dy, scaledW, scaledH);

    canvas.drawImageRect(
      src,
      srcRect,
      dstRect,
      Paint()..filterQuality = FilterQuality.medium,
    );

    final picture = recorder.endRecording();
    final rendered = await picture.toImage(targetWidth, targetHeight);
    try {
      final byteData =
          await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (byteData == null) {
        throw StateError('Failed to rasterize frame RGBA bytes');
      }
      final rgba = byteData.buffer.asUint8List();
      final rgb565 = encodeRgbaToRgb565Be(rgba, targetWidth, targetHeight);
      return EncodedTftFrame(
        rgbaPreview: rgba,
        rgb565Be: rgb565,
        durationMs: durationMs,
      );
    } finally {
      rendered.dispose();
      picture.dispose();
    }
  }

  /// Generates a crisp 240x135 test pattern (Redragon Studio Card or Cyber Grid)
  /// purely in memory so users can preview and test TFT upload without external files.
  static List<EncodedTftFrame> generateBuiltInAnimation({
    required String presetId,
    int frameCount = 12,
    int delayMs = 80,
  }) {
    const w = K743Constants.screenWidth;
    const h = K743Constants.screenHeight;
    final frames = <EncodedTftFrame>[];

    for (var f = 0; f < frameCount; f++) {
      final rgba = Uint8List(w * h * 4);
      final phase = (f / frameCount) * math.pi * 2;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = (y * w + x) * 4;
          int r = 12;
          int g = 16;
          int b = 24;

          if (presetId == 'cyber_wave') {
            final wave = math.sin(x * 0.055 + phase) * 26 + h * 0.52;
            final dist = (y - wave).abs();
            if (dist < 4.5) {
              r = 229;
              g = 57;
              b = 53;
            } else if (dist < 14) {
              r = 0;
              g = 210;
              b = 255;
            } else if (x % 24 == 0 || y % 24 == 0) {
              r = 24;
              g = 34;
              b = 48;
            }
          } else {
            // 'crimson_pulse'
            final pulse = (math.sin(phase) * 0.5 + 0.5);
            final border = x < 4 || x >= w - 4 || y < 4 || y >= h - 4;
            if (border) {
              r = (180 + (75 * pulse)).round();
              g = 25;
              b = 35;
            } else {
              final cx = x - w / 2;
              final cy = y - h / 2;
              final rad = math.sqrt(cx * cx + cy * cy);
              final ring = (rad - (18 + pulse * 30)).abs();
              if (ring < 3.5) {
                r = 255;
                g = 70;
                b = 60;
              } else {
                r = 16 + ((x / w) * 18).round();
                g = 18;
                b = 28 + ((y / h) * 28).round();
              }
            }
          }

          rgba[i] = r;
          rgba[i + 1] = g;
          rgba[i + 2] = b;
          rgba[i + 3] = 255;
        }
      }
      frames.add(
        EncodedTftFrame(
          rgbaPreview: rgba,
          rgb565Be: encodeRgbaToRgb565Be(rgba, w, h),
          durationMs: delayMs,
        ),
      );
    }
    return frames;
  }
}
