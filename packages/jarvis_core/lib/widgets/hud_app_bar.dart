import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/hud_theme.dart';

/// Minimal top bar per the HUD cleanup: title (tap it to open the "more"
/// menu - no dedicated icon needed, keeping the right side to exactly the
/// three essential status items) on the left, connection dot + agent count
/// + live clock on the right. Every screen this app bar used to hold
/// (voice picker, briefing, jobs, API registry, dashboard toggle) moved
/// into [onTitleTap]'s bottom sheet - see HudMoreMenuSheet.
class HudAppBar extends StatefulWidget implements PreferredSizeWidget {
  final String title;
  final String versionLabel;
  final Color statusColor;
  final int agentCount;
  final VoidCallback onTitleTap;

  const HudAppBar({
    super.key,
    required this.title,
    required this.versionLabel,
    required this.statusColor,
    required this.agentCount,
    required this.onTitleTap,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  State<HudAppBar> createState() => _HudAppBarState();
}

class _HudAppBarState extends State<HudAppBar> {
  DateTime _now = DateTime.now();
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: GestureDetector(
        onTap: widget.onTitleTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title),
            if (widget.versionLabel.isNotEmpty)
              Text(
                widget.versionLabel,
                style: HudTextStyles.label.copyWith(fontSize: 9, letterSpacing: 1.2),
              ),
          ],
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 450),
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.statusColor,
                  boxShadow: [BoxShadow(color: widget.statusColor.withValues(alpha: 0.8), blurRadius: 8)],
                ),
              ),
              const SizedBox(width: 14),
              Icon(Icons.hub_outlined, size: 14, color: HudColors.textSecondary),
              const SizedBox(width: 4),
              Text('${widget.agentCount}', style: HudTextStyles.label),
              const SizedBox(width: 14),
              Text(DateFormat('HH:mm').format(_now), style: HudTextStyles.label),
            ],
          ),
        ),
      ],
    );
  }
}
