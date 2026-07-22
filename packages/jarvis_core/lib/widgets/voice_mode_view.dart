import 'package:flutter/material.dart';

import '../models/agent_workflow.dart';
import '../models/core_state.dart';
import '../models/orbital_agent.dart';
import '../theme/hud_theme.dart';
import 'agent_detail_sheet.dart';
import 'reactor_core.dart';

/// Fullscreen, text-free voice HUD: the reactor core reacting to Jarvis
/// listening/speaking via its own color (isListening/isSpeaking already
/// fold into CoreState.working/yellow upstream - see
/// JarvisController.status), plus a live transcript hint and an optional
/// press-to-talk mic as a fallback to always-listening mode.
///
/// Known gap versus the old HudCircle: there's no real-time mic-volume-
/// reactive waveform on the reactor - the new design spec only calls for
/// state-driven color, not a volume-driven shape, so that capability was
/// dropped rather than grafted onto a widget the spec didn't ask for it on.
class VoiceModeView extends StatelessWidget {
  final bool isListening;
  final bool isSpeaking;
  final bool isSending;
  final String liveTranscript;
  final Widget micButton;
  final CoreState coreState;
  final List<AgentWorkflow> agents;
  final VoidCallback onOpenNodeMap;

  const VoiceModeView({
    super.key,
    required this.isListening,
    required this.isSpeaking,
    required this.isSending,
    required this.liveTranscript,
    required this.micButton,
    required this.coreState,
    required this.agents,
    required this.onOpenNodeMap,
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
              child: ReactorCore(
                coreState: coreState,
                size: 300,
                agents: OrbitalAgent.fromWorkflows(agents),
                onAgentTap: (agent) => AgentDetailSheet.show(context, agent),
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
