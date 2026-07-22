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

  /// Whether the vector memory endpoints are enabled. Defaults to true.
  bool _memoryEnabled = true;

  /// Returns the current memory enabled state.
  bool get isMemoryEnabled => _memoryEnabled;

  ApiService({http.Client? client}) : _client = client ?? http.Client();

  /// Returns true if [baseUrl] does not contain the default n8n server IP.
  bool get hasCustomBaseUrl => !baseUrl.contains('63.250.60.211');

  /// Pings the backend health endpoint. Returns true if it responds OK.
  Future<bool> checkHealth() async {
    return (await checkHealthDetailed()) == null;
  }

  /// Same ping, but returns the actual failure reason instead of just a
  /// bool - the boot sequence shows this verbatim if the connection hasn't
  /// come up after 15 seconds, rather than a generic "something went wrong."
  /// Returns null on success.
  Future<String?> checkHealthDetailed() async {
    try {
      final res = await _client
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode >= 200 && res.statusCode < 300) return null;
      return 'Backend returned ${res.statusCode}';
    } catch (e) {
      return e.toString();
    }
  }

  /// Sends a text command to Jarvis and returns the reply text. Retries up
  /// to 3 times with a 2s delay before giving up - the n8n webhook is a
  /// single VPS hop away, so a transient network blip or cold-start delay
  /// shouldn't surface as a user-facing error on the first hiccup.
  Future<String> sendCommand(String message) async {
    const maxAttempts = 3;
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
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
      } catch (e) {
        lastError = e;
        if (attempt < maxAttempts) {
          await Future.delayed(const Duration(seconds: 2));
        }
      }
    }
    throw lastError is Exception ? lastError : ApiException(lastError.toString());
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

  /// Enables or disables the vector memory endpoints.
  void setMemoryEnabled(bool enabled) {
    _memoryEnabled = enabled;
  }

  /// Checks if the vector memory endpoints are reachable and returns a
  /// diagnostic message. Returns null on success, or an error string.
  Future<String?> checkMemoryEndpoints() async {
    if (!_memoryEnabled) {
      return 'Vector memory is disabled. Call setMemoryEnabled(true) to enable.';
    }
    try {
      // Test store endpoint with a minimal payload
      final storeRes = await _client
          .post(
            Uri.parse('$baseUrl/jarvis-memory-store'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'role': 'user', 'content': 'ping'}),
          )
          .timeout(const Duration(seconds: 10));
      if (storeRes.statusCode < 200 || storeRes.statusCode >= 300) {
        return 'Memory store returned ${storeRes.statusCode}: ${storeRes.body}';
      }

      // Test recall endpoint
      final recallRes = await _client
          .post(
            Uri.parse('$baseUrl/jarvis-memory-recall'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'query': 'ping', 'limit': 1}),
          )
          .timeout(const Duration(seconds: 10));
      if (recallRes.statusCode < 200 || recallRes.statusCode >= 300) {
        return 'Memory recall returned ${recallRes.statusCode}: ${recallRes.body}';
      }

      return null; // both endpoints healthy
    } catch (e) {
      return e.toString();
    }
  }

  void dispose() => _client.close();
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => message;
}
