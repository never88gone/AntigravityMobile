import 'package:flutter/material.dart';

import '../models/conversation_summary.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';

/// 对话台快速弹出的历史 AI 对话抽屉：支持关键字搜索、刷新与点击恢复上下文对话内容。
class ConversationHistorySheet extends StatefulWidget {
  const ConversationHistorySheet({
    super.key,
    required this.controller,
    this.onSelected,
  });

  final AppController controller;
  final VoidCallback? onSelected;

  @override
  State<ConversationHistorySheet> createState() =>
      _ConversationHistorySheetState();
}

class _ConversationHistorySheetState extends State<ConversationHistorySheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _refreshing = false;
  String _sourceFilter = 'all';

  @override
  void initState() {
    super.initState();
    if (widget.controller.conversations.isEmpty) {
      _refresh();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    await widget.controller.refreshConversations();
    if (mounted) setState(() => _refreshing = false);
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$m-$d $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: ListenableBuilder(
          listenable: ctrl,
          builder: (context, _) {
            final query = _searchCtrl.text.trim().toLowerCase();
            final items = ctrl.conversations.where((c) {
              if (_sourceFilter == 'cli' && !c.isCli) return false;
              if (_sourceFilter == 'ide' && c.isCli) return false;
              if (query.isEmpty) return true;
              return c.title.toLowerCase().contains(query) ||
                  c.id.toLowerCase().contains(query) ||
                  c.workspace.toLowerCase().contains(query) ||
                  c.preview.toLowerCase().contains(query);
            }).toList();

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.history_rounded,
                          color: AppColors.coralRed),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '历史 AI 对话 (${ctrl.conversations.length})',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (_refreshing)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        IconButton(
                          tooltip: '刷新历史对话',
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded, size: 19),
                      hintText: '搜索对话标题、项目路径或关键词...',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      _buildFilterChip('all', '全部'),
                      const SizedBox(width: 8),
                      _buildFilterChip('cli', 'CLI 操控'),
                      const SizedBox(width: 8),
                      _buildFilterChip('ide', 'IDE 原生'),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: Text(
                            query.isEmpty ? '暂无历史对话记录' : '没有匹配的历史对话',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, idx) =>
                              _buildConversationTile(context, theme, items[idx]),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildConversationTile(
    BuildContext context,
    ThemeData theme,
    ConversationSummary item,
  ) {
    final isCurrent = widget.controller.activeConversationId == item.id;
    final subParts = <String>[
      if (item.updatedAt != null) _formatTime(item.updatedAt),
      if (item.workspace.isNotEmpty) item.workspace,
      if (item.preview.isNotEmpty && item.preview != item.title) item.preview,
    ];

    return Card(
      child: ListTile(
        leading: Icon(
          isCurrent ? Icons.mark_chat_read_rounded : Icons.forum_outlined,
          color: isCurrent ? AppColors.mintTeal : AppColors.coralRed,
        ),
        title: Row(
          children: [
            Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: (item.isCli ? AppColors.coralRed : AppColors.mintTeal)
                    .withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                item.isCli ? 'CLI' : 'IDE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  color: item.isCli ? AppColors.coralRed : AppColors.mintTeal,
                ),
              ),
            ),
            Expanded(
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        subtitle: Text(
          subParts.isNotEmpty ? subParts.join(' · ') : item.id,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: '删除会话',
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              onPressed: () => widget.controller.deleteConversation(item.id),
            ),
            FilledButton.tonal(
              onPressed: () {
                Navigator.of(context).pop();
                widget.controller.resumeConversation(item);
                widget.onSelected?.call();
              },
              child: const Text('查看'),
            ),
          ],
        ),
        onTap: () {
          Navigator.of(context).pop();
          widget.controller.resumeConversation(item);
          widget.onSelected?.call();
        },
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: _sourceFilter == key,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _sourceFilter = key),
    );
  }
}
