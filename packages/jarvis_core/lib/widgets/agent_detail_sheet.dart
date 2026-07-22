import 'package:intl/intl.dart';
import 'package:flutter/material.dart';

import '../models/orbital_agent.dart';
import '../theme/hud_theme.dart';

/// What tapping a bare status dot on [ReactorCore] opens - the name and
/// status the dot itself no longer carries as a label.
class AgentDetailSheet extends StatelessWidget {
  final OrbitalAgent agent;
  const AgentDetailSheet({super.key, required this.agent});

  static Future<void> show(BuildContext context, OrbitalAgent agent) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: HudColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AgentDetailSheet(agent: agent),
    );
  }

  String get _statusLabel {
    switch (agent.status) {
      case AgentNodeStatus.green:
        return 'ONLINE';
      case AgentNodeStatus.yellow:
        return 'WORKING';
      case AgentNodeStatus.red:
        return 'ERROR';
      case AgentNodeStatus.grey:
        return 'OFFLINE';
    }
  }

  @override
  Widget build(BuildContext context) {
    final workflow = agent.workflow;
    final updatedAt = workflow.updatedAt;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: agent.status.color,
                    boxShadow: [
                      BoxShadow(color: agent.status.color.withValues(alpha: 0.6), blurRadius: 10),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    workflow.name,
                    style: HudTextStyles.title.copyWith(fontSize: 18),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _DetailRow(label: 'STATUS', value: _statusLabel, valueColor: agent.status.color),
            if (updatedAt != null)
              _DetailRow(label: 'LAST UPDATED', value: DateFormat('MMM d, HH:mm').format(updatedAt)),
            _DetailRow(label: 'WORKFLOW ID', value: workflow.id),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _DetailRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: HudTextStyles.label.copyWith(fontSize: 10)),
          ),
          Expanded(
            child: Text(
              value,
              style: HudTextStyles.mono.copyWith(color: valueColor ?? HudColors.textPrimary),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
