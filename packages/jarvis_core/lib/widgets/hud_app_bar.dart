import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/hud_theme.dart';

/// Header per the radar-HUD redesign: large title + inline version, status
/// dot + agent count + clock on the right of that same row. Deliberately
/// one row, not two - an earlier pass of this widget added a second row of
/// quick-access icon buttons (history, voice toggle) mirroring the design
/// mockup literally, but HomeScreen already owns a row of its own for
/// exactly those two actions (see its "Deliberately minimal" comment) -
/// stacking a second row directly above it made the voice-toggle button
/// appear twice with identical behavior. Tapping the title still opens the
/// "more" menu, same as before.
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
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 8);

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
    return Material(
      color: HudColors.background,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 14, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: widget.onTitleTap,
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        style: HudTextStyles.title.copyWith(fontSize: 24, letterSpacing: 4),
                      ),
                      if (widget.versionLabel.isNotEmpty)
                        Text(
                          widget.versionLabel,
                          style: HudTextStyles.label.copyWith(fontSize: 13, color: HudColors.accent),
                        ),
                    ],
                  ),
                ),
              ),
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
              const SizedBox(width: 12),
              Icon(Icons.hub_outlined, size: 14, color: HudColors.textSecondary),
              const SizedBox(width: 4),
              Text('${widget.agentCount}', style: HudTextStyles.label),
              const SizedBox(width: 12),
              Text(DateFormat('HH:mm').format(_now), style: HudTextStyles.label),
            ],
          ),
        ),
      ),
    );
  }
}
