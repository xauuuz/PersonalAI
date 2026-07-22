import 'package:flutter/material.dart';

import '../models/core_state.dart';
import '../theme/hud_theme.dart';
import 'holo_cylinder.dart';

/// Build's hero visual: the holo cylinder, bare by default. Only the
/// module chips named in [modules] fly in around it (each flies in once,
/// the first time it appears in the list - not on every rebuild), dotted-
/// connected, matching the "clean by default, modules arrive once Jarvis
/// knows what it's building" flow. Core state is spelled out below in
/// text (READY/WORKING/APPLIED/ERROR) alongside its color, matching the
/// design reference image for this screen specifically.
class CreatorCore extends StatelessWidget {
  final CoreState coreState;
  final List<String> modules;
  final double width;
  final double height;

  const CreatorCore({
    super.key,
    required this.coreState,
    this.modules = const [],
    this.width = 320,
    this.height = 340,
  });

  static const Map<String, _ModuleSpec> _specs = {
    'code': _ModuleSpec(icon: Icons.code, label: 'Code', alignment: Alignment(0.92, -0.9), target: Offset(0.92, 0.08)),
    'data': _ModuleSpec(icon: Icons.storage_rounded, label: 'Data', alignment: Alignment(-1.0, 0.1), target: Offset(0.08, 0.48)),
    'security': _ModuleSpec(icon: Icons.shield_outlined, label: 'Security', alignment: Alignment(0.85, 0.78), target: Offset(0.85, 0.80)),
  };

  @override
  Widget build(BuildContext context) {
    final cylinderW = width * 0.5;
    final cylinderH = height * 0.72;
    final active = modules.where(_specs.containsKey).toList();
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (active.isNotEmpty)
            CustomPaint(
              size: Size(width, height),
              painter: _ConnectorPainter(
                color: coreState.color,
                targets: [for (final key in active) _specs[key]!.target],
              ),
            ),
          Align(
            alignment: const Alignment(0, -0.08),
            child: HoloCylinder(width: cylinderW, height: cylinderH),
          ),
          for (final key in active)
            Align(
              key: ValueKey(key),
              alignment: _specs[key]!.alignment,
              child: _ModuleChipEntrance(spec: _specs[key]!),
            ),
          Positioned(
            bottom: 0,
            child: Text(
              coreState.name.toUpperCase(),
              style: HudTextStyles.label.copyWith(color: coreState.color, fontSize: 13, letterSpacing: 3),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModuleSpec {
  final IconData icon;
  final String label;
  final Alignment alignment;
  final Offset target;
  const _ModuleSpec({required this.icon, required this.label, required this.alignment, required this.target});
}

/// Scales and fades a module chip in once, the moment it's first built -
/// [ValueKey] on the parent [Align] means a chip that was already showing
/// keeps its own element (and thus its already-finished animation) rather
/// than restarting when the module list changes.
class _ModuleChipEntrance extends StatefulWidget {
  final _ModuleSpec spec;
  const _ModuleChipEntrance({required this.spec});

  @override
  State<_ModuleChipEntrance> createState() => _ModuleChipEntranceState();
}

class _ModuleChipEntranceState extends State<_ModuleChipEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..forward();
  late final Animation<double> _scale = CurvedAnimation(parent: _controller, curve: Curves.easeOutBack);
  late final Animation<double> _fade = CurvedAnimation(parent: _controller, curve: const Interval(0, 0.6));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: _scale,
        child: _ModuleChip(icon: widget.spec.icon, label: widget.spec.label),
      ),
    );
  }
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

/// Faint dotted lines from each active module's position toward the
/// cylinder's center - purely decorative.
class _ConnectorPainter extends CustomPainter {
  final Color color;
  final List<Offset> targets;
  _ConnectorPainter({required this.color, required this.targets});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.42);
    final paint = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (final t in targets) {
      _drawDottedLine(canvas, Offset(t.dx * size.width, t.dy * size.height), center, paint);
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
  bool shouldRepaint(covariant _ConnectorPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.targets.length != targets.length;
}
