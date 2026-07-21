import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  String? _baseUrl;
  String? _apiKey;

  String get baseUrl => _baseUrl ?? '';
  String get apiKey => _apiKey ?? '';

  void configure({required String baseUrl, required String apiKey}) {
    _baseUrl = baseUrl;
    _apiKey = apiKey;
  }

  Future<Map<String, dynamic>> sendCommand({
    required String message,
    String? conversationId,
    String? userId,
  }) async {
    final url = Uri.parse('$baseUrl/jarvis-chat');
    final headers = _buildHeaders();
    final body = jsonEncode({
      'message': message,
      if (conversationId != null) 'conversationId': conversationId,
      if (userId != null) 'userId': userId,
    });

    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        final response = await http
            .post(url, headers: headers, body: body)
            .timeout(const Duration(seconds: 30));
        if (response.statusCode == 200) {
          return jsonDecode(response.body) as Map<String, dynamic>;
        } else {
          throw HttpException(
            'sendCommand failed with status ${response.statusCode}: ${response.body}',
          );
        }
      } catch (e) {
        if (attempt == 2) rethrow;
        await Future.delayed(const Duration(seconds: 2));
      }
    }
    throw const HttpException('sendCommand failed after 3 retries');
  }

  Future<Map<String, dynamic>> post({
    required String endpoint,
    Map<String, dynamic>? body,
  }) async {
    final url = Uri.parse('$baseUrl$endpoint');
    final headers = _buildHeaders();
    final response = await http
        .post(url, headers: headers, body: body != null ? jsonEncode(body) : null)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } else {
      throw HttpException(
        'POST $endpoint failed with status ${response.statusCode}: ${response.body}',
      );
    }
  }

  Future<Map<String, dynamic>> get({
    required String endpoint,
  }) async {
    final url = Uri.parse('$baseUrl$endpoint');
    final headers = _buildHeaders();
    final response = await http
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } else {
      throw HttpException(
        'GET $endpoint failed with status ${response.statusCode}: ${response.body}',
      );
    }
  }

  /// Checks if the n8n health endpoint is reachable.
  Future<bool> checkHealth() async {
    try {
      final url = Uri.parse('$baseUrl/jarvis-health');
      final response = await http
          .get(url, headers: _buildHeaders())
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Diagnostic method to verify memory store and recall webhooks are reachable.
  /// Returns a map with status for each endpoint.
  Future<Map<String, dynamic>> checkMemoryEndpoints() async {
    final results = <String, dynamic>{};

    // Test memory store endpoint
    try {
      final storeUrl = Uri.parse('$baseUrl/jarvis-memory/store');
      final storeResponse = await http
          .post(
            storeUrl,
            headers: _buildHeaders(),
            body: jsonEncode({
              'text': 'diagnostic ping',
              'type': 'diagnostic',
            }),
          )
          .timeout(const Duration(seconds: 10));
      results['store'] = {
        'reachable': true,
        'statusCode': storeResponse.statusCode,
        'body': storeResponse.body.length > 200
            ? '${storeResponse.body.substring(0, 200)}...'
            : storeResponse.body,
      };
    } catch (e) {
      results['store'] = {
        'reachable': false,
        'error': e.toString(),
      };
    }

    // Test memory recall endpoint
    try {
      final recallUrl = Uri.parse('$baseUrl/jarvis-memory/recall');
      final recallResponse = await http
          .post(
            recallUrl,
            headers: _buildHeaders(),
            body: jsonEncode({'query': 'diagnostic ping'}),
          )
          .timeout(const Duration(seconds: 10));
      results['recall'] = {
        'reachable': true,
        'statusCode': recallResponse.statusCode,
        'body': recallResponse.body.length > 200
            ? '${recallResponse.body.substring(0, 200)}...'
            : recallResponse.body,
      };
    } catch (e) {
      results['recall'] = {
        'reachable': false,
        'error': e.toString(),
      };
    }

    return results;
  }

  Map<String, String> _buildHeaders() {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_apiKey != null && _apiKey!.isNotEmpty) {
      headers['X-API-Key'] = _apiKey!;
    }
    return headers;
  }
}
