import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/plan_node.dart';

/// Talks to the "Jarvis Plan Builder" n8n workflow: breaking a plain-English
/// request into typed nodes, and sending the built workflow to n8n to run.
class PlanService {
  static const String _base = 'http://63.250.60.211:5678/webhook/jarvis-plan';

  Future<List<PlanNode>> decompose(String command, List<PlanNode> existingNodes) async {
    final res = await http
        .post(
          Uri.parse('$_base/decompose'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'command': command,
            'existingNodes': existingNodes.map((n) => n.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Decompose failed (${res.statusCode})');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final rawNodes = (decoded['nodes'] as List?) ?? [];
    var counter = DateTime.now().microsecondsSinceEpoch;
    return rawNodes
        .whereType<Map<String, dynamic>>()
        .map((n) => PlanNode.fromJson(n, 'node-${counter++}'))
        .toList();
  }

  /// Sends the current node list to n8n and returns Jarvis's acknowledgment
  /// message. Honest scope note: this does not yet translate the abstract
  /// node list into a real, wired n8n workflow graph - the n8n side logs
  /// and acknowledges it, which is the real receipt this returns.
  Future<String> run(List<PlanNode> nodes) async {
    final res = await http
        .post(
          Uri.parse('$_base/run'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'nodes': nodes.map((n) => n.toJson()).toList()}),
        )
        .timeout(const Duration(seconds: 20));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Run failed (${res.statusCode})');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    return (decoded['message'] ?? 'Workflow sent.').toString();
  }
}
