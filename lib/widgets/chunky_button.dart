import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';

enum ChunkyStyle { filled, outline, plain }

class ChunkyButton extends StatefulWidget {
  const ChunkyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = ChunkyStyle.filled,
    this.color,
    this.lipColor,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final ChunkyStyle style;
  final Color? color;
  final Color? lipColor;
  final bool loading;
  final IconData? icon;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  static const _lip = 4.0;
  bool _down = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  void _set(bool value) {
    if (_down != value) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    final disabledFill = CupertinoColors.systemGrey5.resolveFrom(context);
    final disabledText = CupertinoColors.systemGrey.resolveFrom(context);

    late Color fill;
    late Color lip;
    late Color text;
    Color? border;

    switch (widget.style) {
      case ChunkyStyle.filled:
        fill = _enabled ? (widget.color ?? accent.color) : disabledFill;
        lip = _enabled
            ? (widget.lipColor ?? PrismAccent('', fill).lip)
            : CupertinoColors.systemGrey4.resolveFrom(context);
        text = _enabled ? onColor(fill) : disabledText;
      case ChunkyStyle.outline:
        fill = PrismColors.card.resolveFrom(context);
        lip = PrismColors.cardLip.resolveFrom(context);
        border = PrismColors.cardBorder.resolveFrom(context);
        text = _enabled ? (widget.color ?? accent.color) : disabledText;
      case ChunkyStyle.plain:
        fill = const Color(0x00000000);
        lip = const Color(0x00000000);
        text = _enabled ? (widget.color ?? accent.color) : disabledText;
    }

    final pressedOffset = _down && _enabled ? _lip : 0.0;

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => _set(true) : null,
        onTapCancel: () => _set(false),
        onTapUp: _enabled ? (_) => _set(false) : null,
        onTap: _enabled
            ? () {
                HapticFeedback.lightImpact();
                widget.onPressed!();
              }
            : null,
        child: SizedBox(
          height: 54 + _lip,
          child: Stack(
            children: [
              Positioned.fill(
                top: _lip,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: lip,
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 70),
                curve: Curves.easeOut,
                left: 0,
                right: 0,
                top: pressedOffset,
                height: 54,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(16),
                    border: border == null
                        ? null
                        : Border.all(color: border, width: 2),
                  ),
                  child: Center(child: _content(text)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(Color text) {
    if (widget.loading) {
      return CupertinoActivityIndicator(color: text);
    }
    final label = Text(
      widget.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: text,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: widget.icon == null
          ? label
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, color: text, size: 20),
                const SizedBox(width: 8),
                Flexible(child: label),
              ],
            ),
    );
  }
}
