import 'dart:math';

import 'package:flutter/material.dart';

import '../models/core_state.dart';
import '../models/orbital_agent.dart';
import '../theme/hud_theme.dart';

/// The Command surface's hero element - an Iron-Man-style arc reactor at
/// the center, with 8-12 agent nodes drifting around it on independent
/// elliptical orbits, each connected back to the core by a pulsing cyan
/// line. Built from scratch with CustomPainter (not a reuse/restyle of the
/// old HudCircle widget) specifically so every layer - rings, scan line,
/// orbits, pulses, node labels - is drawn by hand for full control over the
/// reactor's own animation, rather than composed from Flutter's built-in
/// shape widgets.
///
/// The core's color IS its status - see [CoreState] - cyan/READY,
/// yellow/WORKING, green/APPLIED, red/ERROR. There is no separate status
/// badge anywhere on this widget by design.
class ReactorCore extends StatefulWidget {
  final CoreState coreState;
  final List<OrbitalAgent> agents;
  final double size;

  const ReactorCore({
    super.key,
    required this.coreState,
    required this.agents,
    this.size = 320,
  });

  @override
  State<ReactorCore> createState() => _ReactorCoreState();
}

class _ReactorCoreState extends State<ReactorCore> with SingleTickerProviderStateMixin {
  // One long looping clock (60s) - every visual element derives its own
  // phase from this by multiplying t by its own speed and wrapping with
  // % 1.0, rather than each layer running a separate AnimationController.
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  )..repeat();

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: widget.coreState.color),
        duration: const Duration(milliseconds: 500),
        builder: (context, animatedColor, _) {
          return AnimatedBuilder(
            animation: _loop,
            builder: (context, __) {
              return CustomPaint(
                painter: _ReactorPainter(
                  t: _loop.value,
                  coreColor: animatedColor ?? widget.coreState.color,
                  agents: widget.agents,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ReactorPainter extends CustomPainter {
  final double t;
  final Color coreColor;
  final List<OrbitalAgent> agents;

  _ReactorPainter({required this.t, required this.coreColor, required this.agents});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final coreRadius = size.width * 0.13;
    final orbitRadius = size.width * 0.40;

    _paintAmbientGlow(canvas, center, coreRadius);
    _paintOrbitGuides(canvas, center, orbitRadius);
    _paintConnectors(canvas, center, coreRadius, orbitRadius);
    _paintCoreRings(canvas, center, coreRadius);
    _paintScanLine(canvas, center, coreRadius);
    _paintCoreGlow(canvas, center, coreRadius);
    _paintCoreOrbitalDots(canvas, center, coreRadius);
    _paintAgentNodes(canvas, center, orbitRadius);
  }

  void _paintAmbientGlow(Canvas canvas, Offset center, double coreRadius) {
    final breathe = 0.75 + 0.25 * sin(t * 2 * pi * 3);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [coreColor.withValues(alpha: 0.22 * breathe), coreColor.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: center, radius: coreRadius * 5));
    canvas.drawCircle(center, coreRadius * 5, paint);
  }

  /// Faint ellipse outlines so each agent's own orbit path is legibly
  /// distinct, not just implied by the moving dot.
  void _paintOrbitGuides(Canvas canvas, Offset center, double orbitRadius) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = HudColors.accentDim.withValues(alpha: 0.14);
    for (final agent in agents) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(agent.tilt);
      final rect = Rect.fromCenter(
        center: Offset.zero,
        width: agent.semiMajorAxis * orbitRadius * 2,
        height: agent.semiMinorAxis * orbitRadius * 2,
      );
      canvas.drawOval(rect, paint);
      canvas.restore();
    }
  }

  /// Dim base line from core to each node, plus a bright pulse traveling
  /// outward along it - "cyan animated lines... pulsing outward."
  void _paintConnectors(Canvas canvas, Offset center, double coreRadius, double orbitRadius) {
    final basePaint = Paint()
      ..strokeWidth = 1.2
      ..color = HudColors.accent.withValues(alpha: 0.28);
    final pulsePaint = Paint()..color = HudColors.accentBright;

    for (final agent in agents) {
      final nodePos = agent.positionAt(t, center, orbitRadius);
      final dir = (nodePos - center);
      final dist = dir.distance;
      if (dist < 1) continue;
      final unit = dir / dist;
      final lineStart = center + unit * coreRadius;
      canvas.drawLine(lineStart, nodePos, basePaint);

      final pulseFrac = (t * agent.pulseSpeed + agent.pulsePhase) % 1.0;
      final pulsePos = Offset.lerp(lineStart, nodePos, pulseFrac)!;
      final pulseFade = (1 - (pulseFrac - 0.5).abs() * 2).clamp(0.15, 1.0);
      pulsePaint.color = HudColors.accentBright.withValues(alpha: 0.85 * pulseFade);
      canvas.drawCircle(pulsePos, 2.6, pulsePaint);
      // Short bright trail behind the pulse, fading toward the core.
      canvas.drawLine(
        Offset.lerp(lineStart, nodePos, (pulseFrac - 0.06).clamp(0.0, 1.0))!,
        pulsePos,
        Paint()
          ..strokeWidth = 1.6
          ..color = HudColors.accentBright.withValues(alpha: 0.5 * pulseFade),
      );
    }
  }

  /// Two concentric rings, rotating in opposite directions, with tick
  /// marks - the reactor's outer structural shell.
  void _paintCoreRings(Canvas canvas, Offset center, double coreRadius) {
    final outerR = coreRadius * 1.9;
    final innerR = coreRadius * 1.45;

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = coreColor.withValues(alpha: 0.55);
    canvas.drawCircle(center, outerR, ringPaint);
    canvas.drawCircle(center, innerR, ringPaint..color = coreColor.withValues(alpha: 0.35));

    final tickPaint = Paint()
      ..strokeWidth = 1.4
      ..color = coreColor.withValues(alpha: 0.7);
    final outerOffset = t * 2 * pi * 0.6;
    for (int i = 0; i < 24; i++) {
      final angle = (i / 24) * 2 * pi + outerOffset;
      final a = Offset(center.dx + outerR * cos(angle), center.dy + outerR * sin(angle));
      final b = Offset(
        center.dx + (outerR - (i % 3 == 0 ? 7 : 4)) * cos(angle),
        center.dy + (outerR - (i % 3 == 0 ? 7 : 4)) * sin(angle),
      );
      canvas.drawLine(a, b, tickPaint);
    }

    final innerOffset = -t * 2 * pi * 0.9;
    final dotPaint = Paint()..color = coreColor.withValues(alpha: 0.6);
    for (int i = 0; i < 10; i++) {
      final angle = (i / 10) * 2 * pi + innerOffset;
      canvas.drawCircle(
        Offset(center.dx + innerR * cos(angle), center.dy + innerR * sin(angle)),
        1.4,
        dotPaint,
      );
    }
  }

  /// Rotating radar-style sweep with a fading trail, crossing the rings -
  /// "scan line animation."
  void _paintScanLine(Canvas canvas, Offset center, double coreRadius) {
    final sweepAngle = t * 2 * pi * 15; // fast - roughly one sweep per 4s
    final reach = coreRadius * 2.1;
    const trailSteps = 14;
    for (int i = 0; i < trailSteps; i++) {
      final angle = sweepAngle - i * 0.05;
      final alpha = (1 - i / trailSteps) * 0.45;
      final paint = Paint()
        ..strokeWidth = 2
        ..color = coreColor.withValues(alpha: alpha)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        center,
        Offset(center.dx + reach * cos(angle), center.dy + reach * sin(angle)),
        paint,
      );
    }
  }

  /// The bright inner core itself - a soft pulsing glow blob in the current
  /// [coreColor], the single source of truth for the reactor's state.
  void _paintCoreGlow(Canvas canvas, Offset center, double coreRadius) {
    final breathe = 0.85 + 0.15 * sin(t * 2 * pi * 2.2);
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.9),
          coreColor.withValues(alpha: 0.9),
          coreColor.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.4, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: coreRadius * breathe));
    canvas.drawCircle(center, coreRadius * breathe, glow);
  }

  /// Small dots tightly orbiting the core itself (distinct from the outer
  /// agent nodes) - "orbital dots" as part of the reactor's own structure.
  void _paintCoreOrbitalDots(Canvas canvas, Offset center, double coreRadius) {
    final r = coreRadius * 1.15;
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.85);
    for (int i = 0; i < 3; i++) {
      final angle = t * 2 * pi * (1.6 + i * 0.3) + i * (2 * pi / 3);
      canvas.drawCircle(
        Offset(center.dx + r * cos(angle), center.dy + r * sin(angle)),
        2.2,
        paint,
      );
    }
  }

  /// Each agent as a labeled circle with a status dot - name below, dot at
  /// the node's upper-right, drifting along its own elliptical path.
  void _paintAgentNodes(Canvas canvas, Offset center, double orbitRadius) {
    const nodeRadius = 13.0;
    for (final agent in agents) {
      final pos = agent.positionAt(t, center, orbitRadius);

      final fill = Paint()..color = HudColors.surfaceElevated;
      final border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = HudColors.accent.withValues(alpha: 0.7);
      canvas.drawCircle(pos, nodeRadius, fill);
      canvas.drawCircle(pos, nodeRadius, border);

      final dotPos = pos + const Offset(nodeRadius * 0.72, -nodeRadius * 0.72);
      canvas.drawCircle(dotPos, 4, Paint()..color = agent.status.color);
      canvas.drawCircle(
        dotPos,
        4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = HudColors.surfaceElevated,
      );

      final label = agent.workflow.name.length > 14
          ? '${agent.workflow.name.substring(0, 13)}…'
          : agent.workflow.name;
      final tp = TextPainter(
        text: TextSpan(text: label, style: HudTextStyles.label.copyWith(fontSize: 8.5)),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: 70);
      tp.paint(canvas, pos + Offset(-tp.width / 2, nodeRadius + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _ReactorPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.coreColor != coreColor || oldDelegate.agents != agents;
}
