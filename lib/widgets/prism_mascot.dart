import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/palette.dart';

enum MascotMood { happy, excited, curious, sad, wink, love, cool }

class PrismMascot extends StatefulWidget {
  const PrismMascot({
    super.key,
    required this.color,
    this.size = 120,
    this.mood = MascotMood.happy,
    this.beam = false,
    this.bounce = true,
  });

  final Color color;
  final double size;
  final MascotMood mood;
  final bool beam;
  final bool bounce;

  @override
  State<PrismMascot> createState() => _PrismMascotState();
}

class _PrismMascotState extends State<PrismMascot>
    with TickerProviderStateMixin {
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
  );
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  Timer? _blinkTimer;
  final _random = math.Random();

  @override
  void initState() {
    super.initState();
    _scheduleBlink();
  }

  @override
  void didUpdateWidget(covariant PrismMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood && widget.mood == MascotMood.excited) {
      _hop.forward(from: 0);
    }
  }

  void _scheduleBlink() {
    _blinkTimer = Timer(
      Duration(milliseconds: 2200 + _random.nextInt(2600)),
      () async {
        if (!mounted) return;
        await _blink.forward(from: 0);
        if (!mounted) return;
        await _blink.reverse();
        if (mounted) _scheduleBlink();
      },
    );
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _idle.dispose();
    _blink.dispose();
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return ExcludeSemantics(
      child: SizedBox(
        width: widget.size * (widget.beam ? 1.9 : 1),
        height: widget.size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_idle, _blink, _hop]),
          builder: (context, _) {
            final t = _idle.value;
            final bob = widget.bounce && !reduceMotion
                ? math.sin(t * math.pi * 2) * widget.size * 0.03
                : 0.0;
            final hop = math.sin(_hop.value * math.pi) * widget.size * 0.16;
            return CustomPaint(
              painter: _MascotPainter(
                color: widget.color,
                mood: widget.mood,
                blink: _blink.value,
                lift: bob + hop,
                squash: 1 - math.sin(_hop.value * math.pi * 2).abs() * 0.04,
                beam: widget.beam,
                shimmer: t,
                bodyWidth: widget.size,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter({
    required this.color,
    required this.mood,
    required this.blink,
    required this.lift,
    required this.squash,
    required this.beam,
    required this.shimmer,
    required this.bodyWidth,
  });

  final Color color;
  final MascotMood mood;
  final double blink;
  final double lift;
  final double squash;
  final bool beam;
  final double shimmer;
  final double bodyWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final s = bodyWidth;
    final shadowPaint = Paint()
      ..color = const Color(0x22000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final shadowScale = 1 - (lift.abs() / s) * 1.2;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s / 2, s * 0.95),
        width: s * 0.62 * shadowScale,
        height: s * 0.07,
      ),
      shadowPaint,
    );

    canvas.save();
    canvas.translate(0, -lift);
    canvas.translate(s / 2, s * 0.9);
    canvas.scale(1 / squash, squash);
    canvas.translate(-s / 2, -s * 0.9);

    final top = Offset(s * 0.5, s * 0.08);
    final left = Offset(s * 0.08, s * 0.88);
    final right = Offset(s * 0.92, s * 0.88);

    if (beam) _paintBeam(canvas, s, Offset(s * 0.78, s * 0.52));

    final body = _roundedTriangle(top, left, right, s * 0.12);
    final hsl = HSLColor.fromColor(color);
    final light = hsl
        .withLightness((hsl.lightness + 0.16).clamp(0.0, 1.0))
        .toColor();
    final dark = hsl
        .withLightness((hsl.lightness - 0.14).clamp(0.0, 1.0))
        .toColor();

    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, color, dark],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromLTWH(0, 0, s, s)),
    );

    final facet = Path()
      ..moveTo(s * 0.5, s * 0.2)
      ..lineTo(s * 0.24, s * 0.78)
      ..lineTo(s * 0.4, s * 0.78)
      ..close();
    canvas.drawPath(
      facet,
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.22),
    );

    final cheek = Paint()
      ..color = const Color(0xFFFF6B8B).withValues(alpha: 0.5);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s * 0.33, s * 0.7),
        width: s * 0.1,
        height: s * 0.06,
      ),
      cheek,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s * 0.67, s * 0.7),
        width: s * 0.1,
        height: s * 0.06,
      ),
      cheek,
    );

    if (mood == MascotMood.cool) {
      _paintGlasses(canvas, s);
    } else {
      _paintEye(canvas, Offset(s * 0.39, s * 0.57), s, right: false);
      _paintEye(canvas, Offset(s * 0.61, s * 0.57), s, right: true);
    }
    _paintMouth(canvas, Offset(s * 0.5, s * 0.72), s);

    canvas.restore();
  }

  void _paintBeam(Canvas canvas, double s, Offset origin) {
    final spread = s * 0.5;
    final length = s * 0.95;
    final colors = PrismColors.spectrum;
    for (var i = 0; i < colors.length; i++) {
      final a = (i / (colors.length - 1)) - 0.5;
      final wobble = math.sin((shimmer + i * 0.12) * math.pi * 2) * s * 0.01;
      final end = Offset(origin.dx + length, origin.dy + a * spread + wobble);
      final next = Offset(
        origin.dx + length,
        origin.dy + (a + 1 / (colors.length - 1)) * spread + wobble,
      );
      final ray = Path()
        ..moveTo(origin.dx, origin.dy)
        ..lineTo(end.dx, end.dy)
        ..lineTo(next.dx, next.dy)
        ..close();
      canvas.drawPath(
        ray,
        Paint()
          ..shader = LinearGradient(
            colors: [
              colors[i].withValues(alpha: 0.0),
              colors[i].withValues(alpha: 0.85),
            ],
          ).createShader(Rect.fromPoints(origin, end)),
      );
    }
  }

  Color get _ink => color.computeLuminance() < 0.08
      ? const Color(0xFFF2F2F7)
      : const Color(0xFF1C1C1E);

  void _paintGlasses(Canvas canvas, double s) {
    final lens = Paint()..color = const Color(0xFF0B0B0D);
    for (final cx in [s * 0.39, s * 0.61]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, s * 0.57),
            width: s * 0.17,
            height: s * 0.11,
          ),
          Radius.circular(s * 0.035),
        ),
        lens,
      );
    }
    canvas.drawLine(
      Offset(s * 0.47, s * 0.555),
      Offset(s * 0.53, s * 0.555),
      Paint()
        ..color = const Color(0xFF0B0B0D)
        ..strokeWidth = s * 0.02
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(s * 0.35, s * 0.545),
          width: s * 0.045,
          height: s * 0.018,
        ),
        Radius.circular(s * 0.01),
      ),
      Paint()..color = const Color(0x99FFFFFF),
    );
  }

  void _paintHeart(Canvas canvas, Offset c, double size) {
    final path = Path();
    for (var i = 0; i <= 64; i++) {
      final t = 2 * math.pi * i / 64;
      final x = 16 * math.pow(math.sin(t), 3);
      final y =
          13 * math.cos(t) -
          5 * math.cos(2 * t) -
          2 * math.cos(3 * t) -
          math.cos(4 * t);
      final p = Offset(c.dx + x * size / 34, c.dy - y * size / 34);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFFF2D55));
    canvas.drawCircle(
      Offset(c.dx - size * 0.18, c.dy - size * 0.12),
      size * 0.07,
      Paint()..color = const Color(0xCCFFFFFF),
    );
  }

  void _paintEye(Canvas canvas, Offset c, double s, {required bool right}) {
    if (mood == MascotMood.love) {
      _paintHeart(canvas, c, s * 0.15);
      return;
    }
    final closed =
        mood == MascotMood.excited || (mood == MascotMood.wink && right);
    final openness = closed ? 1.0 : 1 - blink;
    final w = s * 0.13;
    final h = s * 0.15 * openness.clamp(0.08, 1.0);
    if (closed) {
      final p = Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.035
        ..strokeCap = StrokeCap.round;
      final path = Path()
        ..moveTo(c.dx - w * 0.45, c.dy + h * 0.12)
        ..quadraticBezierTo(
          c.dx,
          c.dy - h * 0.55,
          c.dx + w * 0.45,
          c.dy + h * 0.12,
        );
      canvas.drawPath(path, p);
      return;
    }
    canvas.drawOval(
      Rect.fromCenter(center: c, width: w, height: h),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    if (color.computeLuminance() > 0.6) {
      canvas.drawOval(
        Rect.fromCenter(center: c, width: w, height: h),
        Paint()
          ..color = const Color(0x331C1C1E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.008,
      );
    }
    if (openness < 0.25) return;
    final look = mood == MascotMood.curious
        ? Offset(s * 0.015, -s * 0.012)
        : Offset.zero;
    canvas.drawOval(
      Rect.fromCenter(
        center: c + look + Offset(0, h * 0.08),
        width: w * 0.58,
        height: h * 0.62,
      ),
      Paint()..color = const Color(0xFF1C1C1E),
    );
    canvas.drawCircle(
      c + look + Offset(-w * 0.1, -h * 0.08),
      w * 0.1,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  void _paintMouth(Canvas canvas, Offset c, double s) {
    final stroke = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.03
      ..strokeCap = StrokeCap.round;
    switch (mood) {
      case MascotMood.happy || MascotMood.wink || MascotMood.love:
        final path = Path()
          ..moveTo(c.dx - s * 0.06, c.dy)
          ..quadraticBezierTo(c.dx, c.dy + s * 0.06, c.dx + s * 0.06, c.dy);
        canvas.drawPath(path, stroke);
      case MascotMood.excited:
        final path = Path()
          ..moveTo(c.dx - s * 0.08, c.dy - s * 0.01)
          ..quadraticBezierTo(
            c.dx,
            c.dy + s * 0.12,
            c.dx + s * 0.08,
            c.dy - s * 0.01,
          )
          ..close();
        canvas.drawPath(path, Paint()..color = _ink);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(c.dx, c.dy + s * 0.04),
            width: s * 0.07,
            height: s * 0.035,
          ),
          Paint()..color = const Color(0xFFFF6B8B),
        );
      case MascotMood.curious:
        canvas.drawCircle(
          Offset(c.dx + s * 0.01, c.dy + s * 0.015),
          s * 0.025,
          Paint()..color = _ink,
        );
      case MascotMood.cool:
        final path = Path()
          ..moveTo(c.dx - s * 0.04, c.dy + s * 0.01)
          ..quadraticBezierTo(
            c.dx + s * 0.02,
            c.dy + s * 0.05,
            c.dx + s * 0.07,
            c.dy - s * 0.01,
          );
        canvas.drawPath(path, stroke);
      case MascotMood.sad:
        final path = Path()
          ..moveTo(c.dx - s * 0.05, c.dy + s * 0.035)
          ..quadraticBezierTo(
            c.dx,
            c.dy - s * 0.015,
            c.dx + s * 0.05,
            c.dy + s * 0.035,
          );
        canvas.drawPath(path, stroke);
    }
  }

  Path _roundedTriangle(Offset a, Offset b, Offset c, double r) {
    Offset toward(Offset from, Offset to, double d) {
      final v = to - from;
      return from + v / v.distance * d;
    }

    final path = Path();
    final ab = toward(a, b, r);
    final ac = toward(a, c, r);
    final ba = toward(b, a, r);
    final bc = toward(b, c, r);
    final cb = toward(c, b, r);
    final ca = toward(c, a, r);
    path.moveTo(ac.dx, ac.dy);
    path.quadraticBezierTo(a.dx, a.dy, ab.dx, ab.dy);
    path.lineTo(ba.dx, ba.dy);
    path.quadraticBezierTo(b.dx, b.dy, bc.dx, bc.dy);
    path.lineTo(cb.dx, cb.dy);
    path.quadraticBezierTo(c.dx, c.dy, ca.dx, ca.dy);
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _MascotPainter old) =>
      old.color != color ||
      old.mood != mood ||
      old.blink != blink ||
      old.lift != lift ||
      old.squash != squash ||
      old.beam != beam ||
      old.shimmer != shimmer;
}
