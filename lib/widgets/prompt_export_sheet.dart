import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_message.dart';
import '../services/conversation_context_builder.dart';
import '../theme/app_colors.dart';

/// 导出与查看当前会话全部用户提示词及对话记录的弹窗面板。
class PromptExportSheet extends StatelessWidget {
  const PromptExportSheet({
    super.key,
    required this.conversationId,
    required this.messages,
    required this.onUsePrompt,
  });

  final String? conversationId;
  final List<ChatMessage> messages;
  final void Function(String prompt) onUsePrompt;

  String _buildAllPromptsText(List<ChatMessage> prompts) {
    return prompts
        .asMap()
        .entries
        .map((e) => '### Prompt #${e.key + 1}\n${e.value.content.trim()}')
        .join('\n\n');
  }

  String _buildMarkdownTranscript() {
    final buf = StringBuffer();
    if (conversationId != null && conversationId!.isNotEmpty) {
      buf.writeln('# 会话记录 ($conversationId)\n');
    }
    for (final m in messages) {
      if (m.role == 'system') continue;
      final label = m.role == 'user' ? '## 用户提示词' : '## AI 回复';
      buf.writeln(label);
      if (m.content.trim().isNotEmpty) {
        buf.writeln(m.content.trim());
      } else if (m.steps.isNotEmpty) {
        buf.writeln('（包含 ${m.steps.length} 条工具/思考轨迹）');
      }
      buf.writeln();
    }
    return buf.toString().trim();
  }

  Future<void> _copyText(BuildContext context, String label, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制$label')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prompts = ConversationContextBuilder.extractUserPrompts(messages);

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
              child: Row(
                children: [
                  const Icon(Icons.text_snippet_outlined,
                      color: AppColors.orbitalGold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '对话提示词清单 (${prompts.length})',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: prompts.isEmpty
                        ? null
                        : () => _copyText(
                              context,
                              '全部提示词',
                              _buildAllPromptsText(prompts),
                            ),
                    icon: const Icon(Icons.copy_all_rounded, size: 17),
                    label: const Text('复制全部提示词'),
                  ),
                  OutlinedButton.icon(
                    onPressed: messages.isEmpty
                        ? null
                        : () => _copyText(
                              context,
                              '完整 Markdown 对话记录',
                              _buildMarkdownTranscript(),
                            ),
                    icon: const Icon(Icons.description_outlined, size: 17),
                    label: const Text('导出完整对话记录'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: prompts.isEmpty
                  ? Center(
                      child: Text(
                        '当前会话暂无已提取的用户提示词',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: prompts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final item = prompts[idx];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Chip(
                                      label: Text('Prompt #${idx + 1}'),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      tooltip: '复制该提示词',
                                      icon: const Icon(Icons.copy_rounded,
                                          size: 18),
                                      onPressed: () => _copyText(
                                        context,
                                        'Prompt #${idx + 1}',
                                        item.content,
                                      ),
                                    ),
                                    TextButton.icon(
                                      onPressed: () {
                                        Navigator.of(context).pop();
                                        onUsePrompt(item.content);
                                      },
                                      icon: const Icon(Icons.send_rounded,
                                          size: 16),
                                      label: const Text('发送复用'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                SelectableText(
                                  item.content,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
