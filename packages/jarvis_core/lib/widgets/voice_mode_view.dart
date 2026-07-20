import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';
import 'hud_listening_ring.dart';

/// Fullscreen, text-free voice HUD: just the animated ring reacting to
/// Jarvis listening/speaking, plus a live transcript hint and the mic.
class VoiceModeView extends StatelessWidget {
  final bool isListening;
  final bool isSpeaking;
  final bool isSending;
  final String liveTranscript;
  final Widget micButton;
  final Color ringColor;

  const VoiceModeView({
    super.key,
    required this.isListening,
    required this.isSpeaking,
    required this.isSending,
    required this.liveTranscript,
    required this.micButton,
    required this.ringColor,
  });

  String get _statusLabel {
    if (isListening) return 'LISTENING';
    if (isSpeaking) return 'SPEAKING';
    if (isSending) return 'THINKING';
    return 'HOLD TO TALK';
  }

  @override
  Widget build(BuildContext context) {
    final ringActive = isListening || isSpeaking;

    return Column(
      children: [
        Expanded(
          child: Center(
            child: HudListeningRing(active: ringActive, size: 260, color: ringColor),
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
