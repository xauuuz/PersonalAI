import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/agent_workflow.dart';

class ApiService {
  /// The main chat backend. This is the "Jarvis Main Chat" n8n workflow
  /// (id TBanBbEw1TtLLoc8) — a tool-using DeepSeek agent with real GitHub
  /// repo access, a fetch_url tool, and the ability to trigger the
  /// self-update pipeline — not the old Node.js server on port 3000, which
  /// had no tool-calling and no visibility into what the self-update
  /// pipeline was doing. See README's "Main chat backend" section.
  static const String baseUrl = 'http://63.250.60.211:5678/webhook';
  static const String n8nUrl = 'http://63.250.60.211:5678';

  /// Supplied at build time via `--dart-define=N8N_API_KEY=...` so it never
  /// lives in source control. It still ends up compiled into the shipped
  /// binary and can be extracted by anyone with the APK/EXE (that's true of
  /// any client-embedded secret) — keeping it out of git only protects
  /// against it leaking via the repo itself. See README's "Backend wiring"
  /// section for the full build command.
  static const String n8nApiKey = String.fromEnvironment('N8N_API_KEY');

  final http.Client _client;

  ApiService({http.Client? client}) : _client = client ?? http.Client();

  /// Returns true if [baseUrl] does not contain the default n8n server IP.
  bool get hasCustomBaseUrl => !baseUrl.contains('63.250.60.211');

  /// Pings the backend health endpoint. Returns true if it responds OK.
  Future<bool> checkHealth() async {
    try {
      final res = await _client
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 6));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  /// Sends a text command to Jarvis and returns the reply text.
  Future<String> sendCommand(String message) async {
    final res = await _client
        .post(
          Uri.parse('$baseUrl/jarvis-chat'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'message': message}),
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException('Backend returned ${res.statusCode}: ${res.body}');
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    return (decoded['message'] ?? '').toString();
  }

  /// Fetches active n8n workflows for the agent dashboard.
  Future<List<AgentWorkflow>> fetchWorkflows() async {
    final res = await _client.get(
      Uri.parse('$n8nUrl/api/v1/workflows'),
      headers: const {'X-N8N-API-KEY': n8nApiKey},
    ).timeout(const Duration(seconds: 10));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException('n8n returned ${res.statusCode}: ${res.body}');
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final data = (decoded['data'] as List<dynamic>? ?? []);
    return data
        .map((e) => AgentWorkflow.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Returns a self-descriptive string identifying this service.
  static String describeSelf() => 'JARVIS Personal AI Butler';

  /// Returns a short version label for display purposes.
  static String shortVersionLabel() => 'v1';

  void dispose() => _client.close();
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => message;
}
