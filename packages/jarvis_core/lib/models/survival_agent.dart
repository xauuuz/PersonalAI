/// One member of the Survival Agent / AGI network (e.g. "Jarvis",
/// "Survival") - a row from Supabase's `agents` table, surfaced via the
/// "Jarvis Agent Protocol" n8n workflow's `/jarvis-agents/list` endpoint.
/// Deliberately not named `Agent` - that name is already `AgentWorkflow`
/// (an n8n workflow shown in the old agent dashboard), a different concept.
class SurvivalAgent {
  final String id;
  final String name;
  final String role;
  final List<String> capabilities;
  final bool active;
  final String status;
  final DateTime? updatedAt;

  SurvivalAgent({
    required this.id,
    required this.name,
    required this.role,
    required this.capabilities,
    required this.active,
    required this.status,
    this.updatedAt,
  });

  factory SurvivalAgent.fromJson(Map<String, dynamic> json) => SurvivalAgent(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? 'Unnamed agent').toString(),
        role: (json['role'] ?? '').toString(),
        capabilities: (json['capabilities'] as List<dynamic>? ?? [])
            .map((c) => c.toString())
            .toList(),
        active: json['active'] == true,
        status: (json['status'] ?? 'idle').toString(),
        updatedAt: json['updated_at'] != null
            ? DateTime.tryParse(json['updated_at'].toString())
            : null,
      );
}
