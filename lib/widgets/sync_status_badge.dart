import 'package:flutter/material.dart';

import '../data/sync/sync_controller.dart';
import '../data/sync/sync_models.dart';
import '../theme.dart';

/// Compact status pill displaying the current multi-device sync state.
class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({
    super.key,
    required this.sync,
    this.onTap,
  });

  final SyncController sync;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: sync,
      builder: (context, _) {
        final style = _styleFor(sync.status);
        final pill = Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: style.background,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: style.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (sync.status == SyncDisplayStatus.syncing)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    valueColor: AlwaysStoppedAnimation<Color>(style.foreground),
                  ),
                )
              else
                Icon(style.icon, size: 14, color: style.foreground),
              const SizedBox(width: 5),
              Text(
                sync.statusLabel,
                style: ecoText(
                  size: 11,
                  weight: FontWeight.w700,
                  color: style.foreground,
                ),
              ),
            ],
          ),
        );

        if (onTap == null) return pill;
        return Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: pill),
        );
      },
    );
  }

  _BadgeStyle _styleFor(SyncDisplayStatus status) {
    switch (status) {
      case SyncDisplayStatus.synced:
        return const _BadgeStyle(
          icon: Icons.cloud_done_rounded,
          foreground: EcoColors.greenDeep,
          background: EcoColors.greenPale,
          border: Color(0xFFC6E9BF),
        );
      case SyncDisplayStatus.syncing:
        return const _BadgeStyle(
          icon: Icons.sync_rounded,
          foreground: EcoColors.blueDark,
          background: EcoColors.blueLight,
          border: Color(0xFFC8E0F5),
        );
      case SyncDisplayStatus.pending:
        return const _BadgeStyle(
          icon: Icons.cloud_upload_rounded,
          foreground: Color(0xFF9A6700),
          background: Color(0xFFFFF6DF),
          border: Color(0xFFF3DDA2),
        );
      case SyncDisplayStatus.offline:
        return const _BadgeStyle(
          icon: Icons.cloud_off_rounded,
          foreground: Color(0xFF666666),
          background: Color(0xFFEDEDED),
          border: Color(0xFFDADADA),
        );
      case SyncDisplayStatus.error:
        return const _BadgeStyle(
          icon: Icons.sync_problem_rounded,
          foreground: Color(0xFFD9534F),
          background: Color(0xFFFFECEC),
          border: Color(0xFFF2C4C4),
        );
      case SyncDisplayStatus.notSignedIn:
        return const _BadgeStyle(
          icon: Icons.cloud_outlined,
          foreground: Color(0xFF777777),
          background: Color(0xFFF2F2F2),
          border: Color(0xFFE0E0E0),
        );
    }
  }
}

class _BadgeStyle {
  const _BadgeStyle({
    required this.icon,
    required this.foreground,
    required this.background,
    required this.border,
  });

  final IconData icon;
  final Color foreground;
  final Color background;
  final Color border;
}
