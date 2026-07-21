import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/hud_theme.dart';

/// Header per the radar-HUD redesign: large title + inline version + status
/// row, then a second row of two circular ghost-buttons - conversation-view
/// toggle and voice-mode toggle. These used to live as plain icons inside
/// HomeScreen's body; moved up here to match the mockup's styling and to be
/// the SINGLE implementation of those two actions (an earlier pass tried
/// adding a styled row here while leaving HomeScreen's plain-icon row in
/// place too, which just duplicated the voice-toggle button - the state
/// backing both toggles now lives on JarvisController instead of
/// HomeScreen's local widget state, so this sibling widget can drive it).
class HudAppBar extends StatefulWidget implements PreferredSizeWidget {
  final String title;
  final String versionLabel;
  final Color statusColor;
  final int agentCount;
  final VoidCallback onTitleTap;

  /// Null hides the conversation-view button entirely - pass null while on
  /// a screen where "conversation view" doesn't apply (the agent dashboard
  /// page, or voice-only mode, which has no text conversation to toggle).
  final VoidCallback? onToggleConversationView;
  final bool showingFullConversation;

  final VoidCallback onToggleVoice;
  final bool voiceOnlyMode;

  const HudAppBar({
    super.key,
    required this.title,
    required this.versionLabel,
    required this.statusColor,
    required this.agentCount,
    required this.onTitleTap,
    required this.onToggleVoice,
    required this.voiceOnlyMode,
    this.onToggleConversationView,
    this.showingFullConversation = false,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 56);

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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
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
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (widget.onToggleConversationView != null) ...[
                    _HeaderIconButton(
                      icon: widget.showingFullConversation ? Icons.blur_circular : Icons.history,
                      tooltip: widget.showingFullConversation ? 'Show focus view' : 'Show full conversation',
                      onTap: widget.onToggleConversationView!,
                    ),
                    const SizedBox(width: 10),
                  ],
                  _HeaderIconButton(
                    icon: widget.voiceOnlyMode ? Icons.chat_bubble_outline : Icons.graphic_eq,
                    tooltip: widget.voiceOnlyMode ? 'Switch to chat mode' : 'Switch to voice mode',
                    onTap: widget.onToggleVoice,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _HeaderIconButton({required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: HudColors.surfaceElevated,
            border: Border.all(color: HudColors.border),
          ),
          child: Icon(icon, size: 17, color: HudColors.textSecondary),
        ),
      ),
    );
  }
}
