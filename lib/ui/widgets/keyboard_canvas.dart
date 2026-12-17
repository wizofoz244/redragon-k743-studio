import 'package:material_ui/material_ui.dart';

import '../../protocol/k743_layout.dart';

class KeyboardCanvas extends StatelessWidget {
  const KeyboardCanvas({
    super.key,
    required this.onKeyTap,
    this.keyColors,
    this.selectedKeyNum,
    this.subtitleForKey,
    this.onKeyDragEnter,
  });

  final ValueChanged<K743KeyDef> onKeyTap;
  final ValueChanged<K743KeyDef>? onKeyDragEnter;
  final Map<int, int>? keyColors;
  final int? selectedKeyNum;
  final String? Function(K743KeyDef key)? subtitleForKey;

  K743KeyDef? _hitTest(Offset localPos) {
    for (final k in K743Layout.keys) {
      if (localPos.dx >= k.x1 &&
          localPos.dx <= k.x2 &&
          localPos.dy >= k.y1 &&
          localPos.dy <= k.y2) {
        return k;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF10141B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF262D3A)),
      ),
      padding: const EdgeInsets.all(12),
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: K743Layout.canvasWidth,
          height: K743Layout.canvasHeight,
          child: GestureDetector(
            onPanUpdate: onKeyDragEnter == null
                ? null
                : (details) {
                    final hit = _hitTest(details.localPosition);
                    if (hit != null) onKeyDragEnter!(hit);
                  },
            child: Stack(
              children: [
                // Mini TFT bezel indicator next to the knob
                Positioned(
                  left: 604,
                  top: 22,
                  width: 48,
                  height: 36,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0D12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF344155)),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'TFT',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64B5F6),
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ),
                for (final k in K743Layout.keys) _buildKeyCap(k),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeyCap(K743KeyDef k) {
    final rgb = keyColors?[k.matrixIndex];
    final keyColor = rgb != null ? Color(0xFF000000 | rgb) : null;
    final isSelected = selectedKeyNum == k.keyNum;
    final sub = subtitleForKey?.call(k);

    final bgColor = keyColor != null
        ? Color.lerp(const Color(0xFF1A202B), keyColor, 0.35)!
        : const Color(0xFF1A202B);

    final borderColor = isSelected
        ? const Color(0xFFE53935)
        : (keyColor ?? const Color(0xFF333C4D));

    return Positioned(
      left: k.x1,
      top: k.y1,
      width: k.width,
      height: k.height,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(k.isWheel ? 18 : 5),
          onTap: () => onKeyTap(k),
          child: Container(
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(k.isWheel ? 18 : 5),
              border: Border.all(
                color: borderColor,
                width: isSelected ? 2.0 : 1.2,
              ),
              boxShadow: keyColor != null && (rgb! & 0xFFFFFF) != 0
                  ? [
                      BoxShadow(
                        color: keyColor.withValues(alpha: 0.35),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  k.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    height: 1.05,
                  ),
                ),
                if (sub != null && sub.isNotEmpty && sub != k.label)
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 7.0,
                      color: Color(0xFF80CBC4),
                      height: 1.05,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
