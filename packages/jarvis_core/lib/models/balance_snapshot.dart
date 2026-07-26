/// One row from Supabase's `balance_log` table - a point-in-time snapshot
/// of the Survival Agent's finances, surfaced via `/jarvis-agents/balance`.
class BalanceSnapshot {
  final double revenue;
  final double costs;
  final double balance;
  final double? runwayDays;
  final DateTime recordedAt;

  BalanceSnapshot({
    required this.revenue,
    required this.costs,
    required this.balance,
    this.runwayDays,
    required this.recordedAt,
  });

  factory BalanceSnapshot.fromJson(Map<String, dynamic> json) => BalanceSnapshot(
        revenue: double.tryParse((json['revenue'] ?? 0).toString()) ?? 0,
        costs: double.tryParse((json['costs'] ?? 0).toString()) ?? 0,
        balance: double.tryParse((json['balance'] ?? 0).toString()) ?? 0,
        runwayDays: json['runway_days'] != null ? double.tryParse(json['runway_days'].toString()) : null,
        recordedAt: DateTime.tryParse((json['recorded_at'] ?? '').toString()) ?? DateTime.now(),
      );
}
