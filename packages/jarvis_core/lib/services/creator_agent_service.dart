import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/build_file.dart';
import '../models/creator_observation.dart';

/// Talks to the "Jarvis Creator Agent" n8n workflow - a silent thinking
/// partner that watches what's being built in Creator Mode and occasionally
/// makes a one-sentence observation. Called after every generate request;
/// failures are swallowed by the caller since this is a nice-to-have, never
/// something that should interrupt or block building.
class CreatorAgentService {
  static const String _url = 'http://63.250.60.211:5678/webhook/jarvis-creator';

  Future<CreatorObservation> observe({
    required String userMessage,
    required String projectContext,
    required List<BuildFile> currentFiles,
  }) async {
    final res = await http
        .post(
          Uri.parse(_url),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userMessage': userMessage,
            'projectContext': projectContext,
            'currentFiles': currentFiles.map((f) => f.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 20));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Creator Agent failed (${res.statusCode})');
    }
    return CreatorObservation.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }
}
