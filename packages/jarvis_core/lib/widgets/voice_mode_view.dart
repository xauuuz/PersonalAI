import 'package:flutter/material.dart';

import '../models/hud_mode.dart';
import '../theme/hud_theme.dart';
import 'hud_circle.dart';

/// Fullscreen, text-free voice HUD: just the animated circle reacting to
/// Jarvis listening/speaking, plus a live transcript hint and an optional
/// press-to-talk mic as a fallback to always-listening mode.
class VoiceModeView extends StatelessWidget {
  final bool isListening;
  final bool isSpeaking;
  final bool isSending;
  final String liveTranscript;
  final Widget micButton;
  final HudMode hudMode;
  final Color ringColor;
  final double micVolume;
  final VoidCallback onOpenNodeMap;
  final int onlineNodes;
  final int totalNodes;

  const VoiceModeView({
    super.key,
    required this.isListening,
    required this.isSpeaking,
    required this.isSending,
    required this.liveTranscript,
    required this.micButton,
    required this.hudMode,
    required this.ringColor,
    required this.micVolume,
    required this.onOpenNodeMap,
    this.onlineNodes = 0,
    this.totalNodes = 0,
  });

  String get _statusLabel {
    if (isListening) return 'LISTENING';
    if (isSpeaking) return 'SPEAKING';
    if (isSending) return 'THINKING';
    return 'ALWAYS LISTENING';
  }

  @override
  Widget build(BuildContext context) {
    final ringActive = isListening || isSpeaking;

    return Column(
      children: [
        Expanded(
          child: Center(
            child: GestureDetector(
              onLongPress: onOpenNodeMap,
              child: HudCircle(
                mode: hudMode,
                size: 260,
                color: ringColor,
                volume: micVolume,
                onlineNodes: onlineNodes,
                totalNodes: totalNodes,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            _statusLabel,
            style: HudTextStyles.label.copyWith(
              color: ringActive ? HudColors.accentBright : HudColors.textSecondary,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: Center(
            child: Text(
              liveTranscript,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: HudTextStyles.body.copyWith(color: HudColors.accentBright),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.only(bottom: 40),
          child: micButton,
        ),
      ],
    );
  }
}
