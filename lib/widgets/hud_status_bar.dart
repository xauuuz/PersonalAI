import 'package:intl/intl.dart';
import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

class HudStatusBar extends StatelessWidget {
  final bool serverOnline;
  final int activeAgents;
  final DateTime? lastAction;

  const HudStatusBar({
    super.key,
    required this.serverOnline,
    required this.activeAgents,
    required this.lastAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: HudColors.surface,
        border: const Border(
          bottom: BorderSide(color: HudColors.border, width: 1),
        ),
      ),
      child: Row(
        children: [
          _StatusDot(online: serverOnline),
          const SizedBox(width: 6),
          Text(
            serverOnline ? 'SERVER ONLINE' : 'SERVER OFFLINE',
            style: HudTextStyles.label.copyWith(
              color: serverOnline ? HudColors.success : HudColors.danger,
            ),
          ),
          const Spacer(),
          Icon(Icons.hub_outlined, size: 14, color: HudColors.textSecondary),
          const SizedBox(width: 4),
          Text('$activeAgents AGENTS', style: HudTextStyles.label),
          const SizedBox(width: 16),
          Icon(Icons.schedule, size: 14, color: HudColors.textSecondary),
          const SizedBox(width: 4),
          Text(
            lastAction != null
                ? DateFormat('HH:mm:ss').format(lastAction!)
                : '--:--:--',
            style: HudTextStyles.label,
          ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatefulWidget {
  final bool online;
  const _StatusDot({required this.online});

  @override
  State<_StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<_StatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1, milliseconds: 400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.online ? HudColors.success : HudColors.danger;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final glow = 0.4 + (_controller.value * 0.6);
        return Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: glow),
                blurRadius: 8,
                spreadRadius: 1,
              ),
            ],
          ),
        );
      },
    );
  }
}
