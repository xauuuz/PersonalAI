import 'package:flutter/material.dart';

import '../models/approval_request.dart';
import '../theme/hud_theme.dart';

class ApprovalCard extends StatelessWidget {
  final ApprovalRequest request;
  final VoidCallback onApprove;
  final VoidCallback onDeny;

  const ApprovalCard({
    super.key,
    required this.request,
    required this.onApprove,
    required this.onDeny,
  });

  @override
  Widget build(BuildContext context) {
    final isSelfUpdate = request.kind == ApprovalKind.selfUpdate;
    final icon = isSelfUpdate ? Icons.system_update_alt : Icons.warning_amber_rounded;
    final label = isSelfUpdate ? 'SELF-UPDATE REQUEST' : 'APPROVAL REQUIRED';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: hudGlowDecoration(
        color: HudColors.warning,
        glowRadius: 16,
        opacity: 0.7,
        borderRadius: 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: HudColors.warning, size: 18),
              const SizedBox(width: 8),
              Text(label,
                  style: HudTextStyles.label
                      .copyWith(color: HudColors.warning)),
            ],
          ),
          const SizedBox(height: 10),
          Text('"${request.message}"', style: HudTextStyles.body),
          const SizedBox(height: 6),
          Text(request.reason, style: HudTextStyles.mono),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onDeny,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: HudColors.danger,
                    side: const BorderSide(color: HudColors.danger),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('DENY'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: onApprove,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HudColors.accent,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('APPROVE'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
