import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

/// Central circular HUD element that animates when Jarvis is listening.
class HudListeningRing extends StatefulWidget {
  final bool active;
  final double size;

  const HudListeningRing({super.key, required this.active, this.size = 220});

  @override
  State<HudListeningRing> createState() => _HudListeningRingState();
}

class _HudListeningRingState extends State<HudListeningRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _HudRingPainter(
              progress: _controller.value,
              active: widget.active,
            ),
          );
        },
      ),
    );
  }
}

class _HudRingPainter extends CustomPainter {
  final double progress;
  final bool active;

  _HudRingPainter({required this.progress, required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final color = active ? HudColors.accentBright : HudColors.accentDim;
    final baseOpacity = active ? 0.9 : 0.35;

    // Outer glow ring
    final glowPaint = Paint()
      ..color = color.withValues(alpha: baseOpacity * 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 10 : 4
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
    canvas.drawCircle(center, radius - 6, glowPaint);

    // Static thin ring
    final ringPaint = Paint()
      ..color = color.withValues(alpha: baseOpacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(center, radius - 6, ringPaint);
    canvas.drawCircle(center, radius - 22, ringPaint..strokeWidth = 1);

    // Rotating arc segments
    final arcPaint = Paint()
      ..color = color.withValues(alpha: active ? 0.95 : 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 3 : 1.5
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius - 14);
    for (int i = 0; i < 3; i++) {
      final start = (progress * 2 * pi) + (i * (2 * pi / 3));
      canvas.drawArc(rect, start, pi / 4, false, arcPaint);
    }

    // Tick marks
    final tickPaint = Paint()
      ..color = color.withValues(alpha: baseOpacity * 0.7)
      ..strokeWidth = 1.2;
    for (int i = 0; i < 36; i++) {
      final angle = (i / 36) * 2 * pi;
      final outer = Offset(
        center.dx + (radius - 2) * cos(angle),
        center.dy + (radius - 2) * sin(angle),
      );
      final inner = Offset(
        center.dx + (radius - (i % 3 == 0 ? 12 : 7)) * cos(angle),
        center.dy + (radius - (i % 3 == 0 ? 12 : 7)) * sin(angle),
      );
      canvas.drawLine(inner, outer, tickPaint);
    }

    // Core
    final corePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: active ? 0.9 : 0.25),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius - 40));
    canvas.drawCircle(center, radius - 40, corePaint);
  }

  @override
  bool shouldRepaint(covariant _HudRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.active != active;
}
