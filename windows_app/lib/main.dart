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
                    const Text('J. MARK 2'),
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
