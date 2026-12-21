import 'package:material_ui/material_ui.dart';

import '../../protocol/k743_layout.dart';

class KeyboardCanvas extends StatelessWidget {
  const KeyboardCanvas({
    super.key,
    this.onKeyTap,
    this.keyColors,
    this.selectedKeyNum,
    this.subtitleForKey,
    this.onKeyDragEnter,
    this.semanticLabel,
  });

  final ValueChanged<K743KeyDef>? onKeyTap;
  final ValueChanged<K743KeyDef>? onKeyDragEnter;
  final Map<int, int>? keyColors;
  final int? selectedKeyNum;
  final String? Function(K743KeyDef key)? subtitleForKey;
  final String? semanticLabel;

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
    final isInteractive = onKeyTap != null;
    final stack = Stack(
      children: [
        // Mini TFT bezel indicator next to the knob
        Positioned(
          left: 604,
          top: 22,
          width: 48,
          height: 36,
          child: ExcludeSemantics(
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
        ),
        for (final k in K743Layout.keys) _buildKeyCap(k, isInteractive),
      ],
    );

    final keyboardBox = SizedBox(
      width: K743Layout.canvasWidth,
      height: K743Layout.canvasHeight,
      child: GestureDetector(
        onPanUpdate: onKeyDragEnter == null
            ? null
            : (details) {
                final hit = _hitTest(details.localPosition);
                if (hit != null) onKeyDragEnter!(hit);
              },
        child: isInteractive ? FocusTraversalGroup(child: stack) : stack,
      ),
    );

    final content = LayoutBuilder(
      builder: (context, constraints) {
        final fitted = FittedBox(fit: BoxFit.contain, child: keyboardBox);
        if (constraints.maxWidth.isFinite && constraints.maxWidth < 520) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: 620, child: fitted),
          );
        }
        return fitted;
      },
    );

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF10141B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF262D3A)),
      ),
      padding: const EdgeInsets.all(12),
      child: isInteractive
          ? (semanticLabel != null
                ? Semantics(
                    container: true,
                    label: semanticLabel,
                    child: content,
                  )
                : content)
          : Semantics(
              container: true,
              image: true,
              label: semanticLabel ?? 'Keyboard lighting preview',
              excludeSemantics: true,
              child: content,
            ),
    );
  }

  Widget _buildKeyCap(K743KeyDef k, bool isInteractive) {
    final rgb = keyColors?[k.matrixIndex];
    final keyColor = rgb != null ? Color(0xFF000000 | rgb) : null;
    final isSelected = selectedKeyNum == k.keyNum;
    final sub = subtitleForKey?.call(k);

    final bgColor = keyColor != null
        ? Color.lerp(const Color(0xFF1A202B), keyColor, 0.22)!
        : const Color(0xFF1A202B);

    final borderColor = isSelected
        ? const Color(0xFFFF8A80)
        : (keyColor ?? const Color(0xFF333C4D));

    final decoration = BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(k.isWheel ? 18 : 5),
      border: Border.all(color: borderColor, width: isSelected ? 2.0 : 1.2),
      boxShadow: keyColor != null && (rgb! & 0xFFFFFF) != 0
          ? [BoxShadow(color: keyColor.withValues(alpha: 0.35), blurRadius: 6)]
          : null,
    );

    final keyContents = Padding(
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
                color: Color(0xFFB2DFDB),
                height: 1.05,
              ),
            ),
        ],
      ),
    );

    String? semanticValue;
    if (sub != null && sub.isNotEmpty && sub != k.label) {
      semanticValue = sub;
    } else if (rgb != null) {
      final hex = (rgb & 0xFFFFFF)
          .toRadixString(16)
          .padLeft(6, '0')
          .toUpperCase();
      semanticValue = '#$hex';
    }

    return Positioned(
      left: k.x1,
      top: k.y1,
      width: k.width,
      height: k.height,
      child: isInteractive
          ? _InteractiveKeyCap(
              keyDef: k,
              isSelected: isSelected,
              semanticValue: semanticValue,
              decoration: decoration,
              onTap: () => onKeyTap!(k),
              child: keyContents,
            )
          : Container(decoration: decoration, child: keyContents),
    );
  }
}

class _InteractiveKeyCap extends StatefulWidget {
  const _InteractiveKeyCap({
    required this.keyDef,
    required this.isSelected,
    required this.semanticValue,
    required this.decoration,
    required this.onTap,
    required this.child,
  });

  final K743KeyDef keyDef;
  final bool isSelected;
  final String? semanticValue;
  final BoxDecoration decoration;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_InteractiveKeyCap> createState() => _InteractiveKeyCapState();
}

class _InteractiveKeyCapState extends State<_InteractiveKeyCap> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.keyDef.isWheel ? 18 : 5);
    final boxDecoration = _focused
        ? widget.decoration.copyWith(
            border: Border.all(color: const Color(0xFF4DD0E1), width: 2.5),
          )
        : widget.decoration;

    return Semantics(
      button: true,
      selected: widget.isSelected,
      label: 'Key ${widget.keyDef.label}',
      value: widget.semanticValue,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onTap,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          child: Ink(decoration: boxDecoration, child: widget.child),
        ),
      ),
    );
  }
}
