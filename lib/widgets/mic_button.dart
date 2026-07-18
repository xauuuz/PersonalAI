import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

class MicButton extends StatefulWidget {
  final bool listening;
  final bool enabled;
  final VoidCallback onPressStart;
  final VoidCallback onPressEnd;

  const MicButton({
    super.key,
    required this.listening,
    required this.enabled,
    required this.onPressStart,
    required this.onPressEnd,
  });

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.listening ? HudColors.danger : HudColors.accent;

    return GestureDetector(
      // Tap-down/up instead of long-press: registers the instant a finger
      // lands, so short taps still start listening (long-press requires
      // holding past the platform's ~500ms threshold first).
      onTapDown: widget.enabled ? (_) => widget.onPressStart() : null,
      onTapUp: widget.enabled ? (_) => widget.onPressEnd() : null,
      onTapCancel: widget.enabled ? widget.onPressEnd : null,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) {
          final scale = widget.listening ? 1.0 + (_pulse.value * 0.14) : 1.0;
          final glow = widget.listening ? 0.5 + (_pulse.value * 0.5) : 0.35;
          return Transform.scale(
            scale: scale,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.enabled
                    ? HudColors.surfaceElevated
                    : HudColors.surface,
                border: Border.all(color: color, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: glow),
                    blurRadius: 22,
                    spreadRadius: widget.listening ? 4 : 1,
                  ),
                ],
              ),
              child: Icon(
                widget.listening ? Icons.mic : Icons.mic_none,
                color: widget.enabled ? color : HudColors.textSecondary,
                size: 28,
              ),
            ),
          );
        },
      ),
    );
  }
}
