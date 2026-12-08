import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import 'antigravity_control_panel.dart';
import 'file_preview_panel.dart';
import 'prompt_timeline_panel.dart';

/// 桌面工作台右侧「Antigravity 操控中心 & 检查器」容器：切换操控、提示词与文件代码预览。
class WorkbenchRightInspector extends StatelessWidget {
  const WorkbenchRightInspector({
    super.key,
    required this.controller,
    required this.onJumpToHosts,
    required this.onOpenCliSettings,
    required this.onOpenPromptExport,
    required this.onSendPrompt,
  });

  final AppController controller;
  final VoidCallback onJumpToHosts;
  final VoidCallback onOpenCliSettings;
  final VoidCallback onOpenPromptExport;
  final ValueChanged<String> onSendPrompt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final wb = controller.workbench;
    final prompts = controller.messages
        .where((m) => m.role == 'user' && m.content.trim().isNotEmpty)
        .map((m) => m.content)
        .toList();

    return Container(
      width: 308,
      decoration: BoxDecoration(
        color: isDark ? AppColors.workbenchSidebar : AppColors.lightWorkbenchSidebar,
        border: Border(
          left: BorderSide(color: theme.dividerColor.withValues(alpha: 0.45)),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: WidgetStateProperty.all(
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      ),
                    ),
                    segments: [
                      const ButtonSegment(
                        value: 0,
                        label: Text('操控', style: TextStyle(fontSize: 11.5)),
                      ),
                      ButtonSegment(
                        value: 1,
                        label: Text(
                          '提示词 (${prompts.length})',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      const ButtonSegment(
                        value: 2,
                        label: Text('预览', style: TextStyle(fontSize: 11.5)),
                      ),
                    ],
                    selected: {wb.rightTab},
                    onSelectionChanged: (s) => wb.setRightTab(s.first),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: '折叠右侧检查器 (⌘I)',
                  onPressed: () => wb.toggleRightInspector(false),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.35)),
          if (wb.actionFeedback.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              color: (wb.actionIsError ? AppColors.dangerRed : AppColors.mintTeal)
                  .withValues(alpha: 0.14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      wb.actionFeedback,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: wb.actionIsError
                            ? AppColors.dangerRed
                            : AppColors.mintTeal,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: wb.clearFeedback,
                    icon: const Icon(Icons.close_rounded, size: 13),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                  ),
                ],
              ),
            ),
          Expanded(
            child: switch (wb.rightTab) {
              0 => AntigravityControlPanel(
                  controller: controller,
                  onJumpToHosts: onJumpToHosts,
                  onOpenCliSettings: onOpenCliSettings,
                ),
              1 => PromptTimelinePanel(
                  prompts: prompts,
                  isSending: controller.isSending,
                  hasMessages: controller.messages.isNotEmpty,
                  onOpenPromptExport: onOpenPromptExport,
                  onSendPrompt: onSendPrompt,
                ),
              _ => FilePreviewPanel(controller: controller),
            },
          ),
        ],
      ),
    );
  }
}
