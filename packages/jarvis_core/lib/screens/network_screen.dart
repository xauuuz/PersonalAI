import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/agent_conversation_entry.dart';
import '../models/app_surface.dart';
import '../models/balance_snapshot.dart';
import '../models/strategy.dart';
import '../models/survival_agent.dart';
import '../services/screen_intent_service.dart';
import '../services/survival_agent_service.dart';
import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';

/// Network: the Survival Agent / AGI network dashboard (see
/// SURVIVAL_AGENT.md) - agent status cards, live-ish conversation feed,
/// balance/runway, strategy leaderboard, a P&L sparkline, and a way to
/// inject a message into the network. Reached only by voice/text intent
/// ("agent network", "show me the agents", ...) - no tabs, no buttons,
/// same as Plan and Build.
///
/// "Live" here means polling, not a Supabase realtime subscription: this
/// app never talks to Supabase directly from the client anywhere (every
/// table has RLS with zero policies, so only the service-role key used
/// server-side by n8n can read it) - everything routes through n8n
/// webhooks, same as every other screen. Polling on a short interval is
/// the closest equivalent within that architecture.
class NetworkScreen extends StatefulWidget {
  const NetworkScreen({super.key});

  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen> {
  final _service = SurvivalAgentService();
  final _textController = TextEditingController();
  Timer? _pollTimer;

  List<SurvivalAgent> _agents = [];
  List<AgentConversationEntry> _conversations = [];
  List<BalanceSnapshot> _balance = [];
  List<Strategy> _strategies = [];

  String? _filterAgent;
  bool _loading = true;
  bool _sending = false;
  String? _balanceError;
  String? _strategiesError;

  @override
  void initState() {
    super.initState();
    _refresh();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) => _refresh(silent: true));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _textController.dispose();
    _service.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final agents = await _service.listAgents();
      final conversations = await _service.conversations(agentName: _filterAgent);
      if (mounted) {
        setState(() {
          _agents = agents;
          _conversations = conversations;
        });
      }
    } catch (e) {
      debugPrint('Network screen refresh failed: $e');
    }
    // Balance/strategies aren't live on "Jarvis Agent Protocol" yet (Phase
    // 2 only shipped list/message/conversations) - fail independently so
    // one missing endpoint doesn't blank out agents/conversations too.
    try {
      final balance = await _service.balanceHistory();
      if (mounted) setState(() { _balance = balance; _balanceError = null; });
    } catch (e) {
      if (mounted) setState(() => _balanceError = 'Balance feed not wired up yet.');
    }
    try {
      final strategies = await _service.strategies();
      if (mounted) setState(() { _strategies = strategies; _strategiesError = null; });
    } catch (e) {
      if (mounted) setState(() => _strategiesError = 'Strategy leaderboard not wired up yet.');
    }
    if (mounted && !silent) setState(() => _loading = false);
  }

  void _toggleFilter(String agentName) {
    setState(() => _filterAgent = _filterAgent == agentName ? null : agentName);
    _refresh(silent: true);
  }

  Future<void> _submit(String text) async {
    if (text.trim().isEmpty || _sending) return;

    final target = ScreenIntentService.detectTarget(text);
    if (target != null && target != AppSurface.network) {
      _textController.clear();
      if (mounted) context.read<JarvisController>().goToSurface(target);
      return;
    }

    _textController.clear();
    setState(() => _sending = true);
    try {
      await _service.sendMessage(agentName: 'Paulo', message: text.trim());
      await _refresh(silent: true);
    } catch (e) {
      debugPrint('Failed to post to agent network: $e');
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
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('AGENT NETWORK', style: HudTextStyles.title.copyWith(fontSize: 22, letterSpacing: 4)),
                    const SizedBox(height: 4),
                    Text(
                      'survival agent · revenue research · experiments',
                      style: HudTextStyles.mono.copyWith(color: HudColors.accentDim),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _loading ? null : () => _refresh(),
                icon: const Icon(Icons.refresh, color: HudColors.accent),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: HudColors.accent))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  children: [
                    _BalanceStrip(balance: _balance.isEmpty ? null : _balance.first, error: _balanceError),
                    const SizedBox(height: 12),
                    _PnlSparkline(history: _balance, error: _balanceError),
                    const SizedBox(height: 16),
                    Text('AGENTS', style: HudTextStyles.label),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 92,
                      child: _agents.isEmpty
                          ? Center(child: Text('No agents registered yet.', style: HudTextStyles.mono))
                          : ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _agents.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 10),
                              itemBuilder: (context, i) {
                                final agent = _agents[i];
                                return _AgentCard(
                                  agent: agent,
                                  selected: _filterAgent == agent.name,
                                  onTap: () => _toggleFilter(agent.name),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 16),
                    Text('STRATEGY LEADERBOARD', style: HudTextStyles.label),
                    const SizedBox(height: 8),
                    _StrategyLeaderboard(strategies: _strategies, error: _strategiesError),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Text('CONVERSATION FEED', style: HudTextStyles.label),
                        const Spacer(),
                        if (_filterAgent != null)
                          GestureDetector(
                            onTap: () => _toggleFilter(_filterAgent!),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: HudColors.accent.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_filterAgent!, style: HudTextStyles.label.copyWith(fontSize: 10, color: HudColors.accentBright)),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.close, size: 12, color: HudColors.accentBright),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _ConversationFeed(entries: _conversations),
                  ],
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
                      hintText: 'Message the network...',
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
                icon: Icon(
                  Icons.arrow_forward,
                  color: _sending ? HudColors.textSecondary : HudColors.accent,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Color _agentStatusColor(SurvivalAgent agent) {
  if (!agent.active) return HudColors.textSecondary;
  final status = agent.status.toLowerCase();
  if (status.contains('error') || status.contains('down') || status.contains('fail')) return HudColors.danger;
  if (status.contains('work') || status.contains('busy') || status.contains('running')) return HudColors.warning;
  return HudColors.success;
}

class _BalanceStrip extends StatelessWidget {
  final BalanceSnapshot? balance;
  final String? error;
  const _BalanceStrip({required this.balance, required this.error});

  @override
  Widget build(BuildContext context) {
    if (balance == null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: hudGlowDecoration(glowRadius: 6, opacity: 0.2, borderRadius: 14, color: HudColors.textSecondary),
        child: Text(error ?? 'No balance data yet.', style: HudTextStyles.mono),
      );
    }
    final currency = NumberFormat.simpleCurrency();
    return Row(
      children: [
        Expanded(child: _StatTile(label: 'BALANCE', value: currency.format(balance!.balance), color: HudColors.success)),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(
            label: 'RUNWAY',
            value: balance!.runwayDays != null ? '${balance!.runwayDays!.round()}d' : '—',
            color: HudColors.accentBright,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(
            label: 'REVENUE − COSTS',
            value: currency.format(balance!.revenue - balance!.costs),
            color: balance!.revenue >= balance!.costs ? HudColors.success : HudColors.danger,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _StatTile({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: hudGlowDecoration(color: color, glowRadius: 8, opacity: 0.35, borderRadius: 14),
      child: Column(
        children: [
          Text(value, style: HudTextStyles.title.copyWith(fontSize: 18, color: color)),
          const SizedBox(height: 4),
          Text(label, style: HudTextStyles.label.copyWith(fontSize: 9)),
        ],
      ),
    );
  }
}

class _PnlSparkline extends StatelessWidget {
  final List<BalanceSnapshot> history;
  final String? error;
  const _PnlSparkline({required this.history, required this.error});

  @override
  Widget build(BuildContext context) {
    if (history.length < 2) {
      return Container(
        height: 72,
        alignment: Alignment.center,
        decoration: hudGlowDecoration(glowRadius: 4, opacity: 0.15, borderRadius: 14, color: HudColors.textSecondary),
        child: Text(
          history.isEmpty ? (error ?? 'Not enough balance history for a chart yet.') : 'One more snapshot until the P&L chart can draw.',
          style: HudTextStyles.mono,
        ),
      );
    }
    // Oldest-to-newest for a left-to-right chart - the service returns
    // newest-first (matching balance_log's index order).
    final points = history.reversed.toList();
    return Container(
      height: 90,
      padding: const EdgeInsets.all(10),
      decoration: hudGlowDecoration(glowRadius: 6, opacity: 0.25, borderRadius: 14),
      child: CustomPaint(
        size: Size.infinite,
        painter: _SparklinePainter(points),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<BalanceSnapshot> points;
  _SparklinePainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    final values = points.map((p) => p.balance).toList();
    final minV = values.reduce((a, b) => a < b ? a : b);
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final range = (maxV - minV).abs() < 1e-9 ? 1.0 : (maxV - minV);

    double xFor(int i) => points.length == 1 ? 0 : size.width * i / (points.length - 1);
    double yFor(double v) => size.height - ((v - minV) / range) * size.height;

    final line = Path();
    for (var i = 0; i < points.length; i++) {
      final p = Offset(xFor(i), yFor(points[i].balance));
      if (i == 0) {
        line.moveTo(p.dx, p.dy);
      } else {
        line.lineTo(p.dx, p.dy);
      }
    }

    final fill = Path.from(line)
      ..lineTo(xFor(points.length - 1), size.height)
      ..lineTo(xFor(0), size.height)
      ..close();

    canvas.drawPath(
      fill,
      Paint()..color = HudColors.accent.withValues(alpha: 0.12)..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = HudColors.accentBright
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) => oldDelegate.points != points;
}

class _AgentCard extends StatelessWidget {
  final SurvivalAgent agent;
  final bool selected;
  final VoidCallback onTap;
  const _AgentCard({required this.agent, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = _agentStatusColor(agent);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 132,
        padding: const EdgeInsets.all(12),
        decoration: hudGlowDecoration(
          color: color,
          glowRadius: selected ? 14 : 6,
          opacity: selected ? 0.7 : 0.35,
          borderRadius: 14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color, boxShadow: [
                    BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: 8),
                  ]),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(agent.name, style: HudTextStyles.body.copyWith(fontWeight: FontWeight.w700, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(agent.role, style: HudTextStyles.mono.copyWith(fontSize: 10), maxLines: 2, overflow: TextOverflow.ellipsis),
            const Spacer(),
            Text(agent.status.toUpperCase(), style: HudTextStyles.label.copyWith(fontSize: 9, color: color)),
          ],
        ),
      ),
    );
  }
}

class _StrategyLeaderboard extends StatelessWidget {
  final List<Strategy> strategies;
  final String? error;
  const _StrategyLeaderboard({required this.strategies, required this.error});

  @override
  Widget build(BuildContext context) {
    if (strategies.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: hudGlowDecoration(glowRadius: 4, opacity: 0.15, borderRadius: 14, color: HudColors.textSecondary),
        child: Text(error ?? 'No strategies ranked yet.', style: HudTextStyles.mono),
      );
    }
    final sorted = [...strategies]..sort((a, b) {
        if (a.rank != null && b.rank != null) return a.rank!.compareTo(b.rank!);
        return b.successRate.compareTo(a.successRate);
      });
    return Column(
      children: sorted.take(5).map((s) {
        final pct = (s.successRate * (s.successRate <= 1 ? 100 : 1)).clamp(0, 100).round();
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: hudGlowDecoration(glowRadius: 4, opacity: 0.2, borderRadius: 12),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: HudColors.accentDim.withValues(alpha: 0.25), shape: BoxShape.circle),
                child: Text('${s.rank ?? '-'}', style: HudTextStyles.label.copyWith(fontSize: 11)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name, style: HudTextStyles.body.copyWith(fontWeight: FontWeight.w600)),
                    if (s.category != null)
                      Text(s.category!, style: HudTextStyles.mono.copyWith(fontSize: 10)),
                  ],
                ),
              ),
              Text('$pct%', style: HudTextStyles.title.copyWith(fontSize: 14, color: HudColors.success)),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _ConversationFeed extends StatelessWidget {
  final List<AgentConversationEntry> entries;
  const _ConversationFeed({required this.entries});

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: hudGlowDecoration(glowRadius: 4, opacity: 0.15, borderRadius: 14, color: HudColors.textSecondary),
        child: Text('No agent activity yet.', style: HudTextStyles.mono),
      );
    }
    return Column(
      children: entries.map((e) {
        final color = switch (e.priority) {
          'urgent' => HudColors.danger,
          'high' => HudColors.warning,
          'low' => HudColors.textSecondary,
          _ => HudColors.accent,
        };
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: hudGlowDecoration(color: color, glowRadius: 4, opacity: 0.25, borderRadius: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(e.agentName, style: HudTextStyles.label.copyWith(color: color, fontSize: 11)),
                  if (e.topic != null) ...[
                    const SizedBox(width: 8),
                    Text('#${e.topic}', style: HudTextStyles.mono.copyWith(fontSize: 10)),
                  ],
                  const Spacer(),
                  Text(DateFormat('HH:mm').format(e.createdAt), style: HudTextStyles.mono.copyWith(fontSize: 10)),
                ],
              ),
              const SizedBox(height: 6),
              Text(e.message, style: HudTextStyles.body),
            ],
          ),
        );
      }).toList(),
    );
  }
}
