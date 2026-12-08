import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../models/conversation_summary.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';

/// 桌面工作台左侧可切换面板：集成「Antigravity 历史对话列表」与「项目文件浏览器」。
class WorkbenchLeftDock extends StatefulWidget {
  const WorkbenchLeftDock({
    super.key,
    required this.controller,
    required this.onSelectConversation,
  });

  final AppController controller;
  final ValueChanged<ConversationSummary> onSelectConversation;

  @override
  State<WorkbenchLeftDock> createState() => _WorkbenchLeftDockState();
}

class _WorkbenchLeftDockState extends State<WorkbenchLeftDock> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _sourceFilter = 'all'; // 'all', 'cli', 'ide'

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes}分前';
    if (diff.inDays < 1) return '${diff.inHours}小时前';
    if (diff.inDays < 7) return '${diff.inDays}天前';
    return '${dt.month}/${dt.day}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ctrl = widget.controller;
    final wb = ctrl.workbench;

    return Container(
      width: 274,
      decoration: BoxDecoration(
        color: isDark ? AppColors.workbenchSidebar : AppColors.lightWorkbenchSidebar,
        border: Border(
          right: BorderSide(color: theme.dividerColor.withValues(alpha: 0.45)),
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
                      ButtonSegment(
                        value: 0,
                        label: Text(
                          '对话 (${ctrl.conversations.length})',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      const ButtonSegment(
                        value: 1,
                        label: Text('文件树', style: TextStyle(fontSize: 11.5)),
                      ),
                    ],
                    selected: {wb.leftTab},
                    onSelectionChanged: (s) => wb.setLeftTab(
                      s.first,
                      client: ctrl.client,
                      workspacePath: ctrl.hostStatus?.workspacePath,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: wb.leftTab == 0 ? '刷新对话列表' : '刷新当前目录',
                  onPressed: wb.leftTab == 0
                      ? ctrl.refreshConversations
                      : () => wb.loadDirectory(
                            ctrl.client,
                            wb.browsingDir.isNotEmpty
                                ? wb.browsingDir
                                : (ctrl.hostStatus?.workspacePath ?? ''),
                          ),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.35)),
          Expanded(
            child: wb.leftTab == 0
                ? _buildConversationsList(theme, ctrl)
                : _buildFileExplorer(theme, ctrl),
          ),
        ],
      ),
    );
  }

  Widget _buildConversationsList(ThemeData theme, AppController ctrl) {
    final kw = _query.trim().toLowerCase();
    final cliCount = ctrl.conversations.where((c) => c.isCli).length;
    final ideCount = ctrl.conversations.length - cliCount;
    final filtered = ctrl.conversations.where((c) {
      if (_sourceFilter == 'cli' && !c.isCli) return false;
      if (_sourceFilter == 'ide' && c.isCli) return false;
      if (kw.isEmpty) return true;
      return c.title.toLowerCase().contains(kw) ||
          c.id.toLowerCase().contains(kw) ||
          c.workspace.toLowerCase().contains(kw);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
          child: TextField(
            controller: _searchCtrl,
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              hintText: '筛选对话标题 / ID / 目录...',
              prefixIcon: const Icon(Icons.search_rounded, size: 15),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded, size: 14),
                    ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 7,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
          child: Row(
            children: [
              _filterPill(theme, 'all', '全部 ${ctrl.conversations.length}'),
              const SizedBox(width: 5),
              _filterPill(theme, 'cli', 'CLI $cliCount'),
              const SizedBox(width: 5),
              _filterPill(theme, 'ide', 'IDE $ideCount'),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    ctrl.conversations.isEmpty ? '暂无历史对话' : '未匹配到相关对话',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final selected = item.id == ctrl.activeConversationId;
                    final wsBase = p.basename(item.workspace);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Material(
                        color: selected
                            ? AppColors.coralRed.withValues(alpha: 0.14)
                            : AppColors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: ctrl.isSending
                              ? null
                              : () => widget.onSelectConversation(item),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: selected
                                  ? Border.all(
                                      color: AppColors.coralRed
                                          .withValues(alpha: 0.45),
                                    )
                                  : null,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: selected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: selected
                                              ? AppColors.coralRed
                                              : null,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _formatTime(item.updatedAt),
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontSize: 10.5,
                                        color: theme
                                            .colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    _originBadge(item),
                                    const SizedBox(width: 5),
                                    if (item.isRunning) ...[
                                      const Icon(
                                        Icons.circle,
                                        size: 6,
                                        color: AppColors.mintTeal,
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    if (item.sizeLabel.isNotEmpty) ...[
                                      _metaBadge(theme, item.sizeLabel),
                                      const SizedBox(width: 5),
                                    ],
                                    Expanded(
                                      child: Text(
                                        wsBase.isEmpty
                                            ? item.id.substring(0, 8)
                                            : wsBase,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontFamily: 'monospace',
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _filterPill(ThemeData theme, String key, String label) {
    final active = _sourceFilter == key;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _sourceFilter = key),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? AppColors.coralRed.withValues(alpha: 0.18)
                : theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: active
                  ? AppColors.coralRed.withValues(alpha: 0.5)
                  : theme.dividerColor.withValues(alpha: 0.35),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active
                  ? AppColors.coralRed
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _originBadge(ConversationSummary item) {
    final isCli = item.isCli;
    final badgeColor = isCli ? AppColors.coralRed : AppColors.mintTeal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
      ),
      child: Text(
        isCli ? 'CLI' : 'IDE',
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
          color: badgeColor,
        ),
      ),
    );
  }

  Widget _metaBadge(ThemeData theme, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontFamily: 'monospace',
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildFileExplorer(ThemeData theme, AppController ctrl) {
    final wb = ctrl.workbench;
    final activeWs = ctrl.hostStatus?.workspacePath ?? '';
    final currentDir = wb.browsingDir.isNotEmpty ? wb.browsingDir : activeWs;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  currentDir.isEmpty ? '未定位工作区' : p.basename(currentDir),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              IconButton(
                tooltip: '返回上级目录',
                onPressed: currentDir.isEmpty
                    ? null
                    : () => wb.loadDirectory(
                          ctrl.client,
                          p.dirname(currentDir),
                        ),
                icon: const Icon(Icons.arrow_upward_rounded, size: 15),
                visualDensity: VisualDensity.compact,
              ),
              if (currentDir.isNotEmpty && currentDir != activeWs)
                TextButton(
                  onPressed: () => ctrl.setWorkspace(currentDir),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  child: const Text('设为活动', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ),
        Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.3)),
        if (wb.loadingFiles)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (wb.filesError != null)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                wb.filesError!,
                style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              itemCount: wb.fileEntries.length,
              itemBuilder: (context, idx) {
                final entry = wb.fileEntries[idx];
                final isSelected = entry.path == wb.previewPath;
                return ListTile(
                  dense: true,
                  visualDensity: const VisualDensity(vertical: -3),
                  selected: isSelected,
                  selectedTileColor: AppColors.coralRed.withValues(alpha: 0.14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: Icon(
                    entry.isDirectory ? Icons.folder_rounded : Icons.description_outlined,
                    size: 15,
                    color: entry.isDirectory
                        ? AppColors.orbitalGold
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  title: Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: entry.isDirectory
                      ? null
                      : IconButton(
                          tooltip: '插入 @文件路径 到对话',
                          onPressed: () => wb.queueInsertToComposer(
                            wb.formatAtReference(entry.path, activeWs),
                          ),
                          icon: const Icon(Icons.alternate_email_rounded, size: 14),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                        ),
                  onTap: () => entry.isDirectory
                      ? wb.loadDirectory(ctrl.client, entry.path)
                      : wb.openFilePreview(ctrl.client, entry),
                );
              },
            ),
          ),
      ],
    );
  }
}
