import 'dart:math';

import 'package:flutter/material.dart';

import '../models/hud_mode.dart';
import '../theme/hud_theme.dart';

/// The core HUD element - "the circle IS the interface." One widget, five
/// distinct animation characters driven by [mode]; [color] carries the
/// blue/yellow/red/green status (see JarvisController.statusHudColor).
///
/// [volume] is the real-time mic input level (0-1) during [HudMode.listening]
/// - see VoiceService.startListening's onSoundLevelChange plumbing. There's
/// no equivalent signal during [HudMode.speaking] (flutter_tts exposes no
/// amplitude callback), so that mode's waveform is a simulated speech-rhythm
/// envelope, not real audio - same honest-simulation approach as
/// TextFocusView's word-by-word reveal.
class HudCircle extends StatefulWidget {
  final HudMode mode;
  final Color color;
  final double size;
  final double volume;

  /// [onlineNodes] of [totalNodes] agents currently active - drives the
  /// permanent radiating dot layer (green = active, red = not); see
  /// JarvisController.onlineNodeCount/totalNodeCount.
  final int onlineNodes;
  final int totalNodes;

  const HudCircle({
    super.key,
    required this.mode,
    required this.color,
    this.size = 240,
    this.volume = 0,
    this.onlineNodes = 0,
    this.totalNodes = 0,
  });

  @override
  State<HudCircle> createState() => _HudCircleState();
}

class _HudCircleState extends State<HudCircle> with TickerProviderStateMixin {
  late final AnimationController _rotation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();

  late AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: _pulseDuration(widget.mode))
      ..repeat(reverse: true);
  }

  Duration _pulseDuration(HudMode mode) {
    switch (mode) {
      case HudMode.idle:
        return const Duration(milliseconds: 2600);
      case HudMode.working:
        return const Duration(milliseconds: 700);
      case HudMode.listening:
        return const Duration(milliseconds: 500);
      case HudMode.speaking:
        return const Duration(milliseconds: 380);
      case HudMode.error:
        return const Duration(milliseconds: 1400);
    }
  }

  double _speedMultiplier(HudMode mode) {
    switch (mode) {
      case HudMode.idle:
        return 1.0;
      case HudMode.working:
        return 2.6;
      case HudMode.listening:
        return 1.5;
      case HudMode.speaking:
        return 1.3;
      case HudMode.error:
        return 0.5;
    }
  }

  @override
  void didUpdateWidget(covariant HudCircle old) {
    super.didUpdateWidget(old);
    if (old.mode != widget.mode) {
      _pulse.dispose();
      _pulse = AnimationController(vsync: this, duration: _pulseDuration(widget.mode))
        ..repeat(reverse: true);
      setState(() {});
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expanded = widget.mode == HudMode.listening;
    return AnimatedScale(
      scale: expanded ? 1.08 : 1.0,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        // Smoothly cross-fades between status colors (blue/yellow/red/
        // green) instead of snapping instantly - item 7's "all color
        // transitions animated smoothly".
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: widget.color),
          duration: const Duration(milliseconds: 450),
          builder: (context, animatedColor, _) {
            return AnimatedBuilder(
              animation: Listenable.merge([_rotation, _pulse]),
              builder: (context, __) {
                return CustomPaint(
                  painter: _HudCirclePainter(
                    rotation: (_rotation.value * _speedMultiplier(widget.mode)) % 1.0,
                    pulse: _pulse.value,
                    mode: widget.mode,
                    color: animatedColor ?? widget.color,
                    volume: widget.volume.clamp(0.0, 1.0),
                    onlineNodes: widget.onlineNodes,
                    totalNodes: widget.totalNodes,
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _HudCirclePainter extends CustomPainter {
  final double rotation;
  final double pulse;
  final HudMode mode;
  final Color color;
  final double volume;
  final int onlineNodes;
  final int totalNodes;

  _HudCirclePainter({
    required this.rotation,
    required this.pulse,
    required this.mode,
    required this.color,
    required this.volume,
    this.onlineNodes = 0,
    this.totalNodes = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final active = mode != HudMode.idle;

    // "Bright/warm blue-white" for listening/speaking: blend white into the
    // base color rather than needing a separate color param for those two.
    final drawColor = switch (mode) {
      HudMode.listening => Color.lerp(color, Colors.white, 0.35)!,
      HudMode.speaking => Color.lerp(color, Colors.white, 0.2)!,
      _ => color,
    };

    // Permanent radar/node-map backdrop - the circle IS the network view now,
    // not just a mode indicator. Drawn first so the functional mode layers
    // (glow/rings/waveform/etc.) sit visually on top of it.
    _paintNodeLinks(canvas, center, radius, drawColor);

    _paintGlow(canvas, center, radius, drawColor, active);
    _paintRings(canvas, center, radius, drawColor, active);
    _paintTicks(canvas, center, radius, drawColor);
    _paintOrbitalDots(canvas, center, radius, drawColor);
    _paintArcs(canvas, center, radius, drawColor, active);

    if (mode == HudMode.listening || mode == HudMode.speaking) {
      _paintWaveform(canvas, center, radius, drawColor);
    }

    _paintCore(canvas, center, radius, drawColor, active);
  }

  /// Radiating lines out to small node markers - one per agent, the circle
  /// doubles as a miniature always-on view of the agent fleet (more agents,
  /// more dots), the same underlying data HudNodeMapScreen shows full-screen
  /// on long-press. Green = active/working, red = inactive/not working -
  /// not the current mode color, so a dot's meaning never gets muddled with
  /// the circle's own state. Capped at 10 dots regardless of [totalNodes]
  /// so a large fleet doesn't turn this into visual noise; the full count
  /// is still one long-press away in the real node map.
  void _paintNodeLinks(Canvas canvas, Offset center, double radius, Color c) {
    if (totalNodes <= 0) return;
    const displayCap = 10;
    final shown = min(totalNodes, displayCap);
    const goldenAngle = 2.399963; // ~137.5°, gives an even non-uniform scatter
    final linePaint = Paint()..strokeWidth = 1;
    final dotPaint = Paint();
    for (int i = 0; i < shown; i++) {
      final online = i < onlineNodes;
      final angle = i * goldenAngle;
      // Deterministic per-index jitter so dots land at varying distances
      // rather than a perfectly uniform ring, matching a scanned/organic feel.
      final reach = radius + 22 + 46 * ((sin(i * 12.9898) + 1) / 2);
      final start = Offset(center.dx + (radius - 8) * cos(angle), center.dy + (radius - 8) * sin(angle));
      final end = Offset(center.dx + reach * cos(angle), center.dy + reach * sin(angle));
      final dotColor = online ? HudColors.success : HudColors.danger;

      linePaint.color = dotColor.withValues(alpha: online ? 0.4 : 0.22);
      canvas.drawLine(start, end, linePaint);

      dotPaint.color = dotColor.withValues(alpha: online ? 0.95 : 0.6);
      canvas.drawCircle(end, online ? 3.4 : 2.6, dotPaint);
    }
  }

  void _paintGlow(Canvas canvas, Offset center, double radius, Color c, bool active) {
    final breathe = mode == HudMode.idle
        ? 0.5 + pulse * 0.5
        : mode == HudMode.error
            ? 0.6 + pulse * 0.4
            : 1.0;
    final glowPaint = Paint()
      ..color = c.withValues(alpha: (active ? 0.3 : 0.15) * breathe)
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 10 : 4
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
    canvas.drawCircle(center, radius - 6, glowPaint);
  }

  void _paintRings(Canvas canvas, Offset center, double radius, Color c, bool active) {
    final baseOpacity = active ? 0.9 : 0.35;
    final ringPaint = Paint()
      ..color = c.withValues(alpha: baseOpacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(center, radius - 6, ringPaint);
    canvas.drawCircle(center, radius - 22, ringPaint..strokeWidth = 1);
  }

  /// Two concentric rings rotating in opposite directions - the outer tick
  /// ring spins forward with [rotation], this one spins backward.
  void _paintTicks(Canvas canvas, Offset center, double radius, Color c) {
    final tickPaint = Paint()
      ..color = c.withValues(alpha: 0.65)
      ..strokeWidth = 1.2;
    final offset = rotation * 2 * pi;
    for (int i = 0; i < 36; i++) {
      final angle = (i / 36) * 2 * pi + offset;
      final outer = Offset(center.dx + (radius - 2) * cos(angle), center.dy + (radius - 2) * sin(angle));
      final inner = Offset(
        center.dx + (radius - (i % 3 == 0 ? 12 : 7)) * cos(angle),
        center.dy + (radius - (i % 3 == 0 ? 12 : 7)) * sin(angle),
      );
      canvas.drawLine(inner, outer, tickPaint);
    }
  }

  /// Small dots orbiting the inner ring, opposite direction to the ticks -
  /// present in every mode but denser/faster-feeling in working (driven by
  /// the painter's already-scaled [rotation] value).
  void _paintOrbitalDots(Canvas canvas, Offset center, double radius, Color c) {
    final dotCount = mode == HudMode.working ? 6 : 3;
    final dotPaint = Paint()..color = c.withValues(alpha: 0.8);
    final orbitRadius = radius - 22;
    final offset = -rotation * 2 * pi;
    for (int i = 0; i < dotCount; i++) {
      final angle = offset + (i / dotCount) * 2 * pi;
      final p = Offset(center.dx + orbitRadius * cos(angle), center.dy + orbitRadius * sin(angle));
      canvas.drawCircle(p, mode == HudMode.working ? 2.4 : 1.8, dotPaint);
    }
  }

  void _paintArcs(Canvas canvas, Offset center, double radius, Color c, bool active) {
    final arcPaint = Paint()
      ..color = c.withValues(alpha: active ? 0.95 : 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 3 : 1.5
      ..strokeCap = StrokeCap.round;
    final rect = Rect.fromCircle(center: center, radius: radius - 14);
    final segmentCount = mode == HudMode.working ? 4 : 3;
    for (int i = 0; i < segmentCount; i++) {
      final start = (rotation * 2 * pi) + (i * (2 * pi / segmentCount));
      canvas.drawArc(rect, start, pi / (mode == HudMode.working ? 5 : 4), false, arcPaint);
    }
  }

  /// Listening: real mic volume drives bar height. Speaking: [pulse] (a
  /// fast repeating 0-1 controller) stands in for actual TTS amplitude,
  /// which flutter_tts doesn't expose - see the class doc comment.
  void _paintWaveform(Canvas canvas, Offset center, double radius, Color c) {
    const barCount = 28;
    final level = mode == HudMode.listening ? volume : (0.3 + pulse * 0.7);
    final barPaint = Paint()
      ..color = c.withValues(alpha: 0.85)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < barCount; i++) {
      final angle = (i / barCount) * 2 * pi;
      final variance = (sin(angle * 5 + rotation * 2 * pi) + 1) / 2;
      final barLength = 4 + (level * 18 * (0.4 + variance * 0.6));
      final innerR = radius + 4;
      final outerR = innerR + barLength;
      final inner = Offset(center.dx + innerR * cos(angle), center.dy + innerR * sin(angle));
      final outer = Offset(center.dx + outerR * cos(angle), center.dy + outerR * sin(angle));
      canvas.drawLine(inner, outer, barPaint);
    }
  }

  void _paintCore(Canvas canvas, Offset center, double radius, Color c, bool active) {
    final intensity = switch (mode) {
      HudMode.listening => 0.5 + volume * 0.5,
      HudMode.speaking => 0.5 + pulse * 0.4,
      HudMode.working => 0.6 + pulse * 0.3,
      HudMode.error => 0.4 + pulse * 0.3,
      HudMode.idle => active ? 0.9 : 0.25,
    };
    final corePaint = Paint()
      ..shader = RadialGradient(
        colors: [c.withValues(alpha: intensity), c.withValues(alpha: 0.0)],
      ).createShader(Rect.fromCircle(center: center, radius: radius - 40));
    canvas.drawCircle(center, radius - 40, corePaint);
  }

  @override
  bool shouldRepaint(covariant _HudCirclePainter oldDelegate) =>
      oldDelegate.rotation != rotation ||
      oldDelegate.pulse != pulse ||
      oldDelegate.mode != mode ||
      oldDelegate.color != color ||
      oldDelegate.volume != volume ||
      oldDelegate.onlineNodes != onlineNodes ||
      oldDelegate.totalNodes != totalNodes;
}
