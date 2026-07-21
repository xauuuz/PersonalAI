import 'dart:async';

import 'package:flutter/material.dart';
import 'package:jarvis_core/jarvis_core.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JarvisApp());
}

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      // No push param - JarvisController falls back to
      // NoopPushNotificationHandler. Firebase (remote push) is Android-only;
      // see the repo README for why it doesn't build on Windows at all.
      create: (_) => JarvisController()..init(),
      child: MaterialApp(
        title: 'J. Mark 2',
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
    // Kept as the full "v1.4.18" here (unlike the phone build) - "J. MARK 2"
    // ends in "2", not "1", so dropping the major version number would make
    // ".4.18" read as a misleading "2.4.18" continuation of the title.
    setState(() => _versionLabel = 'v${info.version}');
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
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
        title: 'J. MARK 2',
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
