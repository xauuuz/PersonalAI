import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_surface.dart';
import '../models/plan_node.dart';
import '../services/plan_service.dart';
import '../services/screen_intent_service.dart';
import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';

/// Plan: speak or type an automation request, Jarvis breaks it into typed
/// nodes (trigger/agent/action/output). Tap a node to edit it, drag to
/// reorder, long-press to delete. Run sends the workflow to n8n.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  final _planService = PlanService();
  final _textController = TextEditingController();
  final List<PlanNode> _nodes = [];
  String _status = 'Workflow ready. Tell me what to add - e.g. "watch for new devices" or "notify me on Slack".';
  bool _busy = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _submit(String text) async {
    if (text.trim().isEmpty || _busy) return;

    // A plan-keyword match here is real content ("plan a workflow that...")
    // - only "go back"/"build" are actually navigation while already on
    // this screen.
    final target = ScreenIntentService.detectTarget(text);
    if (target != null && target != AppSurface.plan) {
      _textController.clear();
      context.read<JarvisController>().goToSurface(target);
      return;
    }

    _textController.clear();
    setState(() {
      _busy = true;
      _status = 'Breaking that down...';
    });
    try {
      final newNodes = await _planService.decompose(text, _nodes);
      setState(() {
        _nodes.addAll(newNodes);
        _status = newNodes.isEmpty
            ? "Couldn't turn that into any steps - try rephrasing."
            : 'Added ${newNodes.length} step${newNodes.length == 1 ? '' : 's'}. Tell me what else to add, or tap Run.';
      });
    } catch (e) {
      setState(() => _status = 'Could not reach the workflow builder: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useMic(JarvisController controller) async {
    final text = await controller.listenOnce();
    if (text != null && mounted) await _submit(text);
  }

  Future<void> _run() async {
    if (_nodes.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _status = 'Sending to n8n...';
    });
    try {
      final message = await _planService.run(_nodes);
      setState(() => _status = message);
    } catch (e) {
      setState(() => _status = 'Run failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editNode(PlanNode node) async {
    final titleController = TextEditingController(text: node.title);
    final subtitleController = TextEditingController(text: node.subtitle);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: HudColors.surfaceElevated,
        title: Text('Edit ${node.type.label} step', style: HudTextStyles.body),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              style: HudTextStyles.body,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: subtitleController,
              style: HudTextStyles.body,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('SAVE')),
        ],
      ),
    );
    if (saved == true) {
      setState(() {
        node.title = titleController.text.trim().isEmpty ? node.title : titleController.text.trim();
        node.subtitle = subtitleController.text.trim();
      });
    }
  }

  void _deleteNode(PlanNode node) {
    setState(() {
      _nodes.remove(node);
      _status = 'Removed "${node.title}".';
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<JarvisController>();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('WORKFLOWS', style: HudTextStyles.title.copyWith(fontSize: 22, letterSpacing: 4)),
                    const SizedBox(height: 4),
                    Text(
                      'design agents · plan apps · organize ideas',
                      style: HudTextStyles.mono.copyWith(color: HudColors.accentDim),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _nodes.isEmpty || _busy ? null : _run,
                style: TextButton.styleFrom(
                  backgroundColor: HudColors.surfaceElevated,
                  foregroundColor: HudColors.success,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                ),
                child: const Text('RUN'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _nodes.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      'No steps yet. Say or type a command below and Jarvis will build the workflow.',
                      textAlign: TextAlign.center,
                      style: HudTextStyles.mono,
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  itemCount: _nodes.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setState(() {
                      final item = _nodes.removeAt(oldIndex);
                      _nodes.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, index) {
                    final node = _nodes[index];
                    return _PlanNodeCard(
                      key: ValueKey(node.id),
                      node: node,
                      onTap: () => _editNode(node),
                      onLongPress: () => _deleteNode(node),
                    );
                  },
                ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          padding: const EdgeInsets.all(14),
          decoration: hudGlowDecoration(glowRadius: 8, opacity: 0.25, borderRadius: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.wb_sunny_outlined, size: 16, color: HudColors.accentBright),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_status, style: HudTextStyles.mono.copyWith(color: HudColors.textPrimary)),
              ),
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
                onPressed: _busy ? null : () => _useMic(controller),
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
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Tell J. MARK 1 to build...',
                      hintStyle: TextStyle(color: HudColors.textSecondary),
                    ),
                    onSubmitted: _submit,
                    textInputAction: TextInputAction.send,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _busy ? null : () => _submit(_textController.text),
                icon: Icon(
                  Icons.arrow_forward,
                  color: _busy ? HudColors.textSecondary : HudColors.accent,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlanNodeCard extends StatelessWidget {
  final PlanNode node;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _PlanNodeCard({
    super.key,
    required this.node,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final color = node.type.color;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(node.type.icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(node.title,
                        style: HudTextStyles.body.copyWith(fontWeight: FontWeight.w700)),
                    if (node.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(node.subtitle,
                          style: HudTextStyles.mono.copyWith(color: HudColors.textSecondary)),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(node.type.label, style: HudTextStyles.label.copyWith(color: color, fontSize: 10)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
