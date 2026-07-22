import 'dart:async';

import 'package:flutter/material.dart';

import '../models/agent_workflow.dart';
import '../models/chat_message.dart';
import '../models/core_state.dart';
import '../models/orbital_agent.dart';
import '../theme/hud_theme.dart';
import 'agent_detail_sheet.dart';
import 'error_highlight_text.dart';
import 'reactor_core.dart';

/// Default text-chat view: the reactor core plus only the latest exchange,
/// mirroring VoiceModeView's focus rather than a scrolling transcript.
/// Jarvis's reply reveals word-by-word as if it were being spoken. A
/// pending self-update merge link takes over the center entirely, since
/// that's the one thing that needs YOUR tap (the core's own color already
/// reflects APPLIED/green via [coreState] once that link appears).
class TextFocusView extends StatelessWidget {
  final List<ChatMessage> messages;
  final bool isSending;
  final CoreState coreState;
  final List<AgentWorkflow> agents;
  final String? mergeLink;
  final VoidCallback onTapMerge;
  final VoidCallback onOpenNodeMap;

  const TextFocusView({
    super.key,
    required this.messages,
    required this.isSending,
    required this.coreState,
    required this.agents,
    required this.mergeLink,
    required this.onTapMerge,
    required this.onOpenNodeMap,
  });

  ChatMessage? _lastFrom(MessageSender sender) {
    for (final m in messages.reversed) {
      if (m.sender == sender) return m;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final lastUser = _lastFrom(MessageSender.user);
    final lastJarvis = _lastFrom(MessageSender.jarvis);

    return Column(
      children: [
        Expanded(
          child: Center(
            child: GestureDetector(
              onLongPress: onOpenNodeMap,
              child: ReactorCore(
                coreState: coreState,
                size: 280,
                agents: OrbitalAgent.fromWorkflows(agents),
                onAgentTap: (agent) => AgentDetailSheet.show(context, agent),
              ),
            ),
          ),
        ),
        if (mergeLink != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: _MergeCenterButton(link: mergeLink!, onTap: onTapMerge),
          )
        else ...[
          if (lastUser != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                lastUser.text,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: HudTextStyles.mono.copyWith(color: HudColors.textSecondary),
              ),
            ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: SizedBox(
              height: 110,
              child: isSending
                  ? Center(
                      child: Text(
                        'THINKING...',
                        style: HudTextStyles.label.copyWith(color: HudColors.warning),
                      ),
                    )
                  : lastJarvis == null
                      ? Center(
                          child: Text(
                            'ASK ME ANYTHING',
                            style: HudTextStyles.label
                                .copyWith(color: HudColors.textSecondary),
                          ),
                        )
                      : SingleChildScrollView(
                          child: looksLikeError(lastJarvis.text)
                              // Errors are reported plainly, not "spoken" word
                              // by word - matches the personality's "report it
                              // like the weather" tone for things going wrong.
                              ? ErrorHighlightText(
                                  key: ValueKey(lastJarvis.id),
                                  text: lastJarvis.text,
                                  baseStyle: HudTextStyles.body.copyWith(color: HudColors.textPrimary),
                                  textAlign: TextAlign.center,
                                )
                              : _WordRevealText(
                                  key: ValueKey(lastJarvis.id),
                                  text: lastJarvis.text,
                                  style: HudTextStyles.body.copyWith(color: HudColors.accentBright),
                                  textAlign: TextAlign.center,
                                ),
                        ),
            ),
          ),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}

class _MergeCenterButton extends StatelessWidget {
  final String link;
  final VoidCallback onTap;
  const _MergeCenterButton({required this.link, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: hudGlowDecoration(
          color: HudColors.success,
          glowRadius: 24,
          opacity: 0.7,
          borderRadius: 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.merge_type, size: 28, color: HudColors.success),
            const SizedBox(height: 8),
            Text(
              'TAP TO MERGE UPDATE',
              style: HudTextStyles.label.copyWith(color: HudColors.success, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reveals [text] a word at a time whenever it changes, simulating Jarvis
/// "speaking" the reply as it appears rather than dumping it all at once.
/// There's no real token stream from the backend to animate against - this
/// is a client-side simulation, timed so short replies finish quickly and
/// long ones don't drag on forever.
class _WordRevealText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final TextAlign textAlign;

  const _WordRevealText({
    super.key,
    required this.text,
    this.style,
    this.textAlign = TextAlign.center,
  });

  @override
  State<_WordRevealText> createState() => _WordRevealTextState();
}

class _WordRevealTextState extends State<_WordRevealText> {
  List<String> _words = [];
  int _visibleCount = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startReveal();
  }

  @override
  void didUpdateWidget(covariant _WordRevealText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _startReveal();
  }

  void _startReveal() {
    _timer?.cancel();
    _words = widget.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    _visibleCount = 0;
    if (_words.isEmpty) return;
    final interval = Duration(milliseconds: _words.length > 60 ? 20 : 45);
    _timer = Timer.periodic(interval, (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _visibleCount++);
      if (_visibleCount >= _words.length) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _words.take(_visibleCount).join(' ');
    return Text(
      shown.isEmpty ? ' ' : shown,
      style: widget.style,
      textAlign: widget.textAlign,
    );
  }
}
