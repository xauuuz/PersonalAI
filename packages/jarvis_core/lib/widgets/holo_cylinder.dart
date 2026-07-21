import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

/// A rotating holographic cylinder - horizontal ellipse rings stacked
/// vertically with a slow shimmer band sweeping up/down, cyan/wireframe.
/// Same from-scratch CustomPainter approach as ReactorCore, just a
/// different shape for Build's "creator mode."
class HoloCylinder extends StatefulWidget {
  final double width;
  final double height;

  const HoloCylinder({super.key, this.width = 200, this.height = 260});

  @override
  State<HoloCylinder> createState() => _HoloCylinderState();
}

class _HoloCylinderState extends State<HoloCylinder> with SingleTickerProviderStateMixin {
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _loop,
        builder: (context, _) => CustomPaint(painter: _HoloCylinderPainter(t: _loop.value)),
      ),
    );
  }
}

class _HoloCylinderPainter extends CustomPainter {
  final double t;
  _HoloCylinderPainter({required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final radiusX = size.width * 0.42;
    final radiusY = size.height * 0.06;
    const ringCount = 9;
    final spacing = size.height * 0.75 / (ringCount - 1);
    final top = size.height * 0.1;

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final vertPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = HudColors.accentDim.withValues(alpha: 0.35);

    // Vertical wireframe struts.
    for (int i = 0; i < 8; i++) {
      final angle = (i / 8) * 2 * pi + t * 2 * pi * 0.15;
      final dx = radiusX * cos(angle) * 0.98;
      canvas.drawLine(
        Offset(cx + dx, top),
        Offset(cx + dx, top + spacing * (ringCount - 1)),
        vertPaint,
      );
    }

    for (int i = 0; i < ringCount; i++) {
      final y = top + spacing * i;
      final alpha = 0.35 + 0.25 * sin((i / ringCount) * pi);
      ringPaint.color = HudColors.accent.withValues(alpha: alpha);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, y), width: radiusX * 2, height: radiusY * 2),
        ringPaint,
      );
    }

    // Shimmer scan band sweeping the cylinder's height.
    final shimmerY = top + (spacing * (ringCount - 1)) * ((sin(t * 2 * pi) + 1) / 2);
    final shimmerPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          HudColors.accentBright.withValues(alpha: 0),
          HudColors.accentBright.withValues(alpha: 0.55),
          HudColors.accentBright.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(0, shimmerY - 14, size.width, 28));
    canvas.drawRect(Rect.fromLTWH(cx - radiusX, shimmerY - 14, radiusX * 2, 28), shimmerPaint);

    // Top/bottom cap glow.
    final capGlow = Paint()
      ..color = HudColors.accentBright.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, top), width: radiusX * 2, height: radiusY * 2),
      capGlow,
    );
  }

  @override
  bool shouldRepaint(covariant _HoloCylinderPainter oldDelegate) => oldDelegate.t != t;
}
