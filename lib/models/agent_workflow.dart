class AgentWorkflow {
  final String id;
  final String name;
  final bool active;
  final DateTime? updatedAt;

  AgentWorkflow({
    required this.id,
    required this.name,
    required this.active,
    this.updatedAt,
  });

  factory AgentWorkflow.fromJson(Map<String, dynamic> json) => AgentWorkflow(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? 'Unnamed workflow').toString(),
        active: json['active'] == true,
        updatedAt: json['updatedAt'] != null
            ? DateTime.tryParse(json['updatedAt'].toString())
            : null,
      );
}
