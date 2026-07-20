import 'package:flutter/material.dart';
import 'package:jarvis_core/jarvis_core.dart';

import '../services/update_service.dart';

/// Version history / rollback view. Lets the user reinstall a past
/// release, with an honest caveat: Android refuses to install an APK with
/// a lower version code than what's currently running
/// (`INSTALL_FAILED_VERSION_DOWNGRADE`), so this only works after
/// uninstalling the current app first. A real rollback needs CI to cut a
/// *new*, higher-numbered release containing the old code.
class VersionHistorySheet extends StatefulWidget {
  const VersionHistorySheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: HudColors.surface,
      isScrollControlled: true,
      builder: (_) => const VersionHistorySheet(),
    );
  }

  @override
  State<VersionHistorySheet> createState() => _VersionHistorySheetState();
}

class _VersionHistorySheetState extends State<VersionHistorySheet> {
  final _updateService = UpdateService();
  List<UpdateInfo>? _releases;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final releases = await _updateService.listReleases();
    if (mounted) setState(() => _releases = releases);
  }

  @override
  Widget build(BuildContext context) {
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
                    const Icon(Icons.history, color: HudColors.accent),
                    const SizedBox(width: 10),
                    Text('VERSION HISTORY', style: HudTextStyles.title),
                  ],
                ),
              ),
              if (UpdateService.versionCheckUrl.isEmpty)
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Self-update isn\'t configured, so there\'s no '
                        'release history to show. See the README\'s '
                        '"Self-update pipeline" section.',
                        style: HudTextStyles.mono,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    'Reinstalling an older build may require uninstalling '
                    'the current app first — Android blocks installing a '
                    'lower version number over a newer one.',
                    style: HudTextStyles.mono.copyWith(color: HudColors.warning),
                  ),
                ),
                const SizedBox(height: 8),
                if (_releases == null)
                  const Expanded(
                    child: Center(
                      child: CircularProgressIndicator(color: HudColors.accent),
                    ),
                  )
                else if (_releases!.isEmpty)
                  Expanded(
                    child: Center(
                      child: Text('No releases found.', style: HudTextStyles.mono),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: _releases!.length,
                      itemBuilder: (context, index) {
                        final release = _releases![index];
                        return ListTile(
                          title: Text(release.version, style: HudTextStyles.body),
                          subtitle: Text(
                            release.notes.isEmpty ? '(no release notes)' : release.notes,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: HudTextStyles.mono,
                          ),
                          trailing: TextButton(
                            onPressed: () => _updateService.downloadAndInstall(release),
                            child: const Text('REINSTALL'),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
