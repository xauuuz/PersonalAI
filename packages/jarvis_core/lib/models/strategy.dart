/// One row from Supabase's `strategies` table - a ranked revenue playbook
/// entry, surfaced via `/jarvis-agents/strategies` for the leaderboard.
class Strategy {
  final String id;
  final String name;
  final String? description;
  final String? category;
  final double successRate;
  final int? rank;
  final DateTime? lastUsed;

  Strategy({
    required this.id,
    required this.name,
    this.description,
    this.category,
    required this.successRate,
    this.rank,
    this.lastUsed,
  });

  factory Strategy.fromJson(Map<String, dynamic> json) => Strategy(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? 'Unnamed strategy').toString(),
        description: json['description']?.toString(),
        category: json['category']?.toString(),
        successRate: double.tryParse((json['success_rate'] ?? 0).toString()) ?? 0,
        rank: json['rank'] != null ? int.tryParse(json['rank'].toString()) : null,
        lastUsed: json['last_used'] != null ? DateTime.tryParse(json['last_used'].toString()) : null,
      );
}
