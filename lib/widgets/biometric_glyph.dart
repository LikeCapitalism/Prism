import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../services/app_lock.dart';

class BiometricGlyph extends StatelessWidget {
  const BiometricGlyph({
    super.key,
    required this.kind,
    required this.color,
    this.size = 64,
  });

  final BiometricKind kind;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: kind == BiometricKind.fingerprint
          ? _FingerprintPainter(color)
          : _FacePainter(color),
    );
  }
}

class _FacePainter extends CustomPainter {
  _FacePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.06
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final c = s * 0.28;
    final r = s * 0.12;
    final m = s * 0.06;
    void corner(Offset a, Offset b, Offset cc) {
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(cc.dx, cc.dy)
          ..lineTo(b.dx, b.dy),
        p,
      );
    }

    corner(Offset(m, m + c), Offset(m + c, m), Offset(m, m));
    corner(Offset(s - m - c, m), Offset(s - m, m + c), Offset(s - m, m));
    corner(Offset(m, s - m - c), Offset(m + c, s - m), Offset(m, s - m));
    corner(
      Offset(s - m - c, s - m),
      Offset(s - m, s - m - c),
      Offset(s - m, s - m),
    );
    canvas.drawLine(Offset(s * 0.36, s * 0.36), Offset(s * 0.36, s * 0.44), p);
    canvas.drawLine(Offset(s * 0.64, s * 0.36), Offset(s * 0.64, s * 0.44), p);
    canvas.drawPath(
      Path()
        ..moveTo(s * 0.5, s * 0.38)
        ..lineTo(s * 0.5, s * 0.55)
        ..lineTo(s * 0.45, s * 0.55),
      p,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(s * 0.5, s * 0.54), radius: r * 1.4),
      math.pi * 0.2,
      math.pi * 0.6,
      false,
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _FacePainter old) => old.color != color;
}

class _FingerprintPainter extends CustomPainter {
  _FingerprintPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.05
      ..strokeCap = StrokeCap.round;
    final center = Offset(s * 0.5, s * 0.55);
    for (var i = 0; i < 5; i++) {
      final radius = s * (0.08 + i * 0.085);
      final start = math.pi * (1.05 + i * 0.03);
      final sweep = math.pi * (0.9 + (i.isEven ? 0.25 : 0.05));
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        p,
      );
    }
    canvas.drawLine(
      Offset(center.dx, center.dy - s * 0.02),
      Offset(center.dx, center.dy + s * 0.2),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _FingerprintPainter old) => old.color != color;
}
