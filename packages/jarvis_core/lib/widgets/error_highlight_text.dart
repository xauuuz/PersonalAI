import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

/// True when [text] reads like a raw error/exception message - Jarvis
/// passes failures through verbatim rather than paraphrasing them, so chat
/// replies occasionally carry a real stack-style message straight from a
/// failed action (network scan, self-update, an API call).
bool looksLikeError(String text) {
  return RegExp(r'\b(Exception|Error|failed)\b', caseSensitive: false).hasMatch(text);
}

/// Renders error text with its trailing detail - e.g. Dart's own
/// "(at character 1) ^" position marker - pulled out in the warning color,
/// mirroring how Dart's own exception messages point at the failure instead
/// of just dumping a wall of red text.
class ErrorHighlightText extends StatelessWidget {
  final String text;
  final TextStyle baseStyle;
  final TextAlign textAlign;

  const ErrorHighlightText({
    super.key,
    required this.text,
    required this.baseStyle,
    this.textAlign = TextAlign.start,
  });

  @override
  Widget build(BuildContext context) {
    final match = RegExp(r'(\([^)]*\)\s*\^?)\s*$').firstMatch(text);
    if (match == null) {
      return Text(text, style: baseStyle.copyWith(color: HudColors.warning), textAlign: textAlign);
    }
    final prefix = text.substring(0, match.start);
    final detail = match.group(1)!;
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          TextSpan(text: prefix),
          TextSpan(
            text: detail,
            style: baseStyle.copyWith(color: HudColors.warning, fontWeight: FontWeight.w600),
          ),
        ],
      ),
      textAlign: textAlign,
    );
  }
}
