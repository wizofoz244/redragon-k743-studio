import 'dart:math' as math;
import 'k743_layout.dart';
import 'k743_protocol.dart';

/// Pure-Dart software simulator approximating the K743SP-PRO-RGB hardware LED modes.
/// Note: Firmware patterns run on the keyboard MCU and cannot be read back over HID;
/// this provides an interactive real-time preview driven by mode, color slot, speed,
/// brightness, and white-balance calibration.
class LedEffectSimulator {
  LedEffectSimulator._();

  static Map<int, int> sampleFrame({
    required int hwMode,
    required double timeSeconds,
    required int brightnessLevel,
    required int speedLevel,
    required int colorSlot,
    required List<int> paletteColors,
    double rGain = 1.0,
    double gGain = 1.0,
    double bGain = 1.0,
    Map<int, int> perKeyColors = const {},
    double triggerNx = 0.5,
    double triggerNy = 0.5,
    double? lastTriggerSeconds,
  }) {
    final bright = (brightnessLevel.clamp(0, 5)) / 5.0;
    if (hwMode == 0 || hwMode == 21 || bright <= 0.0) {
      return {
        for (final k in K743Layout.keys)
          if (!k.isWheel) k.matrixIndex: 0x000000,
      };
    }

    if (hwMode == 29) {
      return {
        for (final k in K743Layout.keys)
          if (!k.isWheel)
            k.matrixIndex: K743Protocol.calibrateRgb24(
              _scaleRgb(perKeyColors[k.matrixIndex] ?? 0x000000, bright),
              rGain: rGain,
              gGain: gGain,
              bGain: bGain,
            ),
      };
    }

    final speedMul = 0.45 + speedLevel.clamp(0, 4) * 0.42;
    final t = timeSeconds * speedMul;
    final isRainbow = colorSlot >= 7;
    final baseColor = isRainbow
        ? _hsvToRgb24((t * 45) % 360, 1.0, 1.0)
        : paletteColors[colorSlot.clamp(0, paletteColors.length - 1)];

    // Auto-trigger every 1.4s when user hasn't clicked a key recently
    final effectiveTriggerAge = lastTriggerSeconds != null
        ? (timeSeconds - lastTriggerSeconds)
        : (timeSeconds % 1.4);
    final autoIdx = ((timeSeconds / 1.4).floor() * 17 + 23) % 84;
    final autoKey = K743Layout.keys[autoIdx];
    final tx = lastTriggerSeconds != null
        ? triggerNx
        : ((autoKey.x1 + autoKey.x2) / 2) / K743Layout.canvasWidth;
    final ty = lastTriggerSeconds != null
        ? triggerNy
        : ((autoKey.y1 + autoKey.y2) / 2) / K743Layout.canvasHeight;

    final out = <int, int>{};
    for (var i = 0; i < K743Layout.keys.length; i++) {
      final k = K743Layout.keys[i];
      if (k.isWheel) continue;
      final nx = ((k.x1 + k.x2) / 2) / K743Layout.canvasWidth;
      final ny = ((k.y1 + k.y2) / 2) / K743Layout.canvasHeight;

      final rawRgb = _evalKey(
        hwMode: hwMode,
        keyIndex: i,
        nx: nx,
        ny: ny,
        t: t,
        isRainbow: isRainbow,
        baseColor: baseColor,
        paletteColors: paletteColors,
        tx: tx,
        ty: ty,
        triggerAge: effectiveTriggerAge,
      );

      final dimmed = _scaleRgb(rawRgb, bright);
      out[k.matrixIndex] = K743Protocol.calibrateRgb24(
        dimmed,
        rGain: rGain,
        gGain: gGain,
        bGain: bGain,
      );
    }
    return out;
  }

  static int _evalKey({
    required int hwMode,
    required int keyIndex,
    required double nx,
    required double ny,
    required double t,
    required bool isRainbow,
    required int baseColor,
    required List<int> paletteColors,
    required double tx,
    required double ty,
    required double triggerAge,
  }) {
    switch (hwMode) {
      case 1: // Steady On
        return isRainbow ? _hsvToRgb24((nx * 360) % 360, 1.0, 1.0) : baseColor;

      case 3: // Breathing
        final phase = (math.sin(t * 2.4) * 0.5 + 0.5);
        final c = isRainbow
            ? paletteColors[(t / 2.6).floor() % paletteColors.length]
            : baseColor;
        return _scaleRgb(c, 0.08 + phase * 0.92);

      case 2: // Neon / Spectrum
        return _hsvToRgb24((t * 70) % 360, 1.0, 1.0);

      case 19: // Rainbow Wave
        final hue = ((nx * 360 - t * 140) % 360 + 360) % 360;
        if (isRainbow) return _hsvToRgb24(hue, 1.0, 1.0);
        final wave = math.sin((nx * 2 * math.pi) - t * 3.0) * 0.5 + 0.5;
        return _scaleRgb(baseColor, 0.15 + wave * 0.85);

      case 15: // Ripple Graze
        final dist = math.sqrt(math.pow(nx - tx, 2) + math.pow(ny - ty, 2));
        final radius = triggerAge * 0.85;
        final ring = math.exp(-math.pow((dist - radius) * 7.5, 2));
        final c = isRainbow
            ? _hsvToRgb24((dist * 420 - t * 120) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.08 + ring * 0.92).clamp(0.0, 1.0));

      case 13: // Single Trigger
        final dist = math.sqrt(math.pow(nx - tx, 2) + math.pow(ny - ty, 2));
        final hit = dist < 0.065 ? math.exp(-triggerAge * 2.6) : 0.0;
        final c = isRainbow
            ? _hsvToRgb24((keyIndex * 29 + t * 90) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, hit.clamp(0.05, 1.0));

      case 20: // Reactive Line
        final rowMatch = (ny - ty).abs() < 0.08;
        final beamX = (triggerAge * 1.6) % 1.2;
        final dx = math.min((nx - (tx + beamX)).abs(), (nx - (tx - beamX)).abs());
        final glow = rowMatch ? math.exp(-dx * 12.0) * math.exp(-triggerAge * 1.4) : 0.0;
        final c = isRainbow
            ? _hsvToRgb24((nx * 360 + t * 80) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.06 + glow * 0.94).clamp(0.0, 1.0));

      case 16: // Raindrop
        final col = (nx * 16).floor();
        final speedCol = 0.7 + ((col * 37) % 10) * 0.07;
        final offset = ((col * 53) % 100) / 100.0;
        final dropY = (t * speedCol * 0.8 + offset) % 1.3 - 0.15;
        final distY = (ny - dropY).abs();
        final v = math.exp(-distY * distY * 45.0);
        final c = isRainbow
            ? _hsvToRgb24((col * 28 + t * 40) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.05 + v * 0.95).clamp(0.0, 1.0));

      case 18: // Starry Twinkle
        final hash = ((keyIndex * 1103515245 + 12345) & 0xFFFF) / 65535.0;
        final v = math.pow((math.sin(t * 3.5 + hash * 20.0) * 0.5 + 0.5), 3).toDouble();
        final c = isRainbow
            ? _hsvToRgb24((hash * 360 + t * 50) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.05 + v * 0.95).clamp(0.0, 1.0));

      case 5: // Flowing Stream
        final pos = (nx * 0.85 + ny * 0.35 - t * 0.55);
        if (isRainbow) {
          return _hsvToRgb24(((pos * 360) % 360 + 360) % 360, 1.0, 1.0);
        }
        final v = math.sin(pos * math.pi * 2) * 0.5 + 0.5;
        return _scaleRgb(baseColor, 0.18 + v * 0.82);

      case 7: // Sine Wave
        final waveY = 0.5 + math.sin(nx * math.pi * 2.5 - t * 3.0) * 0.32;
        final v = math.exp(-math.pow((ny - waveY) * 5.0, 2));
        final c = isRainbow
            ? _hsvToRgb24((nx * 300 + t * 90) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.1 + v * 0.9).clamp(0.0, 1.0));

      case 17: // Crossfire
        final p1 = (t * 0.9) % 1.0;
        final d1 = (nx - p1).abs();
        final d2 = ((1.0 - nx) - p1).abs();
        final v = math.max(math.exp(-d1 * d1 * 60), math.exp(-d2 * d2 * 60));
        final c = isRainbow
            ? _hsvToRgb24((nx * 360 - t * 120) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.08 + v * 0.92).clamp(0.0, 1.0));

      case 12: // Snake Marquee
        final head = (t * 14.0) % 84;
        var diff = (keyIndex - head) % 84;
        if (diff < 0) diff += 84;
        final v = diff < 12 ? (1.0 - diff / 12.0) : 0.06;
        final c = isRainbow
            ? _hsvToRgb24((keyIndex * 9 + t * 80) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, v.clamp(0.0, 1.0));

      case 8: // Spinning Vortex
        final angle = math.atan2(ny - 0.5, nx - 0.5);
        final deg = ((angle / math.pi) * 180 + t * 160) % 360;
        if (isRainbow) {
          return _hsvToRgb24((deg + 360) % 360, 1.0, 1.0);
        }
        final v = math.sin(angle * 2 + t * 3.0) * 0.5 + 0.5;
        return _scaleRgb(baseColor, 0.15 + v * 0.85);

      case 28: // Prism Bloom
        final r = math.sqrt(math.pow(nx - 0.5, 2) + math.pow(ny - 0.5, 2));
        final hue = (((r * 380 - t * 140) % 360) + 360) % 360;
        return _hsvToRgb24(hue, 1.0, 1.0);

      case 30: // Aurora Drift
        final w1 = math.sin(nx * 5.0 + t * 1.4) * 0.5 + 0.5;
        final w2 = math.cos(ny * 4.5 - t * 1.1) * 0.5 + 0.5;
        final hue = (140 + w1 * 120 + w2 * 60) % 360;
        return _hsvToRgb24(hue, 0.88, 0.45 + 0.55 * w1);

      case 14: // Spectrum Cycle
        final hue = (((nx * 140 + ny * 120 + t * 80) % 360) + 360) % 360;
        return _hsvToRgb24(hue, 1.0, 1.0);

      default:
        return baseColor;
    }
  }

  static int _scaleRgb(int rgb24, double factor) {
    final f = factor.clamp(0.0, 1.0);
    final r = (((rgb24 >> 16) & 0xFF) * f).round().clamp(0, 255);
    final g = (((rgb24 >> 8) & 0xFF) * f).round().clamp(0, 255);
    final b = ((rgb24 & 0xFF) * f).round().clamp(0, 255);
    return (r << 16) | (g << 8) | b;
  }

  static int _hsvToRgb24(double hueDeg, double sat, double val) {
    final h = ((hueDeg % 360) + 360) % 360;
    final c = val * sat;
    final x = c * (1 - ((h / 60) % 2 - 1).abs());
    final m = val - c;
    double r1 = 0, g1 = 0, b1 = 0;
    if (h < 60) {
      r1 = c;
      g1 = x;
    } else if (h < 120) {
      r1 = x;
      g1 = c;
    } else if (h < 180) {
      g1 = c;
      b1 = x;
    } else if (h < 240) {
      g1 = x;
      b1 = c;
    } else if (h < 300) {
      r1 = x;
      b1 = c;
    } else {
      r1 = c;
      b1 = x;
    }
    final r = ((r1 + m) * 255).round().clamp(0, 255);
    final g = ((g1 + m) * 255).round().clamp(0, 255);
    final b = ((b1 + m) * 255).round().clamp(0, 255);
    return (r << 16) | (g << 8) | b;
  }
}
