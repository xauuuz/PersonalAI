import 'package:flutter/material.dart';

import '../models/app_surface.dart';
import '../screens/agent_chat_screen.dart';
import '../screens/build_screen.dart';
import '../screens/home_screen.dart';
import '../screens/network_screen.dart';
import '../screens/plan_screen.dart';

/// There is no nav bar and no swipe gesture between Command/Plan/Build -
/// [surface] (driven by JarvisController.currentSurface, itself driven by
/// ScreenIntentService reading what the user says or types) is the only
/// thing that decides what's showing. Switching dissolves the outgoing
/// screen into the incoming one rather than cutting or sliding, since
/// there's no persistent chrome (tabs, a back arrow) to anchor a directional
/// transition against.
class AppSurfaceShell extends StatelessWidget {
  final AppSurface surface;

  const AppSurfaceShell({super.key, required this.surface});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey(surface),
        child: switch (surface) {
          AppSurface.command => const HomeScreen(),
          AppSurface.plan => const PlanScreen(),
          AppSurface.build => const BuildScreen(),
          AppSurface.network => const NetworkScreen(),
          AppSurface.agentChat => const AgentChatScreen(),
        },
      ),
    );
  }
}
