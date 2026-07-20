import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

class HudMoreMenuItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const HudMoreMenuItem({required this.icon, required this.label, required this.onTap});
}

/// Bottom sheet holding whatever the minimal top bar (see HudAppBar) no
/// longer has room for - each app shell builds its own item list (Android
/// adds an update-checker entry Windows doesn't have) and calls
/// [HudMoreMenuSheet.show].
class HudMoreMenuSheet extends StatelessWidget {
  final List<HudMoreMenuItem> items;
  const HudMoreMenuSheet({super.key, required this.items});

  static void show(BuildContext context, List<HudMoreMenuItem> items) {
    showModalBottomSheet(
      context: context,
      backgroundColor: HudColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => HudMoreMenuSheet(items: items),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(color: HudColors.border, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 10),
          for (final item in items)
            ListTile(
              leading: Icon(item.icon, color: HudColors.accent),
              title: Text(item.label, style: HudTextStyles.body),
              onTap: () {
                Navigator.pop(context);
                item.onTap();
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
