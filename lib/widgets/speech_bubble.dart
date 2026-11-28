import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/palette.dart';

class SpeechBubble extends StatelessWidget {
  const SpeechBubble({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final border = PrismColors.cardBorder.resolveFrom(context);
    final fill = PrismColors.card.resolveFrom(context);
    return CustomPaint(
      painter: _BubblePainter(fill: fill, border: border),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(26, 14, 16, 14),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: Text(
            text,
            key: ValueKey(text),
            style: TextStyle(
              fontSize: 17,
              height: 1.3,
              fontWeight: FontWeight.w500,
              color: CupertinoColors.label.resolveFrom(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter({required this.fill, required this.border});

  final Color fill;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    const tail = 10.0;
    final rect = RRect.fromLTRBR(
      tail,
      0,
      size.width,
      size.height,
      const Radius.circular(16),
    );
    final mid = (size.height / 2).clamp(18.0, 30.0);
    final path = Path()
      ..addRRect(rect)
      ..moveTo(tail + 1, mid - 9)
      ..lineTo(0, mid)
      ..lineTo(tail + 1, mid + 9)
      ..close();
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawRect(
      Rect.fromLTWH(tail - 1, mid - 8, 4, 16),
      Paint()..color = fill,
    );
  }

  @override
  bool shouldRepaint(covariant _BubblePainter old) =>
      old.fill != fill || old.border != border;
}
