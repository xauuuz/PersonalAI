import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/agent_conversation_entry.dart';
import '../models/balance_snapshot.dart';
import '../models/strategy.dart';
import '../models/survival_agent.dart';

/// Talks to the "Jarvis Agent Protocol" n8n workflow - the coordinator for
/// the Survival Agent / AGI network (see SURVIVAL_AGENT.md). Backs the
/// Network screen: agent registry, inter-agent conversation feed, message
/// injection, balance/runway history, and the strategy leaderboard.
class SurvivalAgentService {
  static const String _base = 'http://63.250.60.211:5678/webhook/jarvis-agents';

  final http.Client _client;
  SurvivalAgentService({http.Client? client}) : _client = client ?? http.Client();

  Future<List<SurvivalAgent>> listAgents() async {
    final res = await _client.get(Uri.parse('$_base/list')).timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SurvivalAgentException('Agent list returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final agents = (decoded['agents'] as List<dynamic>? ?? []);
    return agents.map((a) => SurvivalAgent.fromJson(a as Map<String, dynamic>)).toList();
  }

  Future<List<AgentConversationEntry>> conversations({String? agentName, int limit = 50}) async {
    final query = <String, String>{'limit': '$limit'};
    if (agentName != null && agentName.isNotEmpty) query['agent_name'] = agentName;
    final uri = Uri.parse('$_base/conversations').replace(queryParameters: query);
    final res = await _client.get(uri).timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SurvivalAgentException('Conversation feed returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final rows = (decoded['conversations'] as List<dynamic>? ?? []);
    return rows.map((r) => AgentConversationEntry.fromJson(r as Map<String, dynamic>)).toList();
  }

  /// Posts a message into the network - used both by Jarvis internally and
  /// by the Network screen's own input bar (Paulo injecting a message,
  /// [agentName] is `'Paulo'` in that case).
  Future<List<String>> sendMessage({
    required String agentName,
    required String message,
    String? topic,
    String priority = 'normal',
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_base/message'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'agent_name': agentName,
            'message': message,
            'topic': topic,
            'priority': priority,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SurvivalAgentException('Message post returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    return (decoded['notify'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
  }

  /// Recent `balance_log` rows, newest first - the runway strip and the
  /// P&L sparkline both read from this.
  ///
  /// NOTE: `/jarvis-agents/balance` is not live on "Jarvis Agent Protocol"
  /// yet - only `list`/`message`/`conversations` shipped in Phase 2. This
  /// throws a clear [SurvivalAgentException] until that read endpoint is
  /// added (needs n8n access to wire up); the Network screen treats that
  /// as "no data yet" rather than crashing.
  Future<List<BalanceSnapshot>> balanceHistory({int limit = 30}) async {
    final uri = Uri.parse('$_base/balance').replace(queryParameters: {'limit': '$limit'});
    final res = await _client.get(uri).timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SurvivalAgentException('Balance history returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final rows = (decoded['balance'] as List<dynamic>? ?? []);
    return rows.map((r) => BalanceSnapshot.fromJson(r as Map<String, dynamic>)).toList();
  }

  /// Ranked `strategies` rows for the leaderboard.
  ///
  /// Same caveat as [balanceHistory]: `/jarvis-agents/strategies` isn't
  /// live yet either.
  Future<List<Strategy>> strategies() async {
    final res = await _client.get(Uri.parse('$_base/strategies')).timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SurvivalAgentException('Strategy list returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final rows = (decoded['strategies'] as List<dynamic>? ?? []);
    return rows.map((r) => Strategy.fromJson(r as Map<String, dynamic>)).toList();
  }

  void dispose() => _client.close();
}

class SurvivalAgentException implements Exception {
  final String message;
  SurvivalAgentException(this.message);
  @override
  String toString() => message;
}
