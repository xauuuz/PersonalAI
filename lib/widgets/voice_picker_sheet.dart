import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';

/// Bottom sheet for picking a text-to-speech voice. There's no bundled
/// "movie JARVIS" voice — this lists whatever voices the device's TTS
/// engine exposes and lets the user preview/pick the closest match (the
/// controller auto-suggests an en-GB voice by default).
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
                      child: ListView.builder(
                        controller: scrollController,
                        itemCount: controller.availableVoices.length,
                        itemBuilder: (context, index) {
                          final voice = controller.availableVoices[index];
                          final selected =
                              voice['name'] == controller.selectedVoice?['name'];
                          return ListTile(
                            title: Text(
                              voice['name'] ?? 'Unknown',
                              style: HudTextStyles.body,
                            ),
                            subtitle: Text(
                              voice['locale'] ?? '',
                              style: HudTextStyles.mono,
                            ),
                            trailing: selected
                                ? const Icon(Icons.check_circle,
                                    color: HudColors.success)
                                : null,
                            onTap: () => controller.selectVoice(voice),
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
