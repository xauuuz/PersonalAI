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
  bool _booted = false;
  String _versionLabel = '';

  @override
  void initState() {
    super.initState();
    unawaited(_loadVersionLabel());
  }

  Future<void> _loadVersionLabel() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    // Dropped the leading "v" and major version number on purpose - shown
    // right after the "J. MARK 1" title, ".4.18" reads as a continuation of
    // that trailing "1" (matching the design), not a standalone version tag.
    final version = info.version;
    final dot = version.indexOf('.');
    setState(() => _versionLabel = dot >= 0 ? version.substring(dot) : version);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdate() async {
    UpdateInfo? update;
    String? error;
    try {
      update = await _updateService.checkForUpdate();
    } catch (e) {
      error = e.toString();
    }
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

  void _showMoreMenu(BuildContext context) {
    HudMoreMenuSheet.show(context, [
      HudMoreMenuItem(
        icon: Icons.hub_outlined,
        label: 'Agent Dashboard',
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AgentDashboardScreen())),
      ),
      HudMoreMenuItem(
        icon: Icons.record_voice_over,
        label: 'Jarvis Voice',
        onTap: () => VoicePickerSheet.show(context),
      ),
      HudMoreMenuItem(
        icon: Icons.wb_sunny_outlined,
        label: 'Morning Briefing',
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BriefingScreen())),
      ),
      HudMoreMenuItem(
        icon: Icons.work_outline,
        label: 'Job Matches',
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JobMatchesScreen())),
      ),
      HudMoreMenuItem(
        icon: Icons.settings_ethernet,
        label: 'API Registry',
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ApiManagerScreen())),
      ),
      HudMoreMenuItem(
        icon: Icons.system_update_alt,
        label: 'Check for Updates',
        onTap: _checkForUpdate,
      ),
      HudMoreMenuItem(
        icon: Icons.history,
        label: 'Version History',
        onTap: () => VersionHistorySheet.show(context),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (!_booted) {
      return BootSequenceView(
        controller: context.read<JarvisController>(),
        onComplete: () => setState(() => _booted = true),
      );
    }

    final controller = context.watch<JarvisController>();
    return Scaffold(
      appBar: HudAppBar(
        title: 'J. MARK 1',
        versionLabel: _versionLabel,
        statusColor: controller.statusHudColor,
        agentCount: controller.activeAgentCount,
        onTitleTap: () => _showMoreMenu(context),
        onToggleVoice: controller.toggleVoiceOnlyMode,
        voiceOnlyMode: controller.voiceOnlyMode,
        onToggleConversationView: (_page == 0 && !controller.voiceOnlyMode)
            ? controller.toggleShowFullConversation
            : null,
        showingFullConversation: controller.showFullConversation,
      ),
      body: MainNavShell(
        pageController: _pageController,
        currentPage: _page,
        onPageChanged: (i) => setState(() => _page = i),
        unlocked: controller.creatorModeUnlocked,
      ),
    );
  }
}
