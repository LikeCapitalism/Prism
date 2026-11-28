import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/palette.dart';

class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key, this.count = 90});

  final int count;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  late final List<_Piece> _pieces;

  @override
  void initState() {
    super.initState();
    final random = math.Random();
    _pieces = List.generate(widget.count, (i) {
      final angle = -math.pi / 2 + (random.nextDouble() - 0.5) * math.pi * 0.9;
      return _Piece(
        color: PrismColors.spectrum[i % PrismColors.spectrum.length],
        angle: angle,
        speed: 0.55 + random.nextDouble() * 0.7,
        spin: (random.nextDouble() - 0.5) * 14,
        size: 6 + random.nextDouble() * 6,
        round: random.nextBool(),
        drift: (random.nextDouble() - 0.5) * 0.3,
      );
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _ConfettiPainter(_pieces, _controller.value),
        ),
      ),
    );
  }
}

class _Piece {
  _Piece({
    required this.color,
    required this.angle,
    required this.speed,
    required this.spin,
    required this.size,
    required this.round,
    required this.drift,
  });

  final Color color;
  final double angle;
  final double speed;
  final double spin;
  final double size;
  final bool round;
  final double drift;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.t);

  final List<_Piece> pieces;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height * 0.42);
    final reach = size.shortestSide * 0.9;
    for (final piece in pieces) {
      final velocity =
          Offset(math.cos(piece.angle), math.sin(piece.angle)) *
          piece.speed *
          reach;
      final gravity = Offset(piece.drift * reach, reach * 1.25) * t * t;
      final position = origin + velocity * t + gravity;
      final opacity = (1 - t).clamp(0.0, 1.0);
      final paint = Paint()..color = piece.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(position.dx, position.dy);
      canvas.rotate(piece.spin * t);
      if (piece.round) {
        canvas.drawCircle(Offset.zero, piece.size / 2, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: piece.size,
              height: piece.size * 0.45,
            ),
            const Radius.circular(1.5),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.t != t;
}
