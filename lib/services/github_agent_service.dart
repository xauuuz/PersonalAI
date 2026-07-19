import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../models/chat_message.dart';

/// Service that routes natural language queries about the xauuuz/PersonalAI
/// GitHub repo to the /jarvis-github n8n webhook and returns structured
/// responses.
///
/// This agent has unrestricted access to the repo via the GitHub API
/// (credential configured server-side in n8n) and uses DeepSeek to
/// interpret queries and format answers naturally.
///
/// Not yet wired into the chat UI, and the `/jarvis-github` webhook this
/// targets doesn't exist in n8n yet (confirmed: 404) - this class only
/// fixes the build (it referenced a ChatMessage constructor shape and an
/// ApiService.post() method that don't exist). Building the matching n8n
/// workflow and wiring this into JarvisController is separate follow-up
/// work, not done here.
class GitHubAgentService {
  static const _uuid = Uuid();

  /// The GitHub agent webhook, under the same n8n webhook base as the rest
  /// of the app's services.
  static const String _webhookUrl =
      'http://63.250.60.211:5678/webhook/jarvis-github';

  /// Checks whether [text] looks like a GitHub-related query that should be
  /// routed to this service instead of the main chat.
  static bool looksLikeGitHubQuery(String text) {
    final lower = text.toLowerCase().trim();
    // Keywords that strongly suggest a GitHub/repo query
    final githubKeywords = [
      'github',
      'repo',
      'repository',
      'release',
      'build',
      'ci',
      'action',
      'workflow',
      'commit',
      'pr',
      'pull request',
      'issue',
      'code',
      'source',
      'file',
      'readme',
      'changelog',
      'agent log',
      'version',
      'latest',
      'check github',
      'check repo',
      'what\'s on github',
      'show me the repo',
      'is the build',
      'is ci',
      'are the tests',
    ];
    return githubKeywords.any((keyword) => lower.contains(keyword));
  }

  /// Sends a natural language [query] about the repo to the GitHub agent
  /// webhook and returns the parsed response.
  ///
  /// Returns a [ChatMessage] with the agent's answer. On failure, returns
  /// an error message as a chat message.
  Future<ChatMessage> queryGitHub(String query) async {
    try {
      final response = await http
          .post(
            Uri.parse(_webhookUrl),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'query': query}),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final answer = body['answer'] as String? ?? 'No answer returned.';
        final data = body['data'];

        // Build a chat message with the answer; optionally include raw data
        // as a collapsible detail if present.
        String displayText = answer;
        if (data != null && data is Map && data.isNotEmpty) {
          // Append a summary of the data if useful, but keep it concise
          displayText += '\n\n_(Raw data available)_';
        }

        return ChatMessage(
          id: _uuid.v4(),
          text: displayText,
          sender: MessageSender.jarvis,
          timestamp: DateTime.now(),
        );
      } else {
        return ChatMessage(
          id: _uuid.v4(),
          text: 'GitHub agent returned an error (${response.statusCode}). Please try again later.',
          sender: MessageSender.jarvis,
          timestamp: DateTime.now(),
        );
      }
    } catch (e) {
      debugPrint('GitHubAgentService error: $e');
      return ChatMessage(
        id: _uuid.v4(),
        text: 'Sorry, I couldn\'t reach the GitHub agent. Make sure the n8n workflow is active and the webhook is configured.',
        sender: MessageSender.jarvis,
        timestamp: DateTime.now(),
      );
    }
  }
}
