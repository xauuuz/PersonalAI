import 'package:intl/intl.dart';
import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../services/music_service.dart';
import '../services/self_update_service.dart';
import '../theme/hud_theme.dart';
import 'error_highlight_text.dart';

class ChatBubble extends StatelessWidget {
  final ChatMessage message;

  const ChatBubble({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.sender == MessageSender.user;
    final isError = !isUser && looksLikeError(message.text);
    final spotifyLink =
        isUser ? null : MusicService.findSpotifyLink(message.text);
    final mergeLink =
        isUser ? null : SelfUpdateService.findMergeLink(message.text);

    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 320),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: hudGlowDecoration(
        color: isError ? HudColors.warning : (isUser ? HudColors.accentDim : HudColors.accent),
        glowRadius: 10,
        opacity: isUser ? 0.35 : 0.55,
        borderRadius: 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          isError
              ? ErrorHighlightText(text: message.text, baseStyle: HudTextStyles.body)
              : Text(message.text, style: HudTextStyles.body),
          if (spotifyLink != null) ...[
            const SizedBox(height: 8),
            _SpotifyChip(link: spotifyLink),
          ],
          if (mergeLink != null) ...[
            const SizedBox(height: 8),
            _MergeChip(link: mergeLink),
          ],
          const SizedBox(height: 4),
          Text(
            DateFormat('HH:mm').format(message.timestamp),
            style: HudTextStyles.mono.copyWith(fontSize: 10),
          ),
        ],
      ),
    );

    final avatar = _ArcReactorAvatar(active: !isUser);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: isUser
            ? [Flexible(child: bubble)]
            : [avatar, const SizedBox(width: 8), Flexible(child: bubble)],
      ),
    );
  }
}

class _SpotifyChip extends StatelessWidget {
  final String link;
  const _SpotifyChip({required this.link});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => MusicService.openLink(link),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: HudColors.success.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: HudColors.success.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.play_circle_fill, size: 16, color: HudColors.success),
            const SizedBox(width: 6),
            Text(
              'OPEN IN SPOTIFY',
              style: HudTextStyles.label
                  .copyWith(color: HudColors.success, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

class _MergeChip extends StatelessWidget {
  final String link;
  const _MergeChip({required this.link});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => SelfUpdateService.openMergeLink(link),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: HudColors.accentBright.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: HudColors.accentBright.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.merge_type, size: 16, color: HudColors.accentBright),
            const SizedBox(width: 6),
            Text(
              'TAP TO MERGE UPDATE',
              style: HudTextStyles.label
                  .copyWith(color: HudColors.accentBright, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArcReactorAvatar extends StatelessWidget {
  final bool active;
  const _ArcReactorAvatar({required this.active});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            HudColors.accentBright.withValues(alpha: active ? 0.9 : 0.4),
            HudColors.accent.withValues(alpha: active ? 0.6 : 0.2),
            HudColors.background,
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
        border: Border.all(
          color: HudColors.accent.withValues(alpha: 0.7),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: HudColors.accent.withValues(alpha: active ? 0.6 : 0.2),
            blurRadius: 10,
          ),
        ],
      ),
      child: const Center(
        child: Icon(Icons.circle, size: 6, color: Colors.white),
      ),
    );
  }
}
