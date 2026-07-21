import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/self_update_service.dart';
import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';
import '../widgets/approval_card.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/hud_node_map.dart';
import '../widgets/mic_button.dart';
import '../widgets/text_focus_view.dart';
import '../widgets/voice_mode_view.dart';
import 'briefing_screen.dart';
import 'job_matches_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _send(JarvisController controller) {
    final text = _textController.text;
    if (text.trim().isEmpty) return;
    _textController.clear();
    controller.submitMessage(text);
    _scrollToBottom();
  }

  void _openBriefingIfRequested(JarvisController controller) {
    final briefing = controller.requestedBriefing;
    if (briefing == null) return;
    controller.clearRequestedBriefing();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => BriefingScreen(initial: briefing)),
      );
    });
  }

  void _openJobMatchesIfRequested(JarvisController controller) {
    if (!controller.requestedJobMatches) return;
    controller.clearRequestedJobMatches();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const JobMatchesScreen()),
      );
    });
  }

  void _openNodeMap(JarvisController controller) {
    HudNodeMapScreen.show(context, agents: controller.agents, apiEntries: controller.apiEntries);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<JarvisController>(
      builder: (context, controller, _) {
        _scrollToBottom();
        _openBriefingIfRequested(controller);
        _openJobMatchesIfRequested(controller);

        final micButton = MicButton(
          listening: controller.isListening,
          enabled: controller.voiceReady,
          onPressStart: controller.startListening,
          onPressEnd: controller.stopListening,
        );

        return Column(
          children: [
            // The conversation-view and voice-mode toggles used to live in a
            // row here; both now live as circular buttons in HudAppBar's
            // header instead (see main.dart) - state moved up to
            // JarvisController.showFullConversation so that sibling widget
            // can drive it too. Connection/agent/time status also lives
            // only in HudAppBar.
            for (final req in controller.pendingApprovals)
              ApprovalCard(
                request: req,
                onApprove: () => controller.approve(req),
                onDeny: () => controller.deny(req),
              ),
            if (controller.briefingLoading)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: HudColors.accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('Putting your briefing together...',
                        style: HudTextStyles.mono),
                  ],
                ),
              ),
            if (controller.voiceOnlyMode)
              Expanded(
                child: VoiceModeView(
                  isListening: controller.isListening,
                  isSpeaking: controller.isSpeaking,
                  isSending: controller.isSending,
                  liveTranscript: controller.liveTranscript,
                  micButton: micButton,
                  coreState: controller.coreState,
                  agents: controller.agents,
                  onOpenNodeMap: () => _openNodeMap(controller),
                ),
              )
            else ...[
              if (controller.showFullConversation)
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    itemCount: controller.messages.length,
                    itemBuilder: (context, index) =>
                        ChatBubble(message: controller.messages[index]),
                  ),
                )
              else
                Expanded(
                  child: TextFocusView(
                    messages: controller.messages,
                    isSending: controller.isSending,
                    coreState: controller.coreState,
                    agents: controller.agents,
                    mergeLink: controller.pendingMergeLink,
                    onTapMerge: () => SelfUpdateService.openMergeLink(
                        controller.pendingMergeLink!),
                    onOpenNodeMap: () => _openNodeMap(controller),
                  ),
                ),
              if (controller.isListening)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      controller.liveTranscript.isEmpty
                          ? 'Listening...'
                          : controller.liveTranscript,
                      style: HudTextStyles.mono
                          .copyWith(color: HudColors.accentBright),
                    ),
                  ),
                ),
              _InputBar(
                controller: _textController,
                onSend: () => _send(controller),
                micButton: micButton,
                sending: controller.isSending,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  final Widget micButton;
  final bool sending;

  const _InputBar({
    required this.controller,
    required this.onSend,
    required this.micButton,
    required this.sending,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          12, 10, 12, 10 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: HudColors.surface,
        border: Border(top: BorderSide(color: HudColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          micButton,
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              decoration: hudGlowDecoration(
                  glowRadius: 6, opacity: 0.3, borderRadius: 22),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: controller,
                style: HudTextStyles.body,
                cursorColor: HudColors.accent,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Ask Jarvis...',
                  hintStyle: TextStyle(color: HudColors.textSecondary),
                ),
                onSubmitted: (_) => onSend(),
                textInputAction: TextInputAction.send,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: sending ? null : onSend,
            icon: Icon(
              Icons.send_rounded,
              color: sending ? HudColors.textSecondary : HudColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}
