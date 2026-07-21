import 'package:flutter/material.dart';

import '../screens/build_screen.dart';
import '../screens/home_screen.dart';
import '../screens/plan_screen.dart';
import '../theme/hud_theme.dart';

/// The three primary surfaces - Command (reactor + agents + chat), Plan
/// (workflow node builder), Build (creator mode) - reachable by swipe
/// (via the shared PageController) or by tapping the bottom nav bar, per
/// spec: "accessible via bottom nav or swipe."
///
/// Plan/Build (and the nav bar itself) stay hidden until [unlocked] - only
/// Command is reachable before then, with swiping disabled too so there's
/// no way to land on a page the nav bar doesn't show. See
/// JarvisController.creatorModeUnlocked/CreatorModeIntentService for how
/// that flips to true.
class MainNavShell extends StatelessWidget {
  final PageController pageController;
  final int currentPage;
  final ValueChanged<int> onPageChanged;
  final bool unlocked;

  const MainNavShell({
    super.key,
    required this.pageController,
    required this.currentPage,
    required this.onPageChanged,
    required this.unlocked,
  });

  void _goTo(int index) {
    pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: PageView(
            controller: pageController,
            onPageChanged: onPageChanged,
            physics: unlocked ? null : const NeverScrollableScrollPhysics(),
            children: unlocked
                ? const [HomeScreen(), PlanScreen(), BuildScreen()]
                : const [HomeScreen()],
          ),
        ),
        if (unlocked) _BottomNav(current: currentPage, onSelect: _goTo),
      ],
    );
  }
}

class _BottomNav extends StatelessWidget {
  final int current;
  final ValueChanged<int> onSelect;

  const _BottomNav({required this.current, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: HudColors.surface,
        border: Border(top: BorderSide(color: HudColors.border)),
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
      child: Row(
        children: [
          _NavItem(
            icon: Icons.blur_circular,
            label: 'COMMAND',
            selected: current == 0,
            onTap: () => onSelect(0),
          ),
          _NavItem(
            icon: Icons.account_tree_outlined,
            label: 'PLAN',
            selected: current == 1,
            onTap: () => onSelect(1),
          ),
          _NavItem(
            icon: Icons.view_in_ar_outlined,
            label: 'BUILD',
            selected: current == 2,
            onTap: () => onSelect(2),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? HudColors.accentBright : HudColors.textSecondary;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(height: 4),
              Text(label, style: HudTextStyles.label.copyWith(fontSize: 9, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
