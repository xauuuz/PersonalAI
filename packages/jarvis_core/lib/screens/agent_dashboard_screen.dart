import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';
import '../widgets/calendar_timeline_node.dart';

class AgentDashboardScreen extends StatelessWidget {
  const AgentDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<JarvisController>(
      builder: (context, controller, _) {
        return Column(
          children: [
            const CalendarTimelineNode(),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: HudColors.border)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.hub, color: HudColors.accent),
                  const SizedBox(width: 10),
                  Text('ACTIVE AGENTS', style: HudTextStyles.title),
                  const Spacer(),
                  IconButton(
                    onPressed: controller.refreshAgents,
                    icon: const Icon(Icons.refresh, color: HudColors.accent),
                  ),
                ],
              ),
            ),
            Expanded(
              child: controller.agents.isEmpty
                  ? Center(
                      child: Text(
                        'No workflows found on n8n instance',
                        style: HudTextStyles.mono,
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: controller.agents.length,
                      itemBuilder: (context, index) {
                        final agent = controller.agents[index];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: hudGlowDecoration(
                            color: agent.active
                                ? HudColors.success
                                : HudColors.textSecondary,
                            opacity: agent.active ? 0.5 : 0.2,
                            glowRadius: agent.active ? 12 : 4,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                agent.active
                                    ? Icons.play_circle_fill
                                    : Icons.pause_circle_filled,
                                color: agent.active
                                    ? HudColors.success
                                    : HudColors.textSecondary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(agent.name,
                                        style: HudTextStyles.body),
                                    const SizedBox(height: 2),
                                    Text(
                                      agent.active ? 'ACTIVE' : 'INACTIVE',
                                      style: HudTextStyles.label.copyWith(
                                        color: agent.active
                                            ? HudColors.success
                                            : HudColors.textSecondary,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
