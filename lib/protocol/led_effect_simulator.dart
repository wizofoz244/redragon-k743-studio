import 'dart:math' as math;

import 'k743_layout.dart';
import 'k743_protocol.dart';

class K743CustomPattern {
  const K743CustomPattern({
    required this.id,
    required this.name,
    required this.description,
  });

  final String id;
  final String name;
  final String description;
}

/// Pure-Dart software simulator approximating the K743SP-PRO-RGB hardware LED modes
/// and generating host-streamed Self-Define custom moving patterns.
class LedEffectSimulator {
  LedEffectSimulator._();

  static const String customKeyframesId = 'customKeyframes';

  static const List<K743CustomPattern> customPatterns = [
    K743CustomPattern(
      id: customKeyframesId,
      name: 'My Keyframes (Custom)',
      description: 'Build your own animation using the Per-Key Painter above: capture frames, edit them, and stream with optional smooth blending.',
    ),
    K743CustomPattern(
      id: 'diagonalWave',
      name: 'Diagonal Wave',
      description: 'Smooth rainbow spectrum sweeping diagonally across keys.',
    ),
    K743CustomPattern(
      id: 'rainbowSpiral',
      name: 'Rainbow Spiral',
      description: 'Rotating radial hue vortex centered on the keyboard.',
    ),
    K743CustomPattern(
      id: 'breathingGradient',
      name: 'Breathing Gradient',
      description: 'Slow cyan-to-magenta dual-tone pulse.',
    ),
    K743CustomPattern(
      id: 'auroraPulse',
      name: 'Aurora Pulse',
      description: 'Drifting emerald, teal, and violet northern-lights waves.',
    ),
    K743CustomPattern(
      id: 'cyberSweep',
      name: 'Cyber Sweep',
      description: 'Sweeping crimson & electric-blue scanner beam.',
    ),
  ];

  /// Generates an uncalibrated 84-key RGB24 frame for host-streamed Self-Define animations.
  static Map<int, int> sampleCustomPattern({
    required String patternId,
    required double timeSeconds,
  }) {
    final out = <int, int>{};
    for (final k in K743Layout.keys) {
      if (k.isWheel) continue;
      final nx = ((k.x1 + k.x2) / 2) / K743Layout.canvasWidth;
      final ny = ((k.y1 + k.y2) / 2) / K743Layout.canvasHeight;
      final int rgb;
      switch (patternId) {
        case 'rainbowSpiral':
          final angle = math.atan2(ny - 0.5, nx - 0.5);
          final deg =
              (((angle / math.pi) * 180 + timeSeconds * 75) % 360 + 360) % 360;
          rgb = _hsvToRgb24(deg, 1.0, 1.0);
          break;
        case 'breathingGradient':
          final wave = math.sin(timeSeconds * 1.4 + nx * 2.0) * 0.5 + 0.5;
          final hue = 190.0 + wave * 120.0;
          final val = 0.25 + 0.75 * (math.sin(timeSeconds * 1.6) * 0.5 + 0.5);
          rgb = _hsvToRgb24(hue % 360, 0.95, val);
          break;
        case 'auroraPulse':
          final w1 = math.sin(nx * 4.5 + timeSeconds * 0.9) * 0.5 + 0.5;
          final w2 = math.cos(ny * 4.0 - timeSeconds * 0.7) * 0.5 + 0.5;
          final hue = (135 + w1 * 110 + w2 * 55) % 360;
          rgb = _hsvToRgb24(hue, 0.9, 0.35 + 0.65 * w1);
          break;
        case 'cyberSweep':
          final beam = (math.sin(timeSeconds * 1.8) * 0.5 + 0.5);
          final dist = (nx - beam).abs();
          final glow = math.exp(-dist * dist * 28.0);
          final hue = dist < 0.14 ? 350.0 : 210.0;
          rgb = _hsvToRgb24(hue, 1.0, (0.12 + glow * 0.88).clamp(0.0, 1.0));
          break;
        case 'diagonalWave':
        default:
          final pos = nx * 0.75 + ny * 0.35 - timeSeconds * 0.28;
          final hue = ((pos * 360) % 360 + 360) % 360;
          rgb = _hsvToRgb24(hue, 1.0, 1.0);
          break;
      }
      out[k.matrixIndex] = rgb;
    }
    return out;
  }

  /// Samples a user-authored list of per-key RGB24 [keyframes] at [timeSeconds].
  /// When [interpolate] is true, linearly blends between adjacent frames (wrapping).
  static Map<int, int> sampleKeyframeSequence({
    required List<Map<int, int>> keyframes,
    required double timeSeconds,
    double stepRateHz = 1.0,
    bool interpolate = true,
  }) {
    if (keyframes.isEmpty) return const {};
    if (keyframes.length == 1) return Map<int, int>.from(keyframes.first);

    final pos = (timeSeconds * stepRateHz).abs();
    final idxA = pos.floor() % keyframes.length;
    final idxB = (idxA + 1) % keyframes.length;
    final frac = interpolate ? (pos - pos.floor()) : 0.0;
    final frameA = keyframes[idxA];
    final frameB = keyframes[idxB];

    final out = <int, int>{};
    for (final k in K743Layout.keys) {
      if (k.isWheel) continue;
      final cA = frameA[k.matrixIndex] ?? 0x000000;
      if (frac <= 0.001) {
        out[k.matrixIndex] = cA;
      } else {
        final cB = frameB[k.matrixIndex] ?? 0x000000;
        out[k.matrixIndex] = _lerpRgb24(cA, cB, frac);
      }
    }
    return out;
  }

  static int _lerpRgb24(int a, int b, double t) {
    final f = t.clamp(0.0, 1.0);
    final ar = (a >> 16) & 0xFF, ag = (a >> 8) & 0xFF, ab = a & 0xFF;
    final br = (b >> 16) & 0xFF, bg = (b >> 8) & 0xFF, bb = b & 0xFF;
    final r = (ar + (br - ar) * f).round().clamp(0, 255);
    final g = (ag + (bg - ag) * f).round().clamp(0, 255);
    final bl = (ab + (bb - ab) * f).round().clamp(0, 255);
    return (r << 16) | (g << 8) | bl;
  }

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
    if (hwMode == 0 || bright <= 0.0) {
      return {
        for (final k in K743Layout.keys)
          if (!k.isWheel) k.matrixIndex: 0x000000,
      };
    }

    if (hwMode == 21) {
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

    // Calibrated to match physical K743 firmware animation pacing across Speed 1..5
    final speedMul = 0.18 + speedLevel.clamp(0, 4) * 0.16;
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
      case 1: // Fixed On
        return isRainbow ? _hsvToRgb24((nx * 360) % 360, 1.0, 1.0) : baseColor;

      case 2: // Respire
        final phase = (math.sin(t * 2.4) * 0.5 + 0.5);
        final c = isRainbow
            ? paletteColors[(t / 2.6).floor() % paletteColors.length]
            : baseColor;
        return _scaleRgb(c, 0.08 + phase * 0.92);

      case 3: // Rainbow
        return _hsvToRgb24((t * 70) % 360, 1.0, 1.0);

      case 4: // Flash Away
        final rowMatch = (ny - ty).abs() < 0.08;
        final beamX = (triggerAge * 1.6) % 1.2;
        final dx = math.min(
          (nx - (tx + beamX)).abs(),
          (nx - (tx - beamX)).abs(),
        );
        final glow = rowMatch
            ? math.exp(-dx * 12.0) * math.exp(-triggerAge * 1.4)
            : 0.0;
        final c = isRainbow
            ? _hsvToRgb24((nx * 360 + t * 80) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.06 + glow * 0.94).clamp(0.0, 1.0));

      case 5: // Raindrops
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

      case 7: // Ripples Shining
        final dist = math.sqrt(math.pow(nx - tx, 2) + math.pow(ny - ty, 2));
        final radius = triggerAge * 0.85;
        final ring = math.exp(-math.pow((dist - radius) * 7.5, 2));
        final c = isRainbow
            ? _hsvToRgb24((dist * 420 - t * 120) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.08 + ring * 0.92).clamp(0.0, 1.0));

      case 8: // Stars Twinkle
        final hash = ((keyIndex * 1103515245 + 12345) & 0xFFFF) / 65535.0;
        final v = math
            .pow((math.sin(t * 3.5 + hash * 20.0) * 0.5 + 0.5), 3)
            .toDouble();
        final c = isRainbow
            ? _hsvToRgb24((hash * 360 + t * 50) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.05 + v * 0.95).clamp(0.0, 1.0));

      case 10: // Retro Snake
        final head = (t * 14.0) % 84;
        var diff = (keyIndex - head) % 84;
        if (diff < 0) diff += 84;
        final v = diff < 12 ? (1.0 - diff / 12.0) : 0.06;
        final c = isRainbow
            ? _hsvToRgb24((keyIndex * 9 + t * 80) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, v.clamp(0.0, 1.0));

      case 11: // Neon Stream
        final pos = (nx * 0.85 + ny * 0.35 - t * 0.55);
        if (isRainbow) {
          return _hsvToRgb24(((pos * 360) % 360 + 360) % 360, 1.0, 1.0);
        }
        final v = math.sin(pos * math.pi * 2) * 0.5 + 0.5;
        return _scaleRgb(baseColor, 0.18 + v * 0.82);

      case 12: // Reaction
        final dist = math.sqrt(math.pow(nx - tx, 2) + math.pow(ny - ty, 2));
        final hit = dist < 0.09 ? math.exp(-triggerAge * 2.2) : 0.0;
        final c = isRainbow
            ? _hsvToRgb24((keyIndex * 29 + t * 90) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, hit.clamp(0.06, 1.0));

      case 13: // Sine Wave
        final waveY = 0.5 + math.sin(nx * math.pi * 2.5 - t * 3.0) * 0.32;
        final v = math.exp(-math.pow((ny - waveY) * 5.0, 2));
        final c = isRainbow
            ? _hsvToRgb24((nx * 300 + t * 90) % 360, 1.0, 1.0)
            : baseColor;
        return _scaleRgb(c, (0.1 + v * 0.9).clamp(0.0, 1.0));

      case 15: // Rotating Windmill
        final angle = math.atan2(ny - 0.5, nx - 0.5);
        final deg = ((angle / math.pi) * 180 + t * 160) % 360;
        return _hsvToRgb24((deg + 360) % 360, 1.0, 1.0);

      case 16: // Colorful Waterfall
        final hue = (((ny * 360 - t * 140) % 360) + 360) % 360;
        return _hsvToRgb24(hue, 1.0, 1.0);

      case 17: // Blossoming
        final r = math.sqrt(math.pow(nx - 0.5, 2) + math.pow(ny - 0.5, 2));
        final hue = (((r * 380 - t * 140) % 360) + 360) % 360;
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
