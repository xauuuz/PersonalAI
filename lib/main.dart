import 'dart:async';

import 'package:flutter/material.dart';
import 'package:jarvis_core/jarvis_core.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'services/push_notification_service.dart';
import 'services/update_service.dart';
import 'widgets/version_history_sheet.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JarvisApp());
}

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) {
        // Push notifications need their own NotificationService instance
        // handed in explicitly so the one JarvisController posts local
        // notifications through is the SAME one FCM messages notify
        // through, not two independent instances.
        final notifications = NotificationService();
        return JarvisController(
          notifications: notifications,
          push: FirebasePushNotificationService(notifications),
        )..init();
      },
      child: MaterialApp(
        title: 'J. Mark 1',
        debugShowCheckedModeBanner: false,
        theme: buildHudTheme(),
        home: const JarvisRoot(),
      ),
    );
  }
}

class JarvisRoot extends StatefulWidget {
  const JarvisRoot({super.key});

  @override
  State<JarvisRoot> createState() => _JarvisRootState();
}

class _JarvisRootState extends State<JarvisRoot> {
  final _pageController = PageController();
  final _updateService = UpdateService();
  int _page = 0;
  bool _checkingUpdate = false;
  String _versionLabel = '';

  @override
  void initState() {
    super.initState();
    unawaited(_loadVersionLabel());
  }

  Future<void> _loadVersionLabel() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _versionLabel = 'v${info.version}');
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdate() async {
    setState(() => _checkingUpdate = true);
    UpdateInfo? update;
    String? error;
    try {
      update = await _updateService.checkForUpdate();
    } catch (e) {
      error = e.toString();
    }
    setState(() => _checkingUpdate = false);

    if (!mounted) return;

    if (UpdateService.versionCheckUrl.isEmpty) {
      _showUpdateDialog(
        title: 'Self-update not configured',
        body: "No release feed is wired up yet, so there's nothing to "
            'check against. See the README\'s "Self-update pipeline" '
            'section for what needs to be set up first.',
      );
      return;
    }
    if (error != null) {
      _showUpdateDialog(title: 'Update check failed', body: error);
      return;
    }
    if (update == null) {
      _showUpdateDialog(
        title: "You're up to date",
        body: 'JARVIS is already on the latest version.',
      );
      return;
    }

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: HudColors.surface,
        title: Text('Update available: ${update!.version}',
            style: HudTextStyles.body),
        content: Text(update.notes, style: HudTextStyles.mono),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('LATER'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _updateService.downloadAndInstall(update!);
            },
            child: const Text('DOWNLOAD & INSTALL'),
          ),
        ],
      ),
    );
  }

  void _showUpdateDialog({required String title, required String body}) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: HudColors.surface,
        title: Text(title, style: HudTextStyles.body),
        content: Text(body, style: HudTextStyles.mono),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Consumer<JarvisController>(
          builder: (context, controller, _) {
            final statusColor = controller.statusHudColor;
            return Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: statusColor,
                    boxShadow: [
                      BoxShadow(color: statusColor.withValues(alpha: 0.8), blurRadius: 8),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('J. MARK 1'),
                    if (_versionLabel.isNotEmpty)
                      Text(
                        _versionLabel,
                        style: HudTextStyles.label.copyWith(fontSize: 9, letterSpacing: 1.2),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
        actions: [
          GestureDetector(
            onLongPress: () => VersionHistorySheet.show(context),
            child: IconButton(
              icon: _checkingUpdate
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: HudColors.accent,
                      ),
                    )
                  : const Icon(Icons.system_update_alt, color: HudColors.accent),
              tooltip: 'Check for updates (hold for version history)',
              onPressed: _checkingUpdate ? null : _checkForUpdate,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.record_voice_over, color: HudColors.accent),
            tooltip: 'Jarvis voice',
            onPressed: () => VoicePickerSheet.show(context),
          ),
          IconButton(
            icon: const Icon(Icons.wb_sunny_outlined, color: HudColors.accent),
            tooltip: 'Morning briefing',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BriefingScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.work_outline, color: HudColors.accent),
            tooltip: 'Job matches',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const JobMatchesScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_ethernet, color: HudColors.accent),
            tooltip: 'API registry',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ApiManagerScreen()),
            ),
          ),
          IconButton(
            icon: Icon(
              _page == 0 ? Icons.hub_outlined : Icons.chat_bubble_outline,
              color: HudColors.accent,
            ),
            tooltip: _page == 0 ? 'Agent dashboard' : 'Chat',
            onPressed: () {
              final target = _page == 0 ? 1 : 0;
              _pageController.animateToPage(
                target,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
              );
            },
          ),
        ],
      ),
      body: PageView(
        controller: _pageController,
        onPageChanged: (i) => setState(() => _page = i),
        children: const [
          HomeScreen(),
          AgentDashboardScreen(),
        ],
      ),
    );
  }
}
