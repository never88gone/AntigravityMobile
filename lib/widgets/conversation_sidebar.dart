import 'package:flutter/material.dart';

import '../models/conversation_summary.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';

/// 桌面端左侧常驻历史对话侧边栏：与 Antigravity 原生体验一致，可搜索、点击切换并查看历史记录。
class ConversationSidebar extends StatefulWidget {
  const ConversationSidebar({
    super.key,
    required this.controller,
    required this.onSelectConversation,
    required this.onCollapse,
  });

  final AppController controller;
  final void Function(ConversationSummary item) onSelectConversation;
  final VoidCallback onCollapse;

  @override
  State<ConversationSidebar> createState() => _ConversationSidebarState();
}

class _ConversationSidebarState extends State<ConversationSidebar> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _refreshing = false;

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
    final query = _searchCtrl.text.trim().toLowerCase();
    final items = ctrl.conversations.where((c) {
      if (query.isEmpty) return true;
      return c.title.toLowerCase().contains(query) ||
          c.id.toLowerCase().contains(query) ||
          c.workspace.toLowerCase().contains(query);
    }).toList();

    return Container(
      width: 268,
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        border: Border(
          right: BorderSide(color: theme.dividerColor.withValues(alpha: 0.22)),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
            child: Row(
              children: [
                const Icon(Icons.forum_outlined,
                    size: 18, color: AppColors.coralRed),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '对话列表 (${ctrl.conversations.length})',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                if (_refreshing)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  IconButton(
                    tooltip: '刷新对话列表',
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                IconButton(
                  tooltip: '收起对话列表',
                  onPressed: widget.onCollapse,
                  icon: const Icon(Icons.keyboard_double_arrow_left_rounded,
                      size: 18),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded, size: 17),
                hintText: '筛选对话标题 / ID...',
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      query.isEmpty ? '暂无历史对话' : '未匹配到对话',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                    itemCount: items.length,
                    itemBuilder: (context, idx) {
                      final item = items[idx];
                      final isSelected = ctrl.activeConversationId == item.id;
                      final timeStr = _formatTime(item.updatedAt);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: ListTile(
                          dense: true,
                          selected: isSelected,
                          selectedTileColor:
                              AppColors.coralRed.withValues(alpha: 0.14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                          subtitle: Text(
                            timeStr.isNotEmpty
                                ? '$timeStr · ${item.id.substring(0, 8)}'
                                : item.id,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                            ),
                          ),
                          onTap: () => widget.onSelectConversation(item),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
