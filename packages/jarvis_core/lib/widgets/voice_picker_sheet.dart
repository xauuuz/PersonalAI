import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';

/// Bottom sheet for picking a text-to-speech voice. There's no bundled
/// "movie JARVIS" voice — this lists whatever voices the device's TTS
/// engine exposes and lets the user preview/pick the closest match. Voices
/// matching [JarvisController.looksJarvisLike] (calm British-English male,
/// closest to Paul Bettany's read) get a star badge and sort to the top -
/// the controller also auto-selects one of these by default when no voice
/// has been chosen yet.
class VoicePickerSheet extends StatelessWidget {
  const VoicePickerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: HudColors.surface,
      isScrollControlled: true,
      builder: (_) => const VoicePickerSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<JarvisController>(
      builder: (context, controller, _) {
        return SafeArea(
          child: DraggableScrollableSheet(
            initialChildSize: 0.6,
            maxChildSize: 0.9,
            minChildSize: 0.4,
            expand: false,
            builder: (context, scrollController) {
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.record_voice_over,
                            color: HudColors.accent),
                        const SizedBox(width: 10),
                        Text('JARVIS VOICE', style: HudTextStyles.title),
                        const Spacer(),
                        IconButton(
                          onPressed: controller.previewVoice,
                          icon: const Icon(Icons.play_circle_outline,
                              color: HudColors.accent),
                          tooltip: 'Preview',
                        ),
                      ],
                    ),
                  ),
                  if (controller.availableVoices.isEmpty)
                    Expanded(
                      child: Center(
                        child: Text(
                          'No system voices found on this device.',
                          style: HudTextStyles.mono,
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          // Recommended (closest to the movie JARVIS - a calm
                          // British-English male voice) sorted to the top,
                          // so it's the first thing browsable rather than
                          // buried in whatever order the OS reports voices.
                          final voices = [...controller.availableVoices]..sort((a, b) {
                              final ra = controller.looksJarvisLike(a) ? 0 : 1;
                              final rb = controller.looksJarvisLike(b) ? 0 : 1;
                              return ra.compareTo(rb);
                            });
                          return ListView.builder(
                            controller: scrollController,
                            itemCount: voices.length,
                            itemBuilder: (context, index) {
                              final voice = voices[index];
                              final selected =
                                  voice['name'] == controller.selectedVoice?['name'];
                              final recommended = controller.looksJarvisLike(voice);
                              return ListTile(
                                title: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        voice['name'] ?? 'Unknown',
                                        style: HudTextStyles.body,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (recommended) ...[
                                      const SizedBox(width: 8),
                                      const Icon(Icons.star, size: 14, color: HudColors.accentBright),
                                    ],
                                  ],
                                ),
                                subtitle: Text(
                                  recommended
                                      ? '${voice['locale'] ?? ''} · JARVIS-like'
                                      : voice['locale'] ?? '',
                                  style: HudTextStyles.mono.copyWith(
                                    color: recommended ? HudColors.accentBright : HudColors.textSecondary,
                                  ),
                                ),
                                trailing: selected
                                    ? const Icon(Icons.check_circle,
                                        color: HudColors.success)
                                    : null,
                                onTap: () => controller.selectVoice(voice),
                              );
                            },
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
