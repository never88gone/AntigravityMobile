import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import 'account_quick_switcher_sheet.dart';
import 'pairing_qr_dialog.dart';
import 'workbench_compact_bar.dart';

/// 工作台顶部导航与控制栏：宽屏展示 IDE 级项目/Antigravity/代理控制条，窄屏保持移动端防溢出顶栏。
class WorkbenchTopBar extends StatelessWidget {
  const WorkbenchTopBar({
    super.key,
    required this.controller,
    required this.isWide,
    required this.onOpenPrompts,
    required this.onOpenHistory,
    required this.onJumpToHosts,
    required this.onOpenCliSettings,
  });

  final AppController controller;
  final bool isWide;
  final VoidCallback onOpenPrompts;
  final VoidCallback onOpenHistory;
  final VoidCallback onJumpToHosts;
  final VoidCallback onOpenCliSettings;

  Future<void> _pickWorkspace(BuildContext context) async {
    final uri = await FilePicker.pickDirectory(
      dialogTitle: '选择 Antigravity 工作区目录',
    );
    if (uri == null) return;
    final path = uri.toFilePath();
    if (path.isNotEmpty) {
      await controller.setWorkspace(path);
    }
  }

  void _showPairingQrDialog(BuildContext context) {
    final server = controller.bridgeServer;
    if (server == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => PairingQrDialog(
        server: server,
        onJumpToHosts: onJumpToHosts,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final status = controller.hostStatus;
    final workspacePath = status?.workspacePath ?? '';
    final activeAcc = controller.activeAccount;
    final accountName =
        activeAcc?.displayName ?? status?.activeAccountEmail ?? '未登录';
    final fiveHourPct = activeAcc?.quota?.fiveHourBucket?.remainingPercent;

    if (!isWide) {
      return WorkbenchCompactBar(
        controller: controller,
        workspacePath: workspacePath,
        accountName: accountName,
        fiveHourPct: fiveHourPct,
        onOpenPrompts: onOpenPrompts,
        onOpenHistory: onOpenHistory,
      );
    }

    final cliOk = status?.cliInstalled == true;
    final cliLabel = cliOk
        ? 'agy ${status!.cliVersion.isEmpty ? "就绪" : status.cliVersion}'
        : '未定位 agy';
    final bridge = controller.bridgeServer;
    final ideAvailable = controller.workbench.detectedIdeAppPath != null;

    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.workbenchToolbar : AppColors.lightSurface,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.45)),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: controller.workbench.showLeftDock ? '收起左栏 (⌘B)' : '展开左栏 (⌘B)',
            onPressed: () => controller.workbench.toggleLeftDock(),
            icon: Icon(
              controller.workbench.showLeftDock
                  ? Icons.view_sidebar_rounded
                  : Icons.view_sidebar_outlined,
              size: 18,
            ),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: 4),
          _buildWorkspacePicker(context, theme, workspacePath),
          const SizedBox(width: 8),
          if (!controller.isUsingRemoteHost && ideAvailable) ...[
            Tooltip(
              message: '在 Antigravity IDE 中打开当前工作区',
              child: OutlinedButton.icon(
                onPressed: workspacePath.isEmpty
                    ? null
                    : () => controller.workbench
                        .openWorkspaceInIde(workspacePath),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 30),
                  side: BorderSide(
                    color: theme.dividerColor.withValues(alpha: 0.5),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 14),
                label: const Text('打开 IDE', style: TextStyle(fontSize: 12)),
              ),
            ),
            const SizedBox(width: 6),
          ],
          InkWell(
            onTap: () => cliOk
                ? controller.workbench.setRightTab(0)
                : onOpenCliSettings(),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                color: (cliOk ? AppColors.mintTeal : AppColors.dangerRed)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: (cliOk ? AppColors.mintTeal : AppColors.dangerRed)
                      .withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    size: 7,
                    color: cliOk ? AppColors.mintTeal : AppColors.dangerRed,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    cliLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'monospace',
                      color: cliOk ? AppColors.mintTeal : AppColors.dangerRed,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!controller.isUsingRemoteHost && bridge != null) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: bridge.isRunning
                  ? '局域网代理运行中 (${bridge.lanAddresses.isNotEmpty ? bridge.lanAddresses.first : "127.0.0.1"}:${bridge.port})，点击扫码配对'
                  : '局域网代理已暂停',
              child: InkWell(
                onTap: () => _showPairingQrDialog(context),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: theme.dividerColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.qr_code_2_rounded,
                        size: 14,
                        color: bridge.isRunning
                            ? AppColors.mintTeal
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        bridge.isRunning ? '代理 :${bridge.port}' : '代理未开',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const Spacer(),
          if (controller.client != null) ...[
            _buildAccountChip(context, theme, accountName, fiveHourPct),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '查看与输出对话提示词 (⌘L)',
              onPressed: controller.messages.isEmpty ? null : onOpenPrompts,
              icon: const Icon(Icons.text_snippet_outlined, size: 17),
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              tooltip: '新建会话 (⌘N)',
              onPressed:
                  controller.isSending ? null : controller.startNewConversation,
              icon: const Icon(Icons.add_comment_outlined, size: 17),
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              tooltip: controller.workbench.showRightInspector
                  ? '隐藏 Antigravity 面板 (⌘I)'
                  : '显示 Antigravity 面板 (⌘I)',
              onPressed: () => controller.workbench.toggleRightInspector(),
              icon: Icon(
                controller.workbench.showRightInspector
                    ? Icons.vertical_split_rounded
                    : Icons.vertical_split_outlined,
                size: 17,
                color: controller.workbench.showRightInspector
                    ? AppColors.coralRed
                    : null,
              ),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWorkspacePicker(
    BuildContext context,
    ThemeData theme,
    String workspacePath,
  ) {
    final base = p.basename(workspacePath);
    final label = base.isEmpty ? (workspacePath.isEmpty ? '选择工作区' : workspacePath) : base;
    return PopupMenuButton<String>(
      tooltip: workspacePath.isEmpty ? '切换工作区目录' : '当前工作区: $workspacePath',
      onSelected: (val) {
        if (val == '__pick__') {
          _pickWorkspace(context);
        } else {
          controller.setWorkspace(val);
        }
      },
      itemBuilder: (_) => [
        if (!controller.isUsingRemoteHost && controller.isDesktopHostSupported)
          const PopupMenuItem(
            value: '__pick__',
            child: Row(
              children: [
                Icon(Icons.folder_open_rounded, size: 16),
                SizedBox(width: 8),
                Text('浏览并选择本地项目目录…'),
              ],
            ),
          ),
        if (controller.recentWorkspaces.isNotEmpty) const PopupMenuDivider(),
        ...controller.recentWorkspaces.take(10).map(
              (ws) => PopupMenuItem(
                value: ws,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.basename(ws).isEmpty ? ws : p.basename(ws),
                      style: TextStyle(
                        fontWeight: ws == workspacePath
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: ws == workspacePath ? AppColors.coralRed : null,
                      ),
                    ),
                    Text(
                      ws,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
      child: Container(
        height: 30,
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: theme.dividerColor.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.folder_rounded,
              size: 14,
              color: AppColors.orbitalGold,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 3),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 15),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountChip(
    BuildContext context,
    ThemeData theme,
    String accountName,
    int? fiveHourPct,
  ) {
    return InkWell(
      onTap: () {
        showModalBottomSheet<void>(
          context: context,
          builder: (_) => AccountQuickSwitcherSheet(controller: controller),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppColors.coralRed.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.switch_account_rounded,
              size: 14,
              color: AppColors.coralRed,
            ),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Text(
                accountName,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (fiveHourPct != null) ...[
              const SizedBox(width: 4),
              Text(
                '$fiveHourPct%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: fiveHourPct >= 20
                      ? AppColors.mintTeal
                      : AppColors.dangerRed,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
