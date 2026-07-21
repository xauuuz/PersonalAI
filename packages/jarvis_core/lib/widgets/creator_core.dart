import 'package:flutter/material.dart';

import '../models/core_state.dart';
import '../models/creator_observation.dart';
import '../theme/hud_theme.dart';
import 'holo_cylinder.dart';

/// Build's hero visual: the holo cylinder with three fixed labeled modules
/// (Code/Data/Security) dotted-connected to it, and the core state spelled
/// out below in text (READY/WORKING/APPLIED/ERROR) - matching the design
/// reference image, which shows a color AND a text label together on this
/// screen specifically (Command's reactor relies on color alone).
///
/// When the Creator Agent has something to say, [observation] adds a soft
/// pulse ring around the cylinder plus one line of text underneath the
/// state label - never a dialog or badge, since it's meant to read as a
/// quiet aside, not an alert.
class CreatorCore extends StatefulWidget {
  final CoreState coreState;
  final CreatorObservation observation;
  final double width;
  final double height;

  const CreatorCore({
    super.key,
    required this.coreState,
    this.observation = CreatorObservation.none,
    this.width = 320,
    this.height = 340,
  });

  @override
  State<CreatorCore> createState() => _CreatorCoreState();
}

class _CreatorCoreState extends State<CreatorCore> with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width;
    final height = widget.height;
    final coreState = widget.coreState;
    final observation = widget.observation;
    final cylinderW = width * 0.5;
    final cylinderH = height * 0.72;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(width, height),
            painter: _ConnectorPainter(color: coreState.color),
          ),
          if (observation.hasObservation)
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, _) => CustomPaint(
                size: Size(cylinderW * 1.6, cylinderH * 1.3),
                painter: _PulsePainter(color: observation.type.color, t: _pulseController.value),
              ),
            ),
          Align(
            alignment: const Alignment(0, -0.08),
            child: HoloCylinder(width: cylinderW, height: cylinderH),
          ),
          Positioned(
            top: height * 0.02,
            right: width * 0.04,
            child: const _ModuleChip(icon: Icons.code, label: 'Code'),
          ),
          Positioned(
            left: 0,
            top: height * 0.42,
            child: const _ModuleChip(icon: Icons.storage_rounded, label: 'Data'),
          ),
          Positioned(
            right: width * 0.06,
            bottom: height * 0.14,
            child: const _ModuleChip(icon: Icons.shield_outlined, label: 'Security'),
          ),
          Positioned(
            bottom: observation.hasObservation ? 20 : 0,
            child: Text(
              coreState.name.toUpperCase(),
              style: HudTextStyles.label.copyWith(color: coreState.color, fontSize: 13, letterSpacing: 3),
            ),
          ),
          if (observation.hasObservation)
            Positioned(
              bottom: 0,
              left: 8,
              right: 8,
              child: Text(
                observation.observation,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: HudTextStyles.mono.copyWith(color: observation.type.color, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}

/// A single ring expanding outward and fading out, looping - the "silent
/// pulse" the Creator Agent uses to draw the eye without interrupting.
class _PulsePainter extends CustomPainter {
  final Color color;
  final double t;
  _PulsePainter({required this.color, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.shortestSide / 2;
    final radius = maxRadius * (0.5 + t * 0.5);
    final opacity = (1 - t).clamp(0.0, 1.0) * 0.5;
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _PulsePainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.color != color;
}

class _ModuleChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _ModuleChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: HudColors.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: HudColors.accentDim),
          ),
          child: Icon(icon, color: HudColors.accentBright, size: 20),
        ),
        const SizedBox(height: 4),
        Text(label, style: HudTextStyles.label.copyWith(fontSize: 9)),
      ],
    );
  }
}

/// Faint dotted lines from each module's fixed position toward the
/// cylinder's center - purely decorative, matching the reference image.
class _ConnectorPainter extends CustomPainter {
  final Color color;
  _ConnectorPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.42);
    final targets = [
      Offset(size.width * 0.92, size.height * 0.08), // Code
      Offset(size.width * 0.08, size.height * 0.48), // Data
      Offset(size.width * 0.85, size.height * 0.80), // Security
    ];
    final paint = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (final target in targets) {
      _drawDottedLine(canvas, target, center, paint);
    }
  }

  void _drawDottedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dashLength = 4.0;
    const gapLength = 4.0;
    final total = (b - a).distance;
    final direction = (b - a) / total;
    var covered = 0.0;
    while (covered < total) {
      final start = a + direction * covered;
      final end = a + direction * (covered + dashLength).clamp(0, total);
      canvas.drawLine(start, end, paint);
      covered += dashLength + gapLength;
    }
  }

  @override
  bool shouldRepaint(covariant _ConnectorPainter oldDelegate) => oldDelegate.color != color;
}
