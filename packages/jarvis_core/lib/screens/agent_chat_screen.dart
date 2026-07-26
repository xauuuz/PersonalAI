import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/agent_conversation_entry.dart';
import '../models/app_surface.dart';
import '../models/survival_agent.dart';
import '../services/screen_intent_service.dart';
import '../services/survival_agent_service.dart';
import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';

/// Agent Chat: a read-only (except for Paulo's own input bar), fast-polling
/// window onto `agent_conversations` - the raw feed of what the agent
/// network is actually saying to each other, filterable by agent. Reached
/// only by voice/text intent ("agent chat", "what are the agents
/// saying", ...), same no-tabs/no-buttons navigation as every other
/// surface. Distinct from Network's own conversation feed, which is one
/// panel among several (balance, leaderboard, agent cards) refreshed
/// every 6s - this screen is just the feed, polled every 3s, meant to be
/// left open and watched.
class AgentChatScreen extends StatefulWidget {
  const AgentChatScreen({super.key});

  @override
  State<AgentChatScreen> createState() => _AgentChatScreenState();
}

class _AgentChatScreenState extends State<AgentChatScreen> {
  static const Duration _pollInterval = Duration(seconds: 3);

  final _service = SurvivalAgentService();
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _pollTimer;

  List<AgentConversationEntry> _entries = [];
  List<SurvivalAgent> _agents = [];
  String? _filterAgent; // null = All
  bool _loading = true;
  bool _sending = false;
  String? _lastSeenId;

  @override
  void initState() {
    super.initState();
    _refresh(initial: true);
    _pollTimer = Timer.periodic(_pollInterval, (_) => _refresh());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    _service.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool initial = false}) async {
    try {
      final results = await Future.wait([
        _service.conversations(limit: 100),
        _service.listAgents(),
      ]);
      final entries = (results[0] as List<AgentConversationEntry>).reversed.toList();
      final agents = results[1] as List<SurvivalAgent>;
      final newest = entries.isEmpty ? null : entries.last.id;
      final grew = newest != null && newest != _lastSeenId;
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _agents = agents;
        _loading = false;
      });
      if (grew || initial) {
        _lastSeenId = newest;
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint('Agent chat refresh failed: $e');
      if (mounted && initial) setState(() => _loading = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  List<AgentConversationEntry> get _visibleEntries => _filterAgent == null
      ? _entries
      : _entries.where((e) => e.agentName == _filterAgent).toList();

  Future<void> _submit(String text) async {
    if (text.trim().isEmpty || _sending) return;

    final target = ScreenIntentService.detectTarget(text);
    if (target != null && target != AppSurface.agentChat) {
      _textController.clear();
      if (mounted) context.read<JarvisController>().goToSurface(target);
      return;
    }

    _textController.clear();
    setState(() => _sending = true);
    try {
      await _service.sendMessage(agentName: 'Paulo', message: text.trim());
      await _refresh();
    } catch (e) {
      debugPrint('Failed to send agent chat message: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _useMic(JarvisController controller) async {
    final text = await controller.listenOnce();
    if (text != null && mounted) await _submit(text);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<JarvisController>();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('AGENT CHAT', style: HudTextStyles.title.copyWith(fontSize: 22, letterSpacing: 4)),
                    const SizedBox(height: 4),
                    Text('watching the network talk · live', style: HudTextStyles.mono.copyWith(color: HudColors.accentDim)),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _refresh(),
                icon: const Icon(Icons.refresh, color: HudColors.accent),
              ),
            ],
          ),
        ),
        _FilterBar(
          agents: _agents,
          selected: _filterAgent,
          onSelect: (name) => setState(() => _filterAgent = name),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: HudColors.accent))
              : _visibleEntries.isEmpty
                  ? Center(child: Text('No messages yet.', style: HudTextStyles.mono))
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      itemCount: _visibleEntries.length,
                      itemBuilder: (context, i) => _AgentMessageTile(entry: _visibleEntries[i]),
                    ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + MediaQuery.of(context).padding.bottom),
          decoration: const BoxDecoration(
            color: HudColors.surface,
            border: Border(top: BorderSide(color: HudColors.border)),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: _sending ? null : () => _useMic(controller),
                icon: Icon(
                  controller.isListening ? Icons.mic : Icons.mic_none,
                  color: controller.isListening ? HudColors.danger : HudColors.accent,
                ),
              ),
              Expanded(
                child: Container(
                  decoration: hudGlowDecoration(glowRadius: 6, opacity: 0.3, borderRadius: 22),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: _textController,
                    style: HudTextStyles.body,
                    cursorColor: HudColors.accent,
                    enabled: !_sending,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Message as Paulo...',
                      hintStyle: TextStyle(color: HudColors.textSecondary),
                    ),
                    onSubmitted: _submit,
                    textInputAction: TextInputAction.send,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _sending ? null : () => _submit(_textController.text),
                icon: Icon(Icons.arrow_forward, color: _sending ? HudColors.textSecondary : HudColors.accent),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Jarvis and Survival get fixed colors per spec; any other registered
/// agent gets a deterministic pick from the rest of the palette, keyed by
/// name so the same agent is always the same color across rebuilds and
/// polls (not by list index, which shifts as agents register/unregister).
const List<Color> _otherAgentPalette = [
  HudColors.violet,
  HudColors.warning,
  HudColors.danger,
  HudColors.accentBright,
];

Color colorForAgent(String name) {
  switch (name) {
    case 'Jarvis':
      return HudColors.accent;
    case 'Survival':
      return HudColors.success;
    default:
      final index = name.codeUnits.fold<int>(0, (sum, c) => sum + c) % _otherAgentPalette.length;
      return _otherAgentPalette[index];
  }
}

class _FilterBar extends StatelessWidget {
  final List<SurvivalAgent> agents;
  final String? selected;
  final ValueChanged<String?> onSelect;

  const _FilterBar({required this.agents, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final names = agents.map((a) => a.name).toList();
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _FilterChip(label: 'All', color: HudColors.textSecondary, selected: selected == null, onTap: () => onSelect(null)),
          const SizedBox(width: 8),
          for (final name in names) ...[
            _FilterChip(label: name, color: colorForAgent(name), selected: selected == name, onTap: () => onSelect(name)),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({required this.label, required this.color, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: selected ? 0.22 : 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: selected ? 0.8 : 0.3)),
        ),
        child: Text(label, style: HudTextStyles.label.copyWith(fontSize: 11, color: selected ? color : HudColors.textSecondary)),
      ),
    );
  }
}

class _AgentMessageTile extends StatelessWidget {
  final AgentConversationEntry entry;
  const _AgentMessageTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final color = colorForAgent(entry.agentName);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: hudGlowDecoration(color: color, glowRadius: 4, opacity: 0.25, borderRadius: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color, boxShadow: [
                  BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: 6),
                ]),
              ),
              const SizedBox(width: 8),
              Text(entry.agentName, style: HudTextStyles.label.copyWith(color: color, fontSize: 12)),
              if (entry.topic != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: HudColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('#${entry.topic}', style: HudTextStyles.mono.copyWith(fontSize: 10)),
                ),
              ],
              const Spacer(),
              Text(DateFormat('HH:mm:ss').format(entry.createdAt), style: HudTextStyles.mono.copyWith(fontSize: 10)),
            ],
          ),
          const SizedBox(height: 6),
          Text(entry.message, style: HudTextStyles.body),
        ],
      ),
    );
  }
}
