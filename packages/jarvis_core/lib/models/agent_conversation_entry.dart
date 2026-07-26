/// One row from Supabase's `agent_conversations` table - a message an
/// agent (or Paulo, injected from the Network screen) posted to the
/// network, surfaced via `/jarvis-agents/conversations`.
class AgentConversationEntry {
  final String id;
  final String agentName;
  final String message;
  final String? topic;
  final String priority;
  final DateTime createdAt;

  AgentConversationEntry({
    required this.id,
    required this.agentName,
    required this.message,
    this.topic,
    required this.priority,
    required this.createdAt,
  });

  factory AgentConversationEntry.fromJson(Map<String, dynamic> json) => AgentConversationEntry(
        id: (json['id'] ?? '').toString(),
        agentName: (json['agent_name'] ?? 'unknown').toString(),
        message: (json['message'] ?? '').toString(),
        topic: json['topic']?.toString(),
        priority: (json['priority'] ?? 'normal').toString(),
        createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ?? DateTime.now(),
      );
}
