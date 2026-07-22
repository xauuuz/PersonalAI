import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/build_file.dart';
import '../models/chat_message.dart';
import '../models/creator_conversation_result.dart';

/// Talks to the "Jarvis Creator Agent" n8n workflow - the conversational
/// gate in front of Creator Mode's actual file generation. Every message
/// the user sends in Build goes through here first: Jarvis asks up to a
/// couple of clarifying questions, then signals it's ready to build with a
/// full brief for `BuildService.generate` to act on.
class CreatorAgentService {
  static const String _url = 'http://63.250.60.211:5678/webhook/jarvis-creator';

  Future<CreatorConversationResult> converse({
    required List<ChatMessage> conversation,
    required List<BuildFile> currentFiles,
  }) async {
    final res = await http
        .post(
          Uri.parse(_url),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'conversation': conversation
                .map((m) => {
                      'role': m.sender == MessageSender.user ? 'user' : 'assistant',
                      'content': m.text,
                    })
                .toList(),
            'currentFiles': currentFiles.map((f) => f.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Creator Agent failed (${res.statusCode})');
    }
    return CreatorConversationResult.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }
}
