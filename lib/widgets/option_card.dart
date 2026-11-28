import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';

enum OptionTone { neutral, selected, correct, wrong }

class OptionCard extends StatefulWidget {
  const OptionCard({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.selected = false,
    this.tone,
    this.onTap,
    this.mono = false,
    this.dimmed = false,
    this.centered = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final bool selected;
  final OptionTone? tone;
  final VoidCallback? onTap;
  final bool mono;
  final bool dimmed;
  final bool centered;

  @override
  State<OptionCard> createState() => _OptionCardState();
}

class _OptionCardState extends State<OptionCard> {
  static const _lip = 3.0;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    final tone =
        widget.tone ??
        (widget.selected ? OptionTone.selected : OptionTone.neutral);

    final (Color border, Color fill, Color lip, Color title) = switch (tone) {
      OptionTone.neutral => (
        PrismColors.cardBorder.resolveFrom(context),
        PrismColors.card.resolveFrom(context),
        PrismColors.cardLip.resolveFrom(context),
        CupertinoColors.label.resolveFrom(context),
      ),
      OptionTone.selected => (
        accent.color,
        Color.alphaBlend(accent.soft, PrismColors.card.resolveFrom(context)),
        accent.color,
        accent.color,
      ),
      OptionTone.correct => (
        PrismColors.success,
        Color.alphaBlend(
          PrismColors.success.withValues(alpha: 0.08),
          PrismColors.card.resolveFrom(context),
        ),
        PrismColors.success.withValues(alpha: 0.55),
        CupertinoColors.label.resolveFrom(context),
      ),
      OptionTone.wrong => (
        PrismColors.danger,
        Color.alphaBlend(
          PrismColors.danger.withValues(alpha: 0.08),
          PrismColors.card.resolveFrom(context),
        ),
        PrismColors.danger.withValues(alpha: 0.55),
        CupertinoColors.label.resolveFrom(context),
      ),
    };

    final offset = _down && widget.onTap != null ? _lip : 0.0;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: widget.onTap == null
            ? null
            : (_) => setState(() => _down = false),
        onTap: widget.onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onTap!();
              },
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: widget.dimmed ? 0.35 : 1,
          child: Padding(
            padding: EdgeInsets.only(top: offset, bottom: _lip - offset),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: lip,
                    offset: Offset(0, _lip - offset),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Row(
                children: [
                  if (widget.leading != null) ...[
                    widget.leading!,
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: widget.centered
                          ? CrossAxisAlignment.center
                          : CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          style: TextStyle(
                            fontSize: widget.mono ? 18 : 17,
                            fontWeight: FontWeight.w600,
                            color: title,
                            fontFamily: widget.mono ? 'Menlo' : null,
                            fontFamilyFallback: widget.mono
                                ? const [
                                    'SF Mono',
                                    'Consolas',
                                    'DejaVu Sans Mono',
                                    'Roboto Mono',
                                    'monospace',
                                  ]
                                : null,
                            letterSpacing: widget.mono ? -0.2 : null,
                          ),
                        ),
                        if (widget.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            style: TextStyle(
                              fontSize: 14,
                              color: CupertinoColors.secondaryLabel.resolveFrom(
                                context,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.trailing != null) ...[
                    const SizedBox(width: 12),
                    widget.trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class OptionGlyph extends StatelessWidget {
  const OptionGlyph({super.key, required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 24),
    );
  }
}
