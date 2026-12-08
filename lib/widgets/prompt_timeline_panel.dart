import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// 右侧检查器 Tab 1：内联提示词时间线面板，展示并一键复用或导出当前对话全部用户提示词。
class PromptTimelinePanel extends StatelessWidget {
  const PromptTimelinePanel({
    super.key,
    required this.prompts,
    required this.isSending,
    required this.hasMessages,
    required this.onOpenPromptExport,
    required this.onSendPrompt,
  });

  final List<String> prompts;
  final bool isSending;
  final bool hasMessages;
  final VoidCallback onOpenPromptExport;
  final ValueChanged<String> onSendPrompt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 6),
          child: Row(
            children: [
              Text(
                '共 ${prompts.length} 条提示词',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: !hasMessages ? null : onOpenPromptExport,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                icon: const Icon(Icons.ios_share_rounded, size: 14),
                label: const Text('导出', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.3)),
        Expanded(
          child: prompts.isEmpty
              ? Center(
                  child: Text(
                    '选择或开始对话后\n自动抽取所有用户提示词',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: prompts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final prompt = prompts[idx];
                    return Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: theme.cardTheme.color,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: theme.dividerColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                '#${idx + 1}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'monospace',
                                  color: AppColors.coralRed,
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: '复制提示词',
                                onPressed: () => Clipboard.setData(
                                  ClipboardData(text: prompt),
                                ),
                                icon: const Icon(Icons.copy_rounded, size: 13),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 24,
                                  minHeight: 24,
                                ),
                              ),
                              IconButton(
                                tooltip: '复用发送',
                                onPressed: isSending
                                    ? null
                                    : () => onSendPrompt(prompt),
                                icon: const Icon(Icons.play_arrow_rounded, size: 15),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 24,
                                  minHeight: 24,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            prompt,
                            style: const TextStyle(fontSize: 12, height: 1.4),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
