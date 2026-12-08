import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import 'account_quick_switcher_sheet.dart';

/// 移动端/窄屏模式下使用的防溢出紧凑顶栏，确保 iOS/Android 端不产生像素越界。
class WorkbenchCompactBar extends StatelessWidget {
  const WorkbenchCompactBar({
    super.key,
    required this.controller,
    required this.workspacePath,
    required this.accountName,
    required this.fiveHourPct,
    required this.onOpenPrompts,
    required this.onOpenHistory,
  });

  final AppController controller;
  final String workspacePath;
  final String accountName;
  final int? fiveHourPct;
  final VoidCallback onOpenPrompts;
  final VoidCallback onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.25)),
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(
              'assets/branding/app_icon_1024.png',
              width: 28,
              height: 28,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        controller.client == null
                            ? '未连接主机'
                            : (controller.isUsingRemoteHost
                                ? '遥控: ${controller.activeRemoteHost?.name ?? "远程电脑"}'
                                : '本机 Antigravity'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (controller.activeConversationId != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.coralRed.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          controller.activeConversationId!.substring(0, 6),
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.coralRed,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (workspacePath.isNotEmpty)
                  Text(
                    workspacePath,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (controller.client != null) ...[
            InkWell(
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
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.6),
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
                      constraints: const BoxConstraints(maxWidth: 64),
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
                        '${fiveHourPct!}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: fiveHourPct! >= 20
                              ? AppColors.mintTeal
                              : AppColors.dangerRed,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 2),
            IconButton(
              tooltip: '查看与输出对话提示词',
              onPressed: controller.messages.isEmpty ? null : onOpenPrompts,
              icon: const Icon(Icons.text_snippet_outlined, size: 19),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            IconButton(
              tooltip: '历史 AI 对话',
              onPressed: controller.isSending ? null : onOpenHistory,
              icon: const Icon(Icons.history_rounded, size: 19),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            IconButton(
              tooltip: '开启新会话',
              onPressed:
                  controller.isSending ? null : controller.startNewConversation,
              icon: const Icon(Icons.add_comment_outlined, size: 19),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
          ],
        ],
      ),
    );
  }
}
