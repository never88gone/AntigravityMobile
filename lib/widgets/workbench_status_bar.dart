import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../state/app_controller.dart';
import '../theme/app_colors.dart';

/// 桌面工作台底部 26px IDE 级实时状态栏。
class WorkbenchStatusBar extends StatelessWidget {
  const WorkbenchStatusBar({
    super.key,
    required this.controller,
    required this.onJumpToHosts,
    required this.onOpenCliSettings,
  });

  final AppController controller;
  final VoidCallback onJumpToHosts;
  final VoidCallback onOpenCliSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final status = controller.hostStatus;
    final cliOk = status?.cliInstalled == true;
    final bridge = controller.bridgeServer;
    final wsPath = status?.workspacePath ?? '';
    final wsLabel = p.basename(wsPath).isEmpty ? wsPath : p.basename(wsPath);

    String modelLabel = controller.selectedModel.trim();
    if (modelLabel.isNotEmpty) {
      for (final m in controller.models) {
        if (m.id == modelLabel) {
          modelLabel = m.displayName;
          break;
        }
      }
    } else {
      modelLabel = '默认推理模型';
    }

    final accName =
        controller.activeAccount?.displayName ?? status?.activeAccountEmail ?? '未登录';
    final pct = controller.activeAccount?.quota?.fiveHourBucket?.remainingPercent;

    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.workbenchStatusBar
            : AppColors.lightWorkbenchStatusBar,
        border: Border(
          top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.45)),
        ),
      ),
      child: Row(
        children: [
          _statusItem(
            icon: Icons.circle,
            iconSize: 7,
            iconColor: cliOk ? AppColors.mintTeal : AppColors.dangerRed,
            label: cliOk
                ? 'Antigravity ${status!.cliVersion}'
                : '未定位 agy CLI',
            onTap: onOpenCliSettings,
            theme: theme,
          ),
          const SizedBox(width: 14),
          if (!controller.isUsingRemoteHost && bridge != null) ...[
            _statusItem(
              icon: Icons.wifi_tethering_rounded,
              iconSize: 12,
              iconColor: bridge.isRunning
                  ? AppColors.mintTeal
                  : theme.colorScheme.onSurfaceVariant,
              label: bridge.isRunning
                  ? 'LAN 代理 ${bridge.lanAddresses.isNotEmpty ? bridge.lanAddresses.first : "127.0.0.1"}:${bridge.port}'
                  : 'LAN 代理已停',
              onTap: onJumpToHosts,
              theme: theme,
            ),
            const SizedBox(width: 14),
          ],
          if (wsLabel.isNotEmpty)
            Flexible(
              child: _statusItem(
                icon: Icons.folder_open_rounded,
                iconSize: 12,
                iconColor: AppColors.orbitalGold,
                label: wsLabel,
                onTap: () => controller.workbench.setLeftTab(
                  1,
                  client: controller.client,
                  workspacePath: wsPath,
                ),
                theme: theme,
              ),
            ),
          const Spacer(),
          Text(
            '$modelLabel · ${controller.selectedMode.label} · $accName${pct != null ? " ($pct%)" : ""}',
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '⌘N 新对话 · ⏎ 发送 · ⇧⏎ 换行',
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              fontFamily: 'monospace',
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusItem({
    required IconData icon,
    required double iconSize,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
    required ThemeData theme,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: iconSize, color: iconColor),
            const SizedBox(width: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
