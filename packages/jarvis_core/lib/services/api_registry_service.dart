import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/api_entry.dart';

/// Talks to the "API Registry" n8n workflow. That workflow stores actual
/// credential values in n8n's own encrypted credential store (via n8n's
/// own REST API) - this client never sends or receives a raw secret value
/// once an entry is saved, only metadata (name/category/status).
class ApiRegistryService {
  static const String _base = 'http://63.250.60.211:5678/webhook';

  Future<List<ApiEntry>> listApis() async {
    final res = await http
        .get(Uri.parse('$_base/apis'))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiRegistryException('Registry returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (decoded['apis'] as List<dynamic>? ?? []);
    return list
        .map((e) => ApiEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Directly adds and connects a new API - used by this in-app form,
  /// where tapping "Add" already *is* your confirmation. (Jarvis, in
  /// chat, uses a separate stage/confirm flow instead, since a chat
  /// message alone shouldn't be enough to save a real credential.)
  Future<void> addApi({
    required String name,
    required String key,
    required ApiCategory category,
    String? testEndpoint,
  }) async {
    final res = await http
        .post(
          Uri.parse('$_base/apis'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'name': name,
            'key': key,
            'category': apiCategoryToString(category),
            'testEndpoint': testEndpoint,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 || res.statusCode >= 300 || decoded['error'] == true) {
      throw ApiRegistryException(
          (decoded['message'] ?? 'Could not add $name.').toString());
    }
  }

  Future<void> deleteApi(String name) async {
    final res = await http
        .delete(Uri.parse('$_base/apis-delete?name=${Uri.encodeComponent(name)}'))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiRegistryException('Could not remove $name.');
    }
  }

  /// Pings the API's configured test endpoint and returns 'online',
  /// 'offline', or 'no_test_endpoint' (nothing configured to test against).
  Future<String> testApi(String name) async {
    final res = await http
        .get(Uri.parse('$_base/apis/test?name=${Uri.encodeComponent(name)}'))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiRegistryException('Test call failed for $name.');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    return (decoded['status'] ?? 'untested').toString();
  }
}

class ApiRegistryException implements Exception {
  final String message;
  ApiRegistryException(this.message);

  @override
  String toString() => message;
}
